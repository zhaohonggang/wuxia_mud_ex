defmodule Kantele.Character.CombatEvent do
  @moduledoc """
  战斗事件处理（玩家与 NPC 共用，挂在两个 Events 路由上）

  事件一览：

  | topic                   | 方向              | 说明 |
  |-------------------------|-------------------|------|
  | `combat/start`          | 房间 -> 双方       | 加入敌人并开始心跳 |
  | `combat/tick`           | 自身定时          | 心跳：busy--、清理敌人、发出 incoming |
  | `combat/incoming`       | 攻击方 -> 防守方   | 防守方以自身完整状态结算伤害 |
  | `combat/enemy-died`     | 防守方 -> 击杀者   | 清理敌人并发放奖励 |
  | `combat/enemy-left`     | 移动方 -> 敌人     | 对方离开房间/退场，移除敌人 |
  | `combat/halt`           | 停手方 -> 敌人     | 相互停手 |
  | `combat/yield`          | 陪练方 -> 对手     | 点到即止（no_kill NPC）|
  | `combat/buff-expire`    | 自身定时          | 绝招/运功到期回收加成 |
  | `combat/respawn`        | 自身定时          | NPC 尸体回出生点重生 |
  | `vitals/regen`          | 自身定时          | 自然回复循环 |

  心跳模型对应 LPC `feature/attack.c#heart_beat`：每个参战角色经 foreman 的
  定时自投递 1s 一轮；状态全部存放在自身 foreman 的 character.meta 中。
  攻击者只出招（发快照），防守方以完整状态结算——对应 LPC receive_damage
  在受害者对象上执行，同时规避房间上下文中角色元数据被 Trimmed 的限制。
  """

  use Kalevala.Character.Event

  require Logger

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Combat.AttackPlan
  alias Kantele.Combat.Broadcast
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Messages
  alias Kantele.Combat.Performs
  alias Kantele.Combat.SnakeReward
  alias Kantele.Combat.SnakeVenom
  alias Kantele.Character.Combat
  alias Kantele.Character.Combat.StatusTracker
  alias Kantele.Character.CombatChat
  alias Kantele.Character.DaubCommand
  alias Kantele.Character.CharacterView
  alias Kantele.Character.DeathPenalty
  alias Kantele.Character.DieGuard
  alias Kantele.Character.Precepts
  alias Kantele.Character.CommandView
  alias Kantele.Character.ConditionEvent
  alias Kantele.Admin.Access
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.SpouseSadness
  alias Kantele.Character.Stats
  alias Kantele.Character.Teleport
  alias Kantele.Character.Vitals
  alias Kantele.Scheduler
  alias Kantele.Communication
  alias Kantele.World.Hunting
  alias Kantele.World.Item
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.Story.{ChallengeCombat, Gift}
  alias Kantele.Feature.Damage
  alias Kantele.Quest
  alias Kantele.Quest.OpenQuest

  @tick_interval 1000
  @regen_interval 15_000
  @default_respawn_delay 30_000

  # 白无常 death_stage 台词（对应 LPC d/death/npc/bai.c death_msg），
  # 每段间隔 5s，共 6 段（合计 30s），第 6 段后执行还阳。
  @death_stage_msgs [
    "白无常说道：喂！新来的，你叫什么名字？\n\n",
    "白无常用奇异的眼光盯著你，好像要看穿你的一切似的。\n\n",
    "白无常「哼」的一声，从袖中掏出一本像帐册的东西翻看著。\n\n",
    "白无常合上册子，说道：咦？阳寿未尽？怎么可能？\n\n",
    "白无常搔了搔头，叹道：罢了罢了，你走吧。\n\n",
    "一股阴冷的浓雾突然出现，很快地包围了你。\n\n"
  ]

  @death_stage_interval_ms 5_000

  # ---- 自我定时：直接 Process.send_after，绕开房间路由 ----

  defp schedule_self(topic, data, ms) do
    Process.send_after(
      self(),
      %Event{from_pid: self(), topic: topic, data: data},
      ms
    )
  end

  # ---- 频道消息渲染 ----

  def interested?(event) do
    event.data.type == "combat" && match?("rooms:" <> _, event.data.channel_name)
  end

  def echo(conn, event) do
    conn
    |> assign(:text, event.data.text)
    |> render(CommandView, "combat-text")
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- 开战 ----

  def start(conn, %{data: %{enemy: enemy, initiator_id: initiator_id} = data}) do
    character = conn.character

    cond do
      enemy.id == character.id ->
        conn

      dead?(character) ->
        # 我已是尸体：显式拒绝，让攻击者把我从敌人列表移除
        send(
          enemy.pid,
          %Event{
            from_pid: self(),
            topic: "combat/reject-dead",
            data: %{id: character.id, name: character.name}
          }
        )

        conn

      true ->
        {combat, new_fight?} = Combat.add_enemy(character.meta.combat, enemy)
        character = put_combat(character, combat)

        # 杀戮意图登记（kill/aggressive）：攻击方记 killer，防守方记 want_kills
        character =
          record_combat_intent(character, enemy, initiator_id, Map.get(data, :type, "fight"))

        conn =
          case initiator_id == character.id do
            true ->
              Broadcast.publish(conn, "$N对著$n一声大喝，蓦地直冲过来！\n",
                n1: character.name,
                n2: enemy.name
              )

            false ->
              # 他人挑衅我：通知我的帮手（coagent）前来助战
              notify_coagents(conn, character, enemy)
              render(conn, CommandView, "under-attack", %{name: enemy.name})
          end

        conn = put_character(conn, character)

        if new_fight? do
          schedule_self("combat/tick", %{}, @tick_interval)
        end

        conn
    end
  end

  # ---- 心跳 ----

  def tick(conn, _event) do
    character = current_character(conn)
    combat = character.meta.combat

    cond do
      dead?(character) ->
        conn

      true ->
        combat = clean_enemies(combat)
        combat = decrement_busy(combat)

        # NPC 战斗闲聊（#144/#954）：心跳进入战斗且未忙乱时，按 chat_chance_combat
        # 概率从 chat_msg_combat 随机挑一条。字符串按 LPC say() 广播；闭包降级后的
        # perform/exert/wield/prepare/emote 载荷由 CombatChat 还原为命令执行。
        # 先把本 tick 清理/递减后的 combat 放回角色，命令里的 fighting?/busy? 才准。
        character = put_combat(character, combat)
        conn = maybe_combat_chat(conn, character, combat)

        # 命令可能经 put_character/2 改写角色（vitals/busy/combat/stats）。
        # 继续战斗流程前必须取回最新快照，否则下面的 strike 会用旧状态覆盖。
        character = current_character(conn)
        combat = character.meta.combat

        case combat.enemies do
          [] ->
            # 助战结束且已脱离战斗：清敌并（若在助战）回 startroom
            finish_help(conn, character, combat)

          enemies ->
            # 只攻击仍在同一房间的敌人；异房的残留引用直接清除并通知对方
            {same_room, gone} =
              Enum.split_with(enemies, &(Map.get(&1, :room_id) == character.room_id))

            Enum.each(gone, fn gone_enemy ->
              if Process.alive?(gone_enemy.pid) do
                send(gone_enemy.pid, %Event{
                  from_pid: self(),
                  topic: "combat/enemy-left",
                  data: %{id: character.id}
                })
              end
            end)

            character = put_combat(character, %{combat | enemies: same_room})

            Enum.each(gone, fn gone_enemy ->
              if Process.alive?(gone_enemy.pid) do
                send(gone_enemy.pid, %Event{
                  from_pid: self(),
                  topic: "combat/enemy-left",
                  data: %{id: character.id}
                })
              end
            end)

            case same_room do
              [] ->
                put_character(conn, character)

              enemies ->
                enemy = Enum.random(enemies)
                strike(conn, character, character.meta.combat, enemy)
            end
        end
    end
  end

  # 攻击方只负责出招：把自己的快照发给对方，由对方以完整状态结算
  defp strike(conn, character, combat, enemy) do
    vitals = character.meta.vitals

    jiali_paid =
      if combat.jiali > 0 and vitals.neili > combat.jiali do
        combat.jiali
      else
        0
      end

    conn =
      case jiali_paid > 0 do
        true ->
          vitals = %{vitals | neili: vitals.neili - jiali_paid}
          put_character(conn, put_vitals(character, vitals))

        false ->
          conn
      end

    attacker_fighter = Fighter.from_character(character)

    send(
      enemy.pid,
      %Event{
        from_pid: self(),
        topic: "combat/incoming",
        data: %{
          attacker: ref(character),
          fighter: attacker_fighter,
          jiali_paid: jiali_paid
        }
      }
    )

    schedule_self("combat/tick", %{}, @tick_interval)

    conn
  end

  # ---- 受击结算（防守方以自身完整状态执行）----

  def incoming(conn, %{data: %{attacker: attacker, fighter: attacker_fighter}}) do
    character = conn.character

    cond do
      dead?(character) or not Process.alive?(attacker.pid) ->
        notify_left(conn, character, attacker)

      # 攻击者已不在同一房间（死亡重生/逃跑后的残留心跳）：忽略并移除
      Map.get(attacker, :room_id) != character.room_id ->
        notify_left(conn, character, attacker)

      # LPC inherit/char/challenger.c::receive_damage：摆擂期间只接受 competitor
      # 的伤害，围观者/助战者的攻击一律无效（返回 0）。
      challenger_ignores_attacker?(character, attacker) ->
        conn

      true ->
        # LPC `fight()` 在攻击方进程读 `victim->is_busy()/query_str()`；本引擎
        # 的防守方状态在本进程，故把三项实时值喂给纯决策模块。RNG 顺序与
        # `combatd.c:1357/1377/1395` 一致（dex → 力量对抗 → 守卫文案）。
        plan =
          AttackPlan.decide(
            attacker_fighter,
            %{
              str: Map.get(character.meta.stats, :str),
              busy: Map.get(character.meta.combat, :busy),
              dead: dead?(character)
            },
            &:rand.uniform/1
          )

        {conn, character} = register_incoming(conn, character, attacker)
        apply_fight_plan(conn, character, attacker, attacker_fighter, plan)
    end
  end

  defp register_incoming(conn, character, attacker) do
    # 记仇（A9/P11）：把打过我的人记入 attacked_by，aggressive 重开战时优先寻仇
    combat = Kantele.Character.Combat.record_attacked_by(character.meta.combat, attacker.id)

    # 被动应战：挨打即入场。对方未走房间 engage（如复活窗口期的残留心跳）
    # 时在此补上敌人并启动心跳，保证战斗闭环与死亡结算都有对象可发。
    {combat, new_fight?} =
      if Combat.enemy?(combat, attacker.id) do
        {combat, false}
      else
        Combat.add_enemy(combat, ref(attacker))
      end

    character = put_combat(character, combat)
    conn = put_character(conn, character)

    if new_fight? do
      schedule_self("combat/tick", %{}, @tick_interval)
    end

    {conn, character}
  end

  # LPC `fight()` 的三分支落地：强攻/常规攻击（可追加第二击）或守卫回合并广播。
  # `guarding` / `action_flag` 属于攻击方 temp，跨进程经 `combat/attacker-cost`
  # 回写；消息顺序由同一种子进程保证，第二击前 1、结算后 0。
  defp apply_fight_plan(conn, character, attacker, attacker_fighter, plan) do
    cond do
      plan.attack ->
        notify_attacker_state(attacker, %{"guarding" => 0})

        first = AttackPlan.fighter_for(attacker_fighter, plan.types, 0)
        {conn, character} = settle_round(conn, character, attacker, first, 0)

        {conn, _character} =
          if plan.double_attack and still_fighting?(character, attacker) do
            notify_attacker_state(attacker, %{"action_flag" => 1})
            second = AttackPlan.fighter_for(attacker_fighter, plan.types, 1)
            {conn, character} = settle_round(conn, character, attacker, second, 0)
            notify_attacker_state(attacker, %{"action_flag" => 0})
            {conn, character}
          else
            {conn, character}
          end

        conn

      plan.guard_msg != nil ->
        conn = Broadcast.publish(conn, plan.guard_msg, n1: attacker.name, n2: character.name)
        notify_attacker_state(attacker, %{"guarding" => 1})
        conn

      # 已守卫且力量对抗失败：LPC 直接 return，既不攻击也不重复广播。
      true ->
        conn
    end
  end

  defp notify_attacker_state(attacker, temp_updates),
    do: notify_attacker_cost(attacker, 0, %{}, temp_updates)

  # 一轮攻击的完整结算（含该轮 `hit_ob` 要求的追加攻击）。
  #
  # LPC 的 `COMBAT_D->do_attack` 是同步的：打完全部落地（affect_by /
  # receive_damage / start_busy）才返回，所以 `hit_ob` 里再调 `do_attack`
  # 时，被重入的那一轮看到的是**已更新**的防守方（可能已死、已忙、内力已扣）。
  # 这里逐轮重算 `Fighter.from_character/1` 复现该语义。
  #
  # `depth` 是重放深度上限，纯防御性兜底：技能侧的 `is_attacking` 已能阻断
  # 递归，但技能若误报该状态也不该把进程打爆。
  @max_extra_attack_depth 2

  defp settle_round(conn, character, attacker, attacker_fighter, depth) do
    round = Engine.attack_round(attacker_fighter, Fighter.from_character(character))
    {conn, character} = apply_round(conn, character, attacker, attacker_fighter, round)

    Enum.reduce(round.extra_attacks, {conn, character}, fn spec, {conn, character} ->
      replay_extra_attacks(conn, character, attacker, attacker_fighter, spec, depth)
    end)
  end

  # 单轮结算（伤害尚未落地前的全部步骤，顺序与 LPC do_attack 一致）
  defp apply_round(conn, character, attacker, attacker_fighter, round) do
    victim_fighter = Fighter.from_character(character)

    # LPC `hit_ob()` 的蛇毒分支（inherit/char/snake.c）：依赖本轮 damage 与
    # 防守方完整 vitals/skills/applies，故在防守方进程里算，再按 Round 同路径落地。
    venom =
      SnakeVenom.strike(attacker_fighter, victim_fighter, character, round.outcome, round.damage)

    bindings = [
      n1: attacker.name,
      n2: character.name,
      limb: round.limb,
      weapon: attacker_fighter.weapon_name || "拳头"
    ]

    raw_text = IO.iodata_to_binary(round.segments) <> (venom.text || "")
    text = Messages.interpolate(raw_text, bindings)
    conn = Broadcast.publish(conn, text)

    # 命中附带的持续状态（LPC `victim->affect_by(cnd, para)`，由攻击技能
    # `hit_ob` 返回）：在伤害落地**之前**落条件，与 LPC `do_attack` 里
    # affect_by 先于 receive_damage 的顺序一致。蛇毒的 `poison` 条件同路。
    conn = apply_round_conditions(conn, round.conditions ++ venom.conditions)

    # hit_ob 第 4 元素 `extra` 的两项防守方效果：
    #   victim_neili  —— LPC `victim->add("neili", -n)`（本进程即防守方，直接落地）
    #   attacker_neili —— LPC `me->add("neili", -n)`（跨进程，回传攻击方扣减）
    #
    # 注意 `put_character/2` 只写 `private.update_character`、不改 `conn.character`，
    # 故此处必须以局部 `character`（已含本回合 add_enemy 结果）为准，
    # 绝不能用 `conn.character` 重取——那会回退到入战前的旧快照。
    character = apply_victim_neili(character, round.victim_neili + venom.victim_neili)
    character = apply_victim_jing(character, venom.victim_jing)
    conn = put_character(conn, character)

    # 纯副作用（只发事件给攻击方进程），不改本进程 conn
    notify_attacker_cost(
      attacker,
      round.attacker_neili,
      venom.env_updates,
      venom.temp_updates,
      round.attacker_busy,
      round.attacker_wound,
      round.attacker_heal,
      round.attacker_craze,
      round.attacker_craze_cost,
      round.attacker_msg
    )

    # plain_damage 是「无创伤」气血伤害（LPC `receive_damage("qi", n)`），
    # 叠加进本次 damage 一并结算（仍走 apply_hit 的死亡/点到即止判定）。
    damage = round.damage + round.plain_damage + venom.plain_damage

    # 物品层 armor valid_damage（LPC equip.c:209-226 + itemd.c:858-886）：
    # LPC do_attack 中 valid_damage 先于 receive_damage，且不随伤害大小跳过：
    # 命中（outcome == :hit）即执行，即使伤害为 0。可能更改 character（卸下损坏护甲、
    # 删除 daub）与 conn（中毒文案/条件）。
    {conn, character} =
      if round.outcome == :hit do
        apply_armor_valid_damage(conn, character, attacker_fighter)
      else
        {conn, character}
      end

    # armor valid_damage 可能卸下损坏护甲、扣耐久或删除 daub；即使本次命中伤害为 0
    # （不会进入 apply_hit），也必须把这些角色变更写回 conn.private.update_character，
    # 否则会被第 427 行早先写入的旧角色快照覆盖（LPC valid_damage 先于 receive_damage）。
    conn = put_character(conn, character)

    conn =
      case {round.outcome,
            damage > 0 or round.wounded > 0 or round.victim_jing_wound > 0 or round.disarm} do
        {:hit, true} ->
          apply_hit(conn, character, attacker, %{
            damage: damage,
            wounded: round.wounded,
            jing_wound: round.victim_jing_wound,
            disarm: round.disarm
          })

        _ ->
          conn
      end

    # `apply_hit` 可能写回角色（气血/卸兵刃/死亡/点到即止），故以
    # `private.update_character` 为准继续后续轮次。
    {conn, current_character(conn)}
  end

  # ---- 物品层 armor valid_damage（LPC equip.c:209-226 + itemd.c:858-886） ----
  #
  # 在 apply_hit（receive_damage 等价）之前，对受害者身上的每件护甲执行：
  # 1. ITEM_D->reduce_consistence：按 stable/material 概率扣耐久；stable<2 或
  #    天晶不磨损；耐久归0则自动卸下并告知“已经彻底损坏了”。
  # 2. daub 毒钩：护甲带 daub 且攻击者空手（无武器）时，对受害者施毒，
  #    中毒后删除护甲上的 daub（对应 LPC delete_temp("daub")）。
  defp apply_armor_valid_damage(conn, character, attacker_fighter) do
    attacker_unarmed = is_nil(attacker_fighter.weapon_name) or attacker_fighter.weapon_name == ""

    Enum.reduce(character.meta.combat.equipped, {conn, character}, fn {slot, snap},
                                                                      {conn, character} ->
      {conn, character} = process_armor_slot(conn, character, slot, snap, attacker_unarmed)
      {conn, character}
    end)
  end

  defp process_armor_slot(conn, character, slot, snap, attacker_unarmed) do
    cond do
      slot in [:weapon, :secondary_weapon, :handing] or not is_map(snap) ->
        {conn, character}

      true ->
        item_id = Map.get(snap, :item_id)
        consistence = Map.get(snap, :consistence, 100)

        item = item_id && Kantele.World.Item.fetch(item_id)
        stable = item && Map.get(item.meta, :stable)
        material = item && Map.get(item.meta, :material)
        instance = Map.get(snap, :instance)
        daub = instance && Map.get(instance.meta, "daub")

        # 1) 降低耐久度（LPC itemd.c:858-886）
        {character, snap} =
          if is_integer(stable) and stable >= 2 and
               material != "tian jing" and is_integer(consistence) and consistence > 0 do
            do_reduce_consistence(conn, character, slot, snap, stable, consistence)
          else
            {character, snap}
          end

        # 2) daub 毒钩（LPC equip.c:213-224）
        {conn, character} =
          if is_map(daub) and attacker_unarmed do
            do_armor_daub(conn, character, daub, Map.get(snap, :name), slot, snap)
          else
            {conn, character}
          end

        {conn, character}
    end
  end

  # LPC itemd.c:reduce_consistence/1：概率扣 -1 耐久，归0则自动卸下并广播损坏文案。
  defp do_reduce_consistence(conn, character, slot, snap, stable, consistence) do
    # random(st * 10) > (100 - con) / 7 → 不损耗；:rand.uniform(stable*10) 等价概率
    if :rand.uniform(stable * 10) > div(100 - consistence, 7) do
      {character, snap}
    else
      new_con = consistence - 1

      cond do
        new_con > 0 ->
          snap = %{snap | consistence: new_con}
          {put_armor_snapshot(character, slot, snap), snap}

        true ->
          # 耐久归0：彻底损坏，自动卸下，告知持有者
          snap = %{snap | consistence: 0}
          character = put_armor_snapshot(character, slot, snap)
          combat = character.meta.combat |> Combat.unequip(slot)
          character = %{character | meta: %{character.meta | combat: combat}}

          conn =
            conn
            |> render(CommandView, "text", %{text: "你的#{Map.get(snap, :name)}已经彻底损坏了。\n"})
            |> prompt(CommandView, "prompt", %{})

          {conn, character}
      end
    end
  end

  # LPC equip.c valid_damage daub 分支：护甲带 daub 且攻击者空手，对受害者施毒。
  # 中毒后删除护甲上的 daub（对应 LPC delete_temp("daub")）。
  defp do_armor_daub(conn, character, daub, armor_name, slot, snap) do
    case DaubCommand.check_poison(conn, character, daub, armor_name, false) do
      {:poisoned, checked_conn} ->
        {checked_conn, remove_daub_from_instance(character, slot, snap)}

      {:resisted, checked_conn} ->
        {checked_conn, character}

      {:skipped, checked_conn} ->
        {checked_conn, character}
    end
  end

  defp remove_daub_from_instance(character, slot, snap) do
    instance = Map.get(snap, :instance)
    new_instance_meta = Map.delete(instance.meta || %{}, "daub")
    new_instance = %{instance | meta: new_instance_meta}
    new_snap = %{snap | instance: new_instance}

    character = put_armor_snapshot(character, slot, new_snap)

    new_inventory =
      Enum.map(List.wrap(character.inventory), fn inst ->
        if inst.id == new_instance.id, do: new_instance, else: inst
      end)

    %{character | inventory: new_inventory}
  end

  defp put_armor_snapshot(character, slot, snap) do
    combat = character.meta.combat
    equipped = Map.put(combat.equipped, slot, snap)
    %{character | meta: %{character.meta | combat: %{combat | equipped: equipped}}}
  end

  # 重放 `hit_ob` 要求的追加攻击（LPC `hit_ob` 内直接调 `COMBAT_D->do_attack`）。
  #
  # LPC 里这些调用被 `if (! me->is_fighting(victim)) break;` 夹住，且攻击方的
  # `start_busy` / `add("neili", -n)` 只在进循环**前**做一次——故这里同样一次性
  # 回传忙乱与内力，循环内只逐轮结算。
  defp replay_extra_attacks(conn, character, attacker, attacker_fighter, spec, depth) do
    if depth >= @max_extra_attack_depth or not still_fighting?(character, attacker) do
      {conn, character}
    else
      notify_attacker_busy(attacker, Map.get(spec, :busy, 0))
      notify_attacker_cost(attacker, Map.get(spec, :neili, 0), %{}, %{})
      fighter = extra_fighter(attacker_fighter, spec)

      Enum.reduce_while(1..spec.count, {conn, character}, fn _, {conn, character} ->
        if still_fighting?(character, attacker) do
          {:cont, extra_round(conn, character, attacker, fighter, spec, depth)}
        else
          {:halt, {conn, character}}
        end
      end)
    end
  end

  defp extra_round(conn, character, attacker, fighter, spec, depth) do
    # LPC yuenv-jian：每轮开打前，若防守方不忙且 random(2) 成立则 `start_busy(1)`
    character =
      if Map.get(spec, :victim_busy, false) and not busy?(character) and :rand.uniform(2) == 1 do
        put_combat(character, Combat.start_busy(character.meta.combat, 1))
      else
        character
      end

    settle_round(put_character(conn, character), character, attacker, fighter, depth + 1)
  end

  # 追加攻击期间的攻击方快照：叠加临时 `apply/attack` 与 `apply/damage`
  # （LPC `add_temp("apply/attack", n)` / `add_temp("apply/damage", n)`），
  # 扣掉本轮内力自耗，并置 `is_attacking`（LPC `set_temp("is_attacking", 1)`）
  # 阻断 `hit_ob` 递归。
  defp extra_fighter(fighter, spec) do
    attack = Map.get(spec, :attack, 0)
    damage = Map.get(spec, :damage, 0)
    neili = Map.get(spec, :neili, 0)

    applies =
      fighter.applies
      |> Map.update(:attack, attack, &((&1 || 0) + attack))
      |> Map.update(extra_damage_key(fighter.attack_skill), damage, &((&1 || 0) + damage))

    %{
      fighter
      | applies: applies,
        neili: max((fighter.neili || 0) - neili, 0),
        is_attacking: true
    }
  end

  # 与 `Engine.damage_key/1` 同义：拳脚走 `unarmed_damage`，兵器走 `damage`
  defp extra_damage_key("unarmed"), do: :unarmed_damage
  defp extra_damage_key(_skill), do: :damage

  defp still_fighting?(%{meta: %{combat: %Combat{} = combat}}, attacker) do
    not combat.dead and Combat.enemy?(combat, attacker.id)
  end

  defp still_fighting?(_character, _attacker), do: false

  defp busy?(%{meta: %{combat: %Combat{} = combat}}), do: combat.busy > 0
  defp busy?(_character), do: false

  # 防守方内力削减（hit_ob `extra[:victim_neili]`，LPC `victim->add("neili", -n)`）
  defp apply_victim_neili(character, amount) when is_integer(amount) and amount > 0 do
    vitals = character.meta.vitals
    put_vitals(character, %{vitals | neili: max(vitals.neili - amount, 0)})
  end

  defp apply_victim_neili(character, _amount), do: character

  # 防守方精神削减（蛇毒 hit_ob 运功化解成功分支的 `receive_damage("jing", 10)`）
  defp apply_victim_jing(character, amount) when is_integer(amount) and amount > 0 do
    vitals = character.meta.vitals
    put_vitals(character, %{vitals | jing: max((vitals.jing || 0) - amount, 0)})
  end

  defp apply_victim_jing(character, _amount), do: character

  # LPC 卸兵刃（`weap->move(environment(me))`）：清空防守方武器槽、扣掉该武器
  # 的 `apply/*` 临时加成，并把物品实例从背包移除后放入房间。
  # 物品实例由 `wield` 写进武器快照（含 `item_id` 与锻造自定义属性），
  # 因此掉落不会丢信息；旧存档快照没有 `instance` 时只卸槽、不动背包
  # （宁可不掉落，也不能把玩家物品凭空删掉）。
  defp apply_disarm(character) do
    {combat, snapshot} = Combat.disarm(character.meta.combat)
    character = %{character | meta: %{character.meta | combat: combat}}

    case snapshot && Map.get(snapshot, :instance) do
      %{} = instance ->
        character = %{
          character
          | inventory: Enum.reject(List.wrap(character.inventory), &(&1 == instance))
        }

        Room.add_item(character.room_id, instance)
        character

      _ ->
        character
    end
  end

  # 攻击方内力自耗（hit_ob `extra[:attacker_neili]`，LPC `me->add("neili", -n)`）：
  # 结算发生在防守方进程，拿不到攻击方状态，故回传一条事件让攻击方自己扣。
  # 与 `combat/enemy-died` 同为「防守方 -> 攻击方」方向的单向后通知。
  defp notify_attacker_cost(attacker, amount, env_updates, temp_updates) do
    notify_attacker_cost(attacker, amount, env_updates, temp_updates, 0, 0, 0, 0, 0, nil)
  end

  defp notify_attacker_cost(
         _attacker,
         amount,
         env_updates,
         temp_updates,
         busy,
         wound,
         heal,
         craze,
         craze_cost,
         msg
       )
       when not (is_integer(amount) and amount > 0) and map_size(env_updates) == 0 and
              map_size(temp_updates) == 0 and not (is_integer(busy) and busy > 0) and
              not (is_integer(wound) and wound > 0) and not (is_integer(heal) and heal > 0) and
              not (is_integer(craze) and craze > 0) and
              not (is_integer(craze_cost) and craze_cost > 0) and
              (not is_binary(msg) or msg == ""),
       do: :ok

  defp notify_attacker_cost(
         attacker,
         amount,
         env_updates,
         temp_updates,
         busy,
         wound,
         heal,
         craze,
         craze_cost,
         msg
       ) do
    if Process.alive?(attacker.pid) do
      send(
        attacker.pid,
        %Event{
          from_pid: self(),
          topic: "combat/attacker-cost",
          data: %{
            neili: max(amount, 0),
            env_updates: env_updates,
            temp_updates: temp_updates,
            busy: max(busy, 0),
            wound: max(wound, 0),
            heal: max(heal, 0),
            craze: max(craze, 0),
            craze_cost: max(craze_cost, 0),
            msg: msg
          }
        }
      )
    end

    :ok
  end

  # 攻击方忙乱回写（LPC `me->start_busy(n)`，n 由 `hit_ob` 的追加攻击给出）。
  # 与内力自耗同向：结算在防守方进程，只能经事件让攻击方自己落忙乱。
  defp notify_attacker_busy(_attacker, rounds) when not (is_integer(rounds) and rounds > 0),
    do: :ok

  defp notify_attacker_busy(attacker, rounds) do
    if Process.alive?(attacker.pid) do
      send(
        attacker.pid,
        %Event{from_pid: self(), topic: "combat/attacker-cost", data: %{busy: rounds}}
      )
    end

    :ok
  end

  @doc """
  攻击方内力自耗结算（`combat/attacker-cost`，由防守方的 `incoming` 发来）

  对应 LPC `hit_ob` 里的 `me->add("neili", -n)`——结算在防守方进程执行，
  故经事件回传到攻击方自己的进程扣减。
  """
  def attacker_cost(conn, %{data: data}) when is_map(data) do
    amount = Map.get(data, :neili, 0)
    busy = Map.get(data, :busy, 0)
    wound = Map.get(data, :wound, 0)
    heal = Map.get(data, :heal, 0)
    craze = Map.get(data, :craze, 0)
    craze_cost = Map.get(data, :craze_cost, 0)
    env_updates = Map.get(data, :env_updates, %{})
    temp_updates = Map.get(data, :temp_updates, %{})
    msg = Map.get(data, :msg)

    if (not is_integer(amount) or amount <= 0) and
         (not is_integer(busy) or busy <= 0) and
         (not is_integer(wound) or wound <= 0) and
         (not is_integer(heal) or heal <= 0) and
         (not is_integer(craze) or craze <= 0) and
         (not is_integer(craze_cost) or craze_cost <= 0) and
         map_size(env_updates) == 0 and
         map_size(temp_updates) == 0 and
         (not is_binary(msg) or msg == "") do
      conn
    else
      apply_attacker_cost(
        conn,
        amount,
        busy,
        wound,
        heal,
        craze,
        craze_cost,
        env_updates,
        temp_updates,
        msg
      )
    end
  end

  def attacker_cost(conn, _event), do: conn

  defp apply_attacker_cost(
         conn,
         amount,
         busy,
         wound,
         heal,
         craze,
         craze_cost,
         env_updates,
         temp_updates,
         msg
       ) do
    character = conn.character

    amount = if is_integer(amount), do: amount, else: 0
    wound = if is_integer(wound), do: wound, else: 0
    heal = if is_integer(heal), do: heal, else: 0

    vitals = character.meta.vitals
    vitals = %{vitals | neili: max(vitals.neili - amount, 0)}
    # LPC `me->receive_wound("qi", n)` / `me->receive_heal("qi", n)`
    # （qishang-quan 的自伤/自愈分支）：在攻击方自己的进程落地。
    vitals = apply_attacker_vitals(vitals, wound, heal)
    character = put_vitals(character, vitals)

    # LPC `me->start_busy(n)`：追加攻击前把攻击方自己按住的轮数
    character =
      if is_integer(busy) and busy > 0 do
        put_combat(character, Combat.start_busy(character.meta.combat, busy))
      else
        character
      end

    # 蛇毒命中回写：扣 snake_poison/remain、打 poison-supply 标记。
    # 只有毒蛇会收到这两张表，普通 hit_ob 的 attacker-cost 事件仍走原路。
    meta = character.meta

    meta =
      if is_map(env_updates) and map_size(env_updates) > 0 do
        %{meta | env: Map.merge(Map.get(meta, :env) || %{}, env_updates)}
      else
        meta
      end

    meta =
      if is_map(temp_updates) and map_size(temp_updates) > 0 do
        %{meta | temp: Map.merge(Map.get(meta, :temp) || %{}, temp_updates)}
      else
        meta
      end

    # LPC `me->improve_craze(damage)`（qishang-quan）：按人格上限
    # （query_max_craze：光明磊落 5000 / 心狠手辣 4000 / 国士无双 6000）钳制。
    meta =
      if is_integer(craze) and craze > 0 and Map.has_key?(meta, :damage) and
           max_craze(Map.get(meta, :character)) > 0 do
        damage = Map.get(meta, :damage) || %{}
        current = Map.get(damage, :craze) || 0

        %{
          meta
          | damage:
              Map.put(damage, :craze, min(current + craze, max_craze(Map.get(meta, :character))))
        }
      else
        meta
      end

    # LPC `me->cost_craze(n)`（combatd.c:687/693 的狂怒加伤消耗）：
    # 与下面的 improve 方向分列。`cost_craze` 不足时扣光（此处 craze_cost
    # 已由 `Engine` 按剩余量钳过，仍再夹一次以防事件乱序/重复投递）。
    meta =
      if is_integer(craze_cost) and craze_cost > 0 and Map.has_key?(meta, :damage) do
        damage = Map.get(meta, :damage) || %{}
        current = Map.get(damage, :craze) || 0
        %{meta | damage: Map.put(damage, :craze, max(current - craze_cost, 0))}
      else
        meta
      end

    # 蛇咬中后在蛇自身开启 poison-supply 条件计时器，每 tick 恢复 supply 毒液、
    # 恢满后到期（对应 LPC `me->apply_condition("poison-supply", 1)`）。
    # 只有 env_updates 带 snake_poison/remain 且 meta.env 里有完整 snake_poison 数据时才落条件。
    conn = maybe_grant_poison_supply(conn, meta, env_updates)
    conn = put_character(conn, %{character | meta: meta})

    # LPC `tell_object(me, msg)`：只发给攻击方自己的私有文案
    if is_binary(msg) and msg != "" do
      render(conn, CommandView, "text", text: msg)
    else
      conn
    end
  end

  # NPC 快照常用精简 vitals（如 `%{neili: 0}`，见 Fighter.from_character 注释），
  # 故自伤/自愈不能无条件调 `Vitals.*/3`（它要求完整 struct）。
  defp apply_attacker_vitals(%Vitals{} = vitals, wound, heal) do
    vitals |> Vitals.wound(:qi, wound) |> Vitals.heal(:qi, heal)
  end

  defp apply_attacker_vitals(vitals, wound, heal) when is_map(vitals) do
    vitals =
      if is_integer(wound) and wound > 0 and Map.has_key?(vitals, :max_qi) do
        max_qi = max((Map.get(vitals, :max_qi) || 0) - wound, 1)
        %{vitals | max_qi: max_qi, qi: min(Map.get(vitals, :qi) || 0, max_qi)}
      else
        vitals
      end

    if is_integer(heal) and heal > 0 and Map.has_key?(vitals, :qi) do
      %{vitals | qi: Map.get(vitals, :qi) + heal}
    else
      vitals
    end
  end

  # LPC `clone/user/user.c#query_max_craze()`：人格决定怒气上限，其余人格为 0
  # （唯一真源在 `Kantele.Combat.Craze.max_craze/1`，此处仅保留私有别名）
  defp max_craze(personality), do: Kantele.Combat.Craze.max_craze(personality)

  # 蛇自身的 poison-supply 条件：由 SnakeVenom.strike/6 在命中时透出
  # env_updates（snake_poison/remain）与 temp_updates（condition/poison-supply 标记）。
  # 在 attacker_cost 里把完整的 snake_poison map 落到蛇的 session.conditions，
  # 开启 condition/tick 心跳；PoisonSupply.update_condition/1 每 tick 恢复 remain。
  defp maybe_grant_poison_supply(conn, meta, env_updates) do
    cond do
      is_nil(Map.get(env_updates, "snake_poison/remain")) ->
        conn

      not is_integer(Map.get(Map.get(meta, :env) || %{}, "snake_poison/level")) ->
        conn

      true ->
        env = Map.get(meta, :env) || %{}

        snake_poison = %{
          "level" => Map.fetch!(env, "snake_poison/level"),
          "perhit" => Map.get(env, "snake_poison/perhit") || 0,
          "maximum" => Map.get(env, "snake_poison/maximum") || 0,
          "remain" => Map.fetch!(env, "snake_poison/remain"),
          "supply" => Map.get(env, "snake_poison/supply") || 0,
          "id" => Map.get(env, "snake_poison/id") || "nature snake"
        }

        ConditionEvent.grant(conn, "poison-supply", snake_poison)
    end
  end

  # 把 `Round.conditions` 逐条落到防守方 session（`[{cnd, para}]`）
  #
  # 保留字 `"busy"` 不走条件 daemon：LPC 里 `victim->start_busy(n)` 是临时忙乱计数
  # 而非可累积的中毒/状态，故直接提升 `character.meta.combat.busy`
  # （`Combat.start_busy/2` 取 max，与 LPC `start_busy` 语义一致）。
  defp apply_round_conditions(conn, conditions) when is_list(conditions) do
    Enum.reduce(conditions, conn, fn
      {"busy", %{"rounds" => rounds}}, conn when is_integer(rounds) and rounds > 0 ->
        character = conn.character
        combat = Combat.start_busy(character.meta.combat, rounds)
        put_character(conn, %{character | meta: %{character.meta | combat: combat}})

      {cnd, para}, conn when is_binary(cnd) and is_map(para) ->
        ConditionEvent.apply_poison_condition(conn, cnd, para)

      _other, conn ->
        conn
    end)
  end

  defp apply_round_conditions(conn, _conditions), do: conn

  # ---- 绝招命中结算（攻击型 perform：攻击方放招，防守方结算）----
  #
  # 与 combat/incoming 同构：攻击方进程只发快照，命中随机（依赖防守方 parry）
  # 与忙乱在防守方进程内进行。当前支持「截手式」（huashan-jian/jie）。
  def perform_incoming(conn, %{data: %{attacker: attacker} = data}) do
    character = conn.character

    cond do
      dead?(character) ->
        conn

      not Process.alive?(attacker.pid) ->
        notify_left(conn, character, attacker)

      Map.get(attacker, :room_id) != character.room_id ->
        notify_left(conn, character, attacker)

      true ->
        Performs.resolve_incoming(conn, Map.get(data, :perform_id), character, attacker, data)
    end
  end

  def perform_incoming(conn, _event), do: conn

  # 攻击方回执：按目标结算的分支扣内力/回复并进入忙乱（dan.c 的 me->add/start_busy）
  # 可选 `:gain_neili` / `:gain_qi` / `:gain_jing` 供吸取类绝招回补攻击方。
  # 可选 `:gain_max_neili` 供吸取类绝招永久增加攻击方 max_neili（受 max_neili_limit 约束）。
  # 可选 `:wound_qi` 供"被目标反伤"类绝招（canhe-zhi/canhe.c 的格反分支）对攻击方造成外伤。
  # 可选 `:unconcious` 供"反噬"类绝招（chousui-zhang/tao.c 的回火分支）令攻击方昏厥。
  def perform_feedback(conn, %{data: data}) do
    neili_cost = Map.get(data, :neili_cost, 0)
    busy = Map.get(data, :busy, 0)
    gain_neili = Map.get(data, :gain_neili, 0)
    gain_qi = Map.get(data, :gain_qi, 0)
    gain_jing = Map.get(data, :gain_jing, 0)
    gain_max_neili = Map.get(data, :gain_max_neili, 0)
    wound_qi = Map.get(data, :wound_qi, 0)
    unconcious = Map.get(data, :unconcious, false)
    temp_updates = Map.get(data, :temp_updates, %{})

    character = conn.character

    if dead?(character) do
      conn
    else
      vitals = character.meta.vitals
      vitals = %{vitals | neili: max(vitals.neili - neili_cost, 0)}
      vitals = Vitals.heal(vitals, :neili, gain_neili)
      vitals = Vitals.heal(vitals, :qi, gain_qi)
      vitals = Vitals.heal(vitals, :jing, gain_jing)
      vitals = Vitals.wound(vitals, :qi, wound_qi)

      if gain_max_neili > 0 do
        limit = character.meta.stats.max_neili_limit || vitals.base_neili * 2
        new_max = min(vitals.max_neili + gain_max_neili, limit)
        vitals = %{vitals | max_neili: new_max}
      end

      combat = Combat.start_busy(character.meta.combat, busy)

      # 绝招临时标记（LPC `set_temp("…", n)`）：在攻击方进程写，
      # 由 `Fighter.temp` 带到防守方进程的 hit_ob 读（daojian-guizhen/max_pfm）。
      meta =
        if is_map(temp_updates) and map_size(temp_updates) > 0 do
          %{character.meta | temp: Map.merge(Map.get(character.meta, :temp) || %{}, temp_updates)}
        else
          character.meta
        end

      conn =
        put_character(conn, %{
          character
          | meta: %{meta | vitals: vitals, combat: combat}
        })

      if unconcious do
        case Damage.unconcious(conn.character) do
          {:ok, character} -> put_character(conn, character)
          _ -> conn
        end
      else
        conn
      end
    end
  end

  def perform_feedback(conn, _event), do: conn

  defp damage_immune?(%{meta: %{damage_immune: true}}), do: true
  defp damage_immune?(_character), do: false

  defp apply_hit(conn, character, attacker, data) do
    damage = Map.get(data, :damage, 0)
    wounded = Map.get(data, :wounded, 0)
    jing_wound = Map.get(data, :jing_wound, 0)

    vitals =
      if damage_immune?(character) do
        # LPC `receive_damage`/`receive_wound` 空覆写（yin/zhang/zhao/matong/ghost）：
        # 直接伤害与创伤均不生效，气血保持不变。
        character.meta.vitals
      else
        character.meta.vitals
        |> Vitals.damage(:qi, damage)
        |> Vitals.wound(:qi, wounded)
        |> Vitals.wound(:jing, jing_wound)
      end

    character = put_vitals(character, vitals)

    # LPC `combatd.c:1004`：`if (damage > 0 && victim->is_busy())`
    #     victim->interrupt_me(me, 8 + random(4));
    # `mudcore/inherit/action.c:60` 在 `who != this_object()` 时提前返回，
    # 但返回前已把 `busy` 清零——即被打断者的忙乱直接取消。第二个调用点
    # （combatd.c:1156 传 who=target）在默认整数 interrupt=0 下是 no-op，
    # 故净效果就是这里的清 busy。
    character =
      if damage > 0 and Combat.busy?(character.meta.combat) do
        put_combat(character, Combat.interrupt(character.meta.combat))
      else
        character
      end

    character = if Map.get(data, :disarm, false), do: apply_disarm(character), else: character

    ratio = div(vitals.qi * 100, max(vitals.max_qi, 1))
    status_text = Messages.eff_status_msg(ratio)

    conn =
      conn
      |> Broadcast.publish("( $n#{status_text})\n", n2: character.name)
      |> put_character(character)
      |> render(CharacterView, "vitals")

    config = combat_config(character)

    conn =
      cond do
        vitals.qi <= 0 ->
          if competition_lost?(character, attacker) do
            competition_lost(conn, character, attacker)
          else
            die(conn, character, attacker)
          end

        Map.get(config, :no_kill, false) and vitals.qi * 3 <= vitals.max_qi ->
          # 点到即止：双方各自脱离战斗（我只通知对方移除我，
          # 对方收到 combat/yield 后也会移除我）
          character =
            put_combat(character, Combat.remove_enemy(character.meta.combat, attacker.id))

          conn = put_character(conn, character)

          yield_to(conn, character, attacker)

        true ->
          conn
      end

    # wimpy 自动逃跑：气血低于阈值时触发（仅玩家生效）
    check_wimpy(conn, character, ratio)
  end

  defp check_wimpy(conn, character, ratio) do
    wimpy = Map.get(character.meta, :wimpy, 0)

    cond do
      wimpy <= 0 ->
        conn

      ratio > wimpy ->
        conn

      not Combat.fighting?(character.meta.combat) ->
        conn

      true ->
        Broadcast.publish(conn, "看来该找机会逃跑了……\n", n1: character.name)
        |> event("room/flee")
        |> assign(:prompt, false)
    end
  end

  # 他人挑衅我时，通知我登记在案的帮手（coagent.c）前来助战。
  # 帮手可能在其他房间：通过其唯一角色频道（characters:<id>）定位 pid，
  # 直接投递 coagent/help 事件，由帮手侧自行 start_help 决策（移动/参战）。
  #
  # coagents 经 loader 归一为字符串键 map 列表 `%{"id" =>, "startroom" =>}`
  # （见 loader.ex parse_coagents）；兼容历史纯字符串 id 列表。
  #
  # startroom 门控：仅在帮手当前身处其配置的 startroom 时才投递 coagent/help。
  # 若 startroom 为 nil/""，则保留旧式无条件通知行为。
  defp notify_coagents(conn, character, enemy) do
    case Map.get(character.meta, :coagents) do
      entries when is_list(entries) and entries != [] ->
        entries
        |> Enum.each(fn entry ->
          coagent_id = Map.get(entry, "id") || Map.get(entry, :id)
          startroom = Map.get(entry, "startroom") || Map.get(entry, :startroom)
          help_msg = Map.get(entry, "help_msg") || Map.get(entry, :help_msg)

          case coagent_id do
            nil ->
              :ok

            id when is_binary(id) and id != "" ->
              case coagent_pid(id, startroom) do
                nil ->
                  :ok

                pid ->
                  if coagent_in_startroom?(pid, startroom) do
                    data = %{
                      attacker: ref(enemy),
                      mate_room: character.room_id,
                      mate_id: character.id,
                      mate_name: character.name
                    }

                    # 仅在配置了 help_msg 时才带该键，保持事件载荷形状稳定
                    # （已有测试按精确 map 匹配）。
                    data =
                      if is_binary(help_msg) and help_msg != "" do
                        Map.put(data, :help_msg, help_msg)
                      else
                        data
                      end

                    send(pid, %Event{
                      from_pid: self(),
                      topic: "coagent/help",
                      data: data
                    })
                  end
              end
          end
        end)

        conn

      _ ->
        conn
    end
  end

  # 归一后的 coagent 项：字符串键 map（loader）或裸字符串（旧式），取 id。
  defp coagent_entry_id(entry) when is_map(entry) do
    case Map.get(entry, "id") || Map.get(entry, :id) do
      id when is_binary(id) and id != "" -> [id]
      _ -> []
    end
  end

  defp coagent_entry_id(entry) when is_binary(entry) and entry != "", do: [entry]
  defp coagent_entry_id(_), do: []

  # #971 LPC `coagents` 的 id 是 NPC 的 alias（"ma yu"/"wang chuyi"），ex 的
  # 角色频道键是运行时短 id（characters:<uuid>）。先按旧式 alias 频道找；
  # 找不到时用 startroom 快照按 id/name/aliases 反查 pid。
  defp coagent_pid(coagent_id, startroom) when is_binary(coagent_id) do
    case Kantele.Communication.subscribers("characters:#{coagent_id}") do
      [{_channel, pid, _opts} | _] -> pid
      _ -> coagent_pid_from_startroom(coagent_id, startroom)
    end
  end

  defp coagent_pid(_coagent_id, _startroom), do: nil

  defp coagent_pid_from_startroom(coagent_id, startroom) when is_binary(startroom) do
    (Room.npc_characters_by_id(startroom) || [])
    |> Enum.find_value(fn character ->
      if coagent_match?(character, coagent_id), do: Map.get(character, :pid)
    end)
  end

  defp coagent_pid_from_startroom(_coagent_id, _startroom), do: nil

  defp coagent_match?(character, coagent_id) do
    Map.get(character, :id) == coagent_id or
      Map.get(character, :name) == coagent_id or
      coagent_id in character_aliases(character)
  end

  defp character_aliases(character) do
    meta = Map.get(character, :meta) || %{}
    Map.get(meta, :aliases) || Map.get(meta, "aliases") || []
  end

  # startroom 门控：若 startroom 为 nil/""，则视为旧式无条件通知，返回 true。
  # 否则，仅当帮手 pid 出现在 startroom 的角色列表中时才返回 true。
  defp coagent_in_startroom?(_pid, nil), do: true
  defp coagent_in_startroom?(_pid, ""), do: true

  defp coagent_in_startroom?(pid, startroom) when is_binary(startroom) do
    case Room.npc_characters_by_id(startroom) do
      characters when is_list(characters) ->
        Enum.any?(characters, fn c -> Map.get(c, :pid) == pid end)

      _ ->
        false
    end
  end

  defp coagent_in_startroom?(_pid, _other), do: true

  # 决斗结算（败者端）：若角色死在 competitor 手下，清掉指向胜者的 competitor，
  # 胜负文案由胜者端 announce_duel_victory 广播。
  defp announce_duel_result(
         conn,
         %{meta: %Kantele.Character.PlayerMeta{} = meta} = character,
         killer
       ) do
    attack = PlayerMeta.attack_state(meta)
    competitor_id = attack.competitor

    if not is_nil(competitor_id) and not is_nil(killer) and killer.id == competitor_id do
      case Map.get(killer, :challenge_class) do
        nil ->
          clean_duel_competitor(conn, character, killer)

        class ->
          challenger_win(conn, character, killer, class)
      end
    else
      conn
    end
  end

  defp announce_duel_result(conn, _character, _killer), do: conn

  # 决斗结算（胜者端）：被杀的目标曾是我的 competitor，则广播胜负文案
  defp announce_duel_victory(
         conn,
         %{meta: %Kantele.Character.PlayerMeta{} = meta} = character,
         enemy_id,
         enemy_name
       ) do
    attack = PlayerMeta.attack_state(meta)

    if attack.competitor == enemy_id do
      conn
      |> Broadcast.publish("$N武艺更胜一筹，胜了与$n的一番较量。\n",
        n1: character.name,
        n2: enemy_name || "对手"
      )
    else
      conn
    end
  end

  defp announce_duel_victory(conn, _character, _enemy_id, _enemy_name), do: conn

  # 清掉指向某 competitor 的状态（败者端将自己清空）
  defp clean_duel_competitor(
         conn,
         %{meta: %Kantele.Character.PlayerMeta{} = meta} = character,
         killer
       ) do
    new_meta =
      PlayerMeta.update_attack(meta, fn attack ->
        if attack.competitor == killer.id, do: %{attack | competitor: nil}, else: attack
      end)

    put_character(conn, %{character | meta: new_meta})
  end

  defp clean_duel_competitor(conn, _character, _killer), do: conn

  # LPC inherit/char/challenger.c::win()：摆擂者击败应战者。
  defp challenger_win(conn, character, killer, class) do
    name = Map.get(killer, :name) || "神秘挑战者"
    player_name = character.name

    old_weiwang = Map.get(character.meta.stats, :weiwang, 0) || 0
    stats = %{character.meta.stats | weiwang: ChallengeCombat.win_weiwang(old_weiwang)}
    meta = %{character.meta | stats: stats}
    character = %{character | meta: meta}

    Communication.announce("chat", "#{name}：「哈哈哈」大笑几声。")
    Communication.announce("chat", "#{name}：#{ChallengeCombat.chat_win(class)}")
    Communication.announce("rumor", ChallengeCombat.win_rumor(player_name, name))

    conn = clean_duel_competitor(conn, character, killer)
    finish_challenger(%{id: Map.get(killer, :id)})
    put_character(conn, character)
  end

  # ---- 死亡与重生 ----

  # LPC inherit/char/challenger.c:20-26：
  #   if (!objectp(with_ob) || objectp(who) && who != with_ob) return 0;
  # ex 以 duel 建立的 `meta.combat.competitor` 表达 with_ob；未开赛或无对手时
  # 同样忽略一切伤害，避免围观玩家把摆擂 NPC 提前打死。
  defp challenger_ignores_attacker?(
         %{
           meta: %Kantele.Character.NonPlayerMeta{
             env: env,
             combat: %Combat{competitor: competitor}
           }
         },
         attacker
       ) do
    case {Map.get(env || %{}, "challenge_class"), Map.get(attacker, :id), competitor} do
      {nil, _attacker_id, _competitor} -> false
      {_class, nil, _competitor} -> true
      {_class, attacker_id, competitor} -> is_nil(competitor) or competitor != attacker_id
    end
  end

  defp challenger_ignores_attacker?(_character, _attacker), do: false

  # #968 LPC feature/damage.c:200-206：倒地时若对手是 competitor 且不是 killer，
  # 先走 win()/lost() 竞争结算，不进入死亡/尸体流程。周伯通 lost() 在此发奖励。
  defp competition_lost?(
         %{meta: %Kantele.Character.NonPlayerMeta{combat: %Combat{competitor: id}}},
         %{id: id}
       )
       when is_binary(id),
       do: true

  defp competition_lost?(_character, _attacker), do: false

  @doc false
  # 供定向测试与后续 NPC win/lost 钩子复用；生产路径由 apply_hit/4 调用。
  def resolve_competition_lost(conn, character, attacker),
    do: competition_lost(conn, character, attacker)

  @doc false
  # 供定向测试与后续 NPC win 钩子复用；生产路径由 announce_duel_result/3 调用。
  def resolve_challenger_win(conn, killer) do
    challenger_win(conn, conn.character, killer, Map.get(killer, :challenge_class) || "european")
  end

  defp competition_lost(conn, character, attacker) do
    cond do
      gaibang_jian?(character) ->
        gaibang_competition_lost(conn, character, attacker)

      challenge_class(character) == nil ->
        zhou_competition_lost(conn, character, attacker)

      true ->
        class = challenge_class(character)
        challenger_competition_lost(conn, character, attacker, class)
    end
  end

  @doc false
  def gaibang_jian?(%{meta: %Kantele.Character.NonPlayerMeta{} = meta}) do
    Map.get(meta, :title) == "丐帮九袋长老"
  end

  def gaibang_jian?(_), do: false

  defp challenge_class(%{meta: %{env: env}}) when is_map(env),
    do: Map.get(env, "challenge_class")

  defp challenge_class(_character), do: nil

  # 丐帮简长老 fight.h:lost()：战胜简长老的挑战者获得破布 + have_cloth/newtitle 标记。
  # 对应 LPC：
  #   me = query_competitor();
  #   me->set_temp("newtitle", query("title"));
  #   me->set_temp("have_cloth", 1);
  #   ob = new("/d/gaibang/npc/obj/po-bu");
  #   ob->set("owner", me->name(1));
  #   ob->set("from", this_object()->name(1));
  #   ob->move(this_object());
  #   command("say 厉害，厉害。既然你胜过了我，这块破布就拿去吧。");
  #   command("give po bu to " + me->query("id"));
  #   ::lost();
  #
  # ex 侧：NPC 进程广播 say 文案、复位竞争状态，并向挑战者进程发送
  # `combat/enemy-died`（gaibang_lost: true），由挑战者进程落地 temp 标记
  # + 发放 gaibang:po_bu（meta.owner/me->name(1), meta.from/this_object()->name(1)）。
  defp gaibang_competition_lost(conn, character, attacker) do
    # 1. 房间广播 say 文案（LPC command("say ...")）
    Room.tell_room(
      %Room{id: character.room_id},
      "#{character.name}说道：厉害，厉害。既然你胜过了我，这块破布就拿去吧。\n"
    )

    # 2. 向挑战者（attacker = 玩家）进程发送事件，由其进程落地 temp + 发放破布
    if is_pid(Map.get(attacker, :pid)) do
      send(attacker.pid, %Event{
        from_pid: self(),
        topic: "combat/enemy-died",
        data: %{
          id: character.id,
          name: character.name,
          gaibang_lost: true,
          newtitle: Map.get(character.meta, :title),
          have_cloth: 1,
          item_id: "gaibang:po_bu",
          item_owner: attacker.name,
          item_from: character.name
        }
      })
    end

    # 3. NPC 不死亡，仅重置 vitals/combat（对应 LPC ::lost() 后续处理）
    reset_competition_character(conn, character)
  end

  # 周伯通专属的左右互搏教学结算（保持原路径不变）。
  defp zhou_competition_lost(conn, character, attacker) do
    exp = 20_000 + :rand.uniform(10_000) - 1
    pot = 2_000 + :rand.uniform(1_000) - 1
    sc = 800 + :rand.uniform(300) - 1
    ww = 800 + :rand.uniform(300) - 1
    respect = Kantele.World.NpcActions.Helpers.respect(attacker)

    Room.tell_room(
      %Room{id: character.room_id},
      "\n#{character.name}哎呀一声，抹了抹头上的汗，喜道：这位#{respect}，你的武功真厉害！" <>
        "这样吧，我拜你为师好了。你教我点功夫，我这里有一套可以让双手打架的小伎俩，" <>
        "称之为左右互搏，你有兴趣也可以学学，以后咱们再来玩。\n"
    )

    if is_pid(Map.get(attacker, :pid)) do
      send(attacker.pid, %Event{
        from_pid: self(),
        topic: "combat/enemy-died",
        data: %{
          id: character.id,
          name: character.name,
          exp: exp,
          potential: pot,
          score: sc,
          weiwang: ww,
          mark: "can_learn/zuoyou-hubo/zhou",
          competition: true,
          competition_text:
            "\n#{character.name}同意传授你「左右互搏」。\n\n" <>
              "通过这次的历练，你获得了#{exp}点经验、#{pot}点潜能、" <>
              "#{sc}点江湖阅历及#{ww}点江湖威望。\n"
        }
      })
    end

    reset_competition_character(conn, character)
  end

  # LPC inherit/char/challenger.c::lost() + kungfu/class/generate/<nation>.c::lost()：
  # 顺序为 base chat/rumor/奖励 → 国籍专属赠礼 → ::lost() → unconcious() 覆写。
  defp challenger_competition_lost(conn, character, attacker, class) do
    name = character.name
    player_name = Map.get(attacker, :name) || "无名侠士"
    reward = ChallengeCombat.lost_reward(Map.get(character.meta.stats, :combat_exp, 0) || 0)

    Communication.announce("chat", "#{name}：#{ChallengeCombat.chat_lost(class)}")
    Communication.announce("rumor", ChallengeCombat.lost_rumor(player_name, name))

    reward_data = %{
      id: character.id,
      name: name,
      exp: reward.exp,
      potential: reward.potential,
      score: reward.score,
      weiwang: reward.weiwang,
      mark: "state/challenge_win",
      competition: true,
      competition_text: ChallengeCombat.reward_text(reward)
    }

    {reward_data, conn} =
      case ChallengeCombat.lost_gift(class, nil) do
        nil ->
          {reward_data, conn}

        %{mode: :give} = gift ->
          announce_challenger_gift(character, class, gift)
          {Map.put(reward_data, :drops, [gift.item_id]), conn}

        %{mode: :drop} = gift ->
          announce_challenger_gift(character, class, gift)
          _ = Gift.drop_to_room(character.room_id, gift.item_id)
          {reward_data, conn}
      end

    {chat, _die?} = ChallengeCombat.unconcious(class)

    if is_binary(chat) and chat != "" do
      Communication.announce("chat", "#{name}：#{chat}")
    end

    if is_pid(Map.get(attacker, :pid)) do
      send(attacker.pid, %Event{
        from_pid: self(),
        topic: "combat/enemy-died",
        data: reward_data
      })
    end

    finish_challenger(character)
    reset_competition_character(conn, character)
  end

  defp announce_challenger_gift(character, class, gift) do
    case ChallengeCombat.lost_vision(character.name, class, gift) do
      nil -> :ok
      text when is_binary(text) -> Room.tell_room(%Room{id: character.room_id}, text)
    end
  end

  # LPC `set("finished", 1); call_out("destruct", 0, this_object())`。
  # 延迟到本次事件处理完再清场，避免在 apply_hit 的写回路径里把自身进程关掉。
  defp finish_challenger(%{id: id}) when is_binary(id) and byte_size(id) > 0 do
    if String.starts_with?(id, "challenge-") do
      Kantele.World.Story.Challenger.set_state(:finished)

      Scheduler.schedule_once(50, fn ->
        try do
          Kantele.World.Story.Challenger.despawn_silent()
        rescue
          _e -> :ok
        catch
          :exit, _reason -> :ok
        end
      end)
    else
      :ok
    end
  end

  defp finish_challenger(_character), do: :ok

  defp reset_competition_character(conn, character) do
    v = character.meta.vitals

    vitals = %Vitals{
      v
      | qi: v.max_qi,
        jing: v.max_jing,
        neili: v.max_neili
    }

    character = %{
      character
      | meta: Map.put(character.meta, :combat, Combat.new()),
        status: ""
    }

    put_character(conn, put_vitals(character, vitals))
  end

  # ultra 大宗师不可被击杀：LPC dugu/huang/huoshan/kuihua 的 die/unconcious
  # 都是「吐血闪逝 + chat 本座去也 + destruct」。ex 的 NPC 是世界静态对象，
  # destruct 后无法重生，故等价实现为：闪逝台词 + 满状态复位、不进尸体/死亡流程。
  defp die(conn, %{meta: %{ultra: cfg}} = character, _killer) when is_map(cfg) do
    msgs = Map.get(cfg, :msgs, %{})
    vanish = Map.get(msgs, "vanish", "#{character.name}脸色一变，吐了一口鲜血，身形一闪，消逝不见。")
    chat = Map.get(msgs, "vanish_chat", "在下去也！")

    Kantele.World.Room.tell_room(%{id: character.room_id}, vanish)
    Communication.announce("chat", chat)

    v = character.meta.vitals

    vitals = %Vitals{
      v
      | qi: v.max_qi,
        jing: v.max_jing,
        neili: v.max_neili
    }

    character = %{
      character
      | meta: %{character.meta | vitals: vitals, combat: Combat.new()},
        status: ""
    }

    put_character(conn, character)
  end

  @doc false
  # LPC 自定义 `die()` 的专属死亡广播（如 d/suzhou/npc/wang.c 的 "\n$N死了。\n"）。
  # UCL 侧按规范写 `{npc}` 占位符，Elias 把 `\n` 存成字面反斜杠-n，此处还原换行。
  def death_broadcast(character) do
    case Map.get(character.meta, :death_msg) do
      nil ->
        Messages.death_msg()

      template ->
        template
        |> String.replace("\\n", "\n")
        |> String.replace("{npc}", character.name)
    end
  end

  defp die(conn, character, killer) do
    # 决斗结算：倒在 competitor 手下即败者，清理自身决斗状态（胜负广播在胜者端）
    conn = announce_duel_result(conn, character, killer)
    # 摆擂 win() 会改 weiwang；必须用暂存后的角色继续后续奖励/落盘，
    # 否则旧快照会在 put_character 时把威望惩罚覆盖掉。
    character = current_character(conn)
    conn = Broadcast.publish(conn, death_broadcast(character), n1: character.name)

    # 击杀奖励：经验/潜能之外顺带掉落少量铜钱（A10/N2）与门派贡献（A11/N5）
    # 注意玩家死亡时 meta 为 PlayerMeta（无 loot 字段），需 Map.get 兼容
    victim_id = Map.get(character, :id)
    victim_shen = Map.get(Map.get(character.meta, :stats) || %{}, :shen, 0) || 0

    # LPC `snake.c die()` 的 GIFT_D 猎取奖励：只在蛇且 owner == killer.id、
    # killer.combat_exp <= 500000 时返回 exp/potential/score/bonus_prompt；
    # 与常规奖励合并后经同一 `combat/enemy-died` 事件在击杀者进程落地。
    snake_bonus = SnakeReward.bonus(character, killer)
    base_reward = reward_for(character.meta.stats)

    reward =
      base_reward
      |> Map.merge(Map.take(snake_bonus, [:score, :bonus_prompt]))
      |> Map.put(:exp, base_reward.exp + Map.get(snake_bonus, :exp, 0))
      |> Map.put(:potential, base_reward.potential + Map.get(snake_bonus, :potential, 0))
      |> Map.put(:score, Map.get(base_reward, :score, 0) + Map.get(snake_bonus, :score, 0))
      |> Map.put(:coins, coin_reward())
      |> Map.put(:gongxian, 1)
      |> Map.put(
        :drops,
        (Map.get(character.meta, :loot) || []) ++ SnakeReward.drops(character, killer)
      )
      # Task #1411 条件掉落（四神兽药引）：LPC `wang_get/*` 门控 + 掉后删标记。
      # 门控要在**杀手侧**判定（任务进度在杀手身上），故整段 cfg 随 reward 传过去。
      |> Map.put(:death_items, death_items_cfg(character))
      # 击杀计数字段：供 enemy_died/2 累加 PKS/MKS/WPK 到杀手 meta.combat.temp
      |> Map.put(:can_speak, is_binary(victim_id) && String.starts_with?(victim_id, "player:"))
      |> Map.put(:shen, victim_shen)
      # A-5-c C2：入侵 NPC 死亡 → 携带所属波次 born_time，供杀手侧按
      # LPC invader.c:151-160 写 waidi/born_time + waidi/number。非入侵者为 nil。
      |> Map.put(:waidi_born_time, invader_born_time(character))

    # Q3-stretch：神秘挑战者被击杀 → 通知 Story 登记处收摊（其余死亡为 no-op）
    notify_challenger_killed(character, killer)

    # Q4 入侵：外族 NPC 被击杀 → 通知 Invasion 守护进程（记录计数/全歼判定/广播）
    notify_invasion_killed(character, killer)

    # N3-npc 阶段 C：动态师门目标 NPC 被击杀 → 注销 QuestTarget 并给任务属主打 quest/notice="die"
    notify_quest_target_killed(character)

    # LPC QUEST_OB 多階段追殺鏈：讀 NPC meta.temp["quest_ob"]（= OpenQuest task_id），
    # 通知對應 GenServer 推進階段（NPC1→NPC2→NPC3 / NPC1→NPC2 / 單階段殺人）
    notify_open_quest_killed(character)

    enemy_ids = Enum.map(character.meta.combat.enemies, & &1.id)

    Enum.each(character.meta.combat.enemies, fn enemy ->
      base = %{id: character.id, name: character.name}

      {topic, data} =
        if enemy.id == killer.id do
          {"combat/enemy-died", Map.merge(base, reward)}
        else
          {"combat/enemy-left", base}
        end

      send(enemy.pid, %Event{from_pid: self(), topic: topic, data: data})
    end)

    # 击杀者不在敌人列表（被动挨打致死等单方面战斗）也要拿到结算，
    # 否则奖励凭空消失
    if killer.id not in enemy_ids and Process.alive?(killer.pid) do
      send(killer.pid, %Event{
        from_pid: self(),
        topic: "combat/enemy-died",
        data: Map.merge(%{id: character.id, name: character.name}, reward)
      })
    end

    if npc?(character) do
      # NPC 原地“装死”：dead 标志停掉大脑与心跳，60 秒后原地复活。
      # 不做跨房间瞬移——多次房间频道退订/订阅在特定时序下会以 :error
      # 崩掉 foreman，并在房间存档里堆积重复角色条目。
      character =
        character
        |> Map.put(:status, "#{character.name}的尸体躺在地上。")
        |> Map.put(:meta, Map.put(character.meta, :defeated_by, killer && killer.id))
        |> put_combat(%Combat{dead: true})

      # LPC 自定义 `die(object killer)`（#913 kurong.c）：掉落秘籍 / rumor /
      # 掉落后开门。必须在 Corpse.spawn **之前**跑，否则物品已随背包进尸体。
      maybe_npc_custom_death(character, killer)

      # LPC chard.c make_corpse()：尸体容器在死亡房间生成，死者背包全部移入其中；
      # quarry.c/snake.c die() 的狩猎战利品则由 Corpse.spawn/2 通知击杀者进程结算。
      # 必须在清空背包**之前**调用，否则尸体里没有内容。
      Kantele.World.Corpse.spawn(character, killer)

      # 端口的 NPC 是「原地装死 + 60s 复活」而不是 LPC 的 destruct + 房间 reset
      # 重建，所以把原背包暂存到 meta，复活时还原，避免复活后凭空多一套装备。
      character =
        character
        |> Map.put(:inventory, [])
        |> Map.put(
          :meta,
          Map.put(character.meta, :corpse_inventory, character.inventory || [])
        )

      StatusTracker.mark_dead(character.id)

      conn = put_character(conn, character)
      respawn_ms = respawn_delay(character)
      schedule_self("combat/respawn", %{}, respawn_ms)

      conn
    else
      # #1005a LPC combatd.c:2064-2075：玩家被玩家杀死时，若死者为女性、
      # 经验达标且凶手不是其配偶，则给在线配偶 +1 static/sadly 并私发哀伤文案。
      # 门控与跨进程投递只读死亡前状态，放在尸体/幽灵态改写之前。
      SpouseSadness.notify_death(character, killer)

      # 玩家死亡：LPC chard.c 同样先生成尸体容器（背包全部移入，需回去
      # `get <物品> from <尸体>` 取回），然后灵魂才进地府。
      Kantele.World.Corpse.spawn(character, killer)

      # LPC combatd.c:1929-1935 的严格顺序：先 `victim->clear_condition()`，
      # 再 `apply_condition("die_guard", 6000)`，然后才做惩罚结算（1937-2010）。
      # 顺序不可颠倒：先清后加，die_guard 才不会被自己清掉；惩罚不读 condition，
      # 故放在其后与 LPC 等价。
      conn =
        conn
        |> ConditionEvent.clear_all()
        |> ConditionEvent.grant("die_guard", DieGuard.info(6000))

      # 死亡惩罚结算（LPC combatd.c:1937-2010）：扣 shen/weiwang/combat_exp/score/
      # potential、内力上限 -20，并按生死玄关决定是否掉技能；有死亡保护则跳过。
      # 必须在 set_ghost / 落盘之前，让扣减随角色一起保存。
      {character, _outcome} = DeathPenalty.penalize(character)

      # T1：玩家杀玩家 → 累计 combat/today，按阈值设 need_punish；受害者清 own need_punish
      # （LPC combatd.c 打晕/杀人计数，EX 中 unconcious() 直接转 die，故挂在死亡流程）
      conn = record_player_kill_punish(conn, character, killer)

      # 玩家死亡：进入幽灵态、坠入地府鬼门关，启动白无常 death_stage
      # （对应 LPC bai.c init() → call_out death_stage/2，每 5s 一段台词，共 6 段）。
      # 不再「满血传回出生点」——那是 P0 移植期的死亡简化，
      # 用户实测「被黑虎杀死却直接出现在 baituo:dating」，正是这一简化所致。
      character =
        character
        |> set_ghost(true)
        |> clear_kill_intent()
        # 幽灵态：气血/精元归 1（LPC set("qi"/"jing", 1)），保留各自上限不变
        |> put_vitals(%{character.meta.vitals | qi: 1, jing: 1})
        |> put_combat(Combat.new())
        # 背包已进尸体容器；不落盘会导致重登时把物品凭空恢复一份
        |> Map.put(:inventory, [])

      conn = put_character(conn, character)

      conn = render(conn, CommandView, "text", %{text: "你眼前一黑，魂魄已离体，被带入幽冥地府……\n"})
      conn = Teleport.teleport(conn, Kantele.World.death_room_id())

      # 关键修复：Teleport.teleport 已把 room_id 改为 "death:gate"，必须
      # 从 conn 重新读取 character，否则 start_death_stage 里的 put_character
      # 会把 stale 的 room_id（死亡地点）覆盖回来，导致玩家留在原地不进地府。
      character = current_character(conn)

      # 启动白无常 death_stage：每 5s 一段台词，共 6 段，第 6 段后还阳。
      # 玩家可向白无常「ask 还阳」立即中断并还阳；离开鬼门关则自动中断。
      conn = start_death_stage(conn, character)

      # 落盘已清空的背包：物品此刻在尸体容器里，重登不能凭空恢复。
      Kantele.Character.Records.save(current_character(conn))

      conn
    end
  end

  # ---------------------------------------------------------------------------
  # T1：combat/need_punish + combat/today 计数与清除（LPC combatd.c 打晕/杀人计数）
  #
  # LPC 逻辑（combatd.c）：
  #   MAX_KILL_TIMES_PERMAN = 2  同一受害者当日次数上限
  #   MAX_KILL_TIMES_PERDAY  = 8  当日总次数上限
  #   同一玩家当日打晕 > 2 次 → 凶手 set("combat/need_punish", "这厮逼人太甚，真是岂有此理！")
  #   当日总打晕 > 8 次        → 凶手 set("combat/need_punish", "丧尽天良，大肆屠戮，罪无可恕！")
  #   受害者死亡时             → victim->delete("combat/need_punish")
  #
  # EX 中 unconcious() 直接转 die（feature_damage.ex#L215），故挂在死亡流程。
  # 凶手 meta 位于凶手进程，故经 `combat/punish-count` 事件跨进程更新；
  # 受害者 need_punish 的清除在本进程（victim）直接落地。
  # ---------------------------------------------------------------------------

  defp record_player_kill_punish(conn, %PlayerMeta{} = victim, killer_map) do
    cond do
      not is_player_id(Map.get(victim, :id)) ->
        conn

      not is_player_id(Map.get(killer_map, :id)) ->
        conn

      true ->
        # 1) 受害者死亡：清除自身 combat/need_punish（本进程落地）
        victim = clear_need_punish(victim)
        conn = put_character(conn, victim)

        # 2) 通知凶手进程累计
        pid = Map.get(killer_map, :pid)

        if pid and Process.alive?(pid) do
          send(
            pid,
            %Event{
              from_pid: self(),
              topic: "combat/punish-count",
              data: %{
                victim_id: Map.get(victim, :id),
                victim_name: victim.name
              }
            }
          )
        end

        conn
    end
  end

  defp record_player_kill_punish(conn, _character, _killer), do: conn

  # ---- 事件处理器：凶手进程收到 `combat/punish-count`，累计 today 并设 need_punish ----

  @doc "`combat/punish-count` 事件处理器（凶手进程）。累计 `combat/today` 计数，按阈值设置 `combat/need_punish`。"
  def punish_count(conn, %{data: data}) when is_map(data) do
    character = conn.character

    cond do
      Access.wizardp(character) ->
        conn

      not is_player_id(Map.get(character, :id)) ->
        conn

      true ->
        today_raw = Map.get(character.meta.env, "combat/today") || %{}
        td = div(System.system_time(:second), 86_400)

        # 跨天重置
        today =
          if Map.get(today_raw, "which_day") != td do
            %{"which_day" => td, "total_count" => 0}
          else
            today_raw
          end

        victim_id = Map.get(data, :victim_id)
        victim_count = Map.get(today, victim_id, 0) + 1
        total_count = Map.get(today, "total_count", 0) + 1

        today = Map.put(today, victim_id, victim_count)
        today = Map.put(today, "total_count", total_count)
        today = Map.put(today, "which_day", td)

        # 按阈值设 need_punish（后设的覆盖先设的，与 LPC 先同一人再总次数的顺序一致）
        need_punish =
          cond do
            total_count > 8 ->
              "丧尽天良，大肆屠戮，罪无可恕！"

            victim_count > 2 ->
              "这厮逼人太甚，真是岂有此理！"

            true ->
              Map.get(character.meta.env, "combat/need_punish")
          end

        env = Map.put(character.meta.env || %{}, "combat/today", today)

        # 仅在 need_punish 为非 nil 字符串时写入；否则删除旧键（保持 map 干净）。
        # 注意：if/else 内的变量赋值是块作用域，必须把 if 的返回值赋回 env。
        env =
          if need_punish do
            Map.put(env, "combat/need_punish", need_punish)
          else
            Map.delete(env, "combat/need_punish")
          end

        character = %{character | meta: %{character.meta | env: env}}

        conn = put_character(conn, character)
        conn
    end
  end

  def punish_count(conn, _event), do: conn

  # ---- 辅助 ----

  defp is_player_id(nil), do: false
  defp is_player_id(id) when is_binary(id), do: String.starts_with?(id, "player:")
  defp is_player_id(_id), do: false

  defp clear_need_punish(%PlayerMeta{} = character) do
    env = Map.delete(character.meta.env || %{}, "combat/need_punish")
    %{character | meta: %{character.meta | env: env}}
  end

  defp clear_need_punish(character), do: character

  defp npc?(%{meta: %{combat_config: %{spawn_room_id: spawn_room_id}}})
       when is_binary(spawn_room_id),
       do: true

  defp npc?(_), do: false

  # #913 LPC kurong.c::die(object killer)：
  #
  #   ob = find_object(MIJI);
  #   if (! environment(ob) && random(15) == 1)
  #   {
  #       ob->move(this_object(), 1);
  #       CHANNEL_D->do_channel(this_object(), "rumor", "听说" +
  #               (objectp(kob) ? kob->name(1) : "某人") +
  #               "闯入天龙寺，力战众僧，夺走六脉神剑谱。");
  #   } else
  #       command("chat 天哪！想不到我枯荣饱遭凌辱，天龙威名尽丧我手！");
  #   open_exit();
  #   ::die(killer);
  #
  # 注：LPC 里 `object kob;` 声明后从未赋值，`objectp(kob)` 恒假，所以 rumor
  # 文案永远是「听说某人……」。此处逐字保留该输出，不擅自替换成击杀者姓名。
  defp maybe_npc_custom_death(%{meta: %{death: cfg}} = character, _killer)
       when is_map(cfg) do
    room_id = character.room_id

    # LPC say()/message_vision() 台词：死亡前在房间内广播（如 shizhongyu 的两条遗言）
    # 与 kurong 的全频道 chat/rumor 并发，彼此不干扰；msgs 缺失时保持原行为。
    msgs = Map.get(cfg, :msgs, [])

    if is_list(msgs) and msgs != [] do
      Enum.each(msgs, fn msg ->
        Room.tell_room(%Room{id: room_id}, msg)
      end)
    end

    chance = cfg[:chance] || 1
    item_id = cfg[:item]

    # LPC `! environment(ob)`：单件秘籍还没被任何人拿走（SingletonItems 登记表）。
    droppable = is_binary(item_id) and not Kantele.World.SingletonItems.taken?(item_id)

    if droppable and chance > 0 and :rand.uniform(chance) == 1 do
      case Kantele.World.Story.Gift.drop_to_room(room_id, item_id) do
        :ok ->
          Kantele.World.SingletonItems.register(item_id)

          if is_binary(cfg[:rumor]) do
            Communication.announce("rumor", cfg[:rumor])
          end

        _ ->
          :ok
      end
    else
      if is_binary(cfg[:chat]) do
        Communication.announce("chat", "#{character.name}：#{cfg[:chat]}")
      end
    end

    open_death_exit(character, cfg[:open_exit])
    :ok
  end

  defp maybe_npc_custom_death(_character, _killer), do: :ok

  # Task #1411：把 `death = { items, quest, once }` 摘出来随 reward 传给杀手进程。
  # 没有 items 配置时返回 nil（普通 NPC 零开销）。
  defp death_items_cfg(%{meta: %{death: cfg}}) when is_map(cfg) do
    case Map.get(cfg, :items) do
      [_ | _] = items ->
        %{items: items, quest: Map.get(cfg, :quest), once: Map.get(cfg, :once, false)}

      _ ->
        nil
    end
  end

  defp death_items_cfg(_), do: nil

  # Task #1411 条件掉落：LPC 四神兽 `die()` 的 `wang_get/*` 门控 + 掉后删标记。
  #
  #   if (objectp(me = query_last_damage_from()) &&
  #       me->query("wang_get/虎骨") && me->query("wang_get/虎皮") && userp(me))
  #   { gu->move(me); pi->move(me);
  #     me->delete("wang_get/虎骨", 1); me->delete("wang_get/虎皮", 1); … }
  #
  # ex 用「任务在办」表达 wang_get/* 已置位（阎罗 do_accept → Quest.set_todo），
  # 用 meta.temp 的 :death_item_marks 表达「已掉过」（对应 delete 标记）。
  defp apply_death_items(%{meta: %PlayerMeta{} = meta} = character, reward) do
    case Map.get(reward, :death_items) do
      %{items: items} = cfg when is_list(items) and items != [] ->
        quests = PlayerMeta.quests(meta)
        once = Map.get(cfg, :once, false)

        quest_ok? =
          case Map.get(cfg, :quest) do
            file when is_binary(file) -> not is_nil(Quest.get_todo(quests, file))
            _ -> true
          end

        if quest_ok? do
          victim_id = Map.get(reward, :id) || "npc"
          marks = Map.get(meta.temp || %{}, :death_item_marks) || []

          {granted, marks} =
            Enum.reduce(items, {[], marks}, fn item_id, {acc, mk} ->
              mark = "#{victim_id}|#{item_id}"

              if once and mark in mk do
                {acc, mk}
              else
                {[item_id | acc], [mark | mk]}
              end
            end)

          case Enum.reverse(granted) do
            [] ->
              character

            list ->
              instances =
                Enum.map(list, fn item_id ->
                  %Kalevala.World.Item.Instance{
                    id: Kalevala.World.Item.Instance.generate_id(),
                    item_id: item_id,
                    created_at: DateTime.utc_now()
                  }
                end)

              %{
                character
                | inventory: character.inventory ++ instances,
                  meta: PlayerMeta.put_temp(meta, :death_item_marks, marks)
              }
          end
        else
          character
        end

      _ ->
        character
    end
  end

  defp apply_death_items(character, _reward), do: character

  # LPC open_exit()：`if (here->query("exits")) return;` 否则补回双向出口。
  defp open_death_exit(_character, nil), do: :ok

  defp open_death_exit(character, cfg) do
    here = character.room_id
    zone_id = here |> to_string() |> String.split(":") |> hd()

    if Kantele.World.Room.has_exit_by_id?(here, cfg[:self_dir]) do
      :ok
    else
      if is_binary(cfg[:vision]) do
        Room.tell_room(%{id: here}, cfg[:vision])
      end

      if is_binary(cfg[:self_dir]) and is_binary(cfg[:self_target]) do
        Room.set_exit(here, cfg[:self_dir], "#{zone_id}:#{cfg[:self_target]}")
      end

      if is_binary(cfg[:room]) do
        other = "#{zone_id}:#{cfg[:room]}"

        if is_binary(cfg[:room_vision]) do
          Room.tell_room(%{id: other}, cfg[:room_vision])
        end

        if is_binary(cfg[:room_dir]) and is_binary(cfg[:room_target]) do
          Room.set_exit(other, cfg[:room_dir], "#{zone_id}:#{cfg[:room_target]}")
        end
      end

      :ok
    end
  end

  # Q3-stretch：登记者匹配不上时静默（热路径只做一次 cast，开销可忽略）
  defp notify_quest_target_killed(character) do
    meta = character.meta || %{}
    quester = Map.get(meta, :temp, %{}) |> Map.get("quester")

    if is_binary(quester) and quester != "" do
      Kantele.World.QuestTargetNPC.despawn(character.id)

      case Enum.find(Kantele.Character.Presence.characters(), &(&1.id == quester)) do
        %{pid: pid} when is_pid(pid) ->
          send(pid, %Event{
            from_pid: self(),
            topic: "quest/target-killed",
            data: %{target_id: character.id, target_name: character.name}
          })

        _ ->
          :ok
      end
    end

    :ok
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end

  # LPC QUEST_OB 多階段追殺鏈死亡鉤子：讀取 NPC meta.temp["quest_ob"]（OpenQuest task_id），
  # 呼叫對應 GenServer 的 npc_killed/2 推進任務階段。fail-safe：任務不存在或 NPC 不屬於
  # 該任務時靜默忽略，不影響主死亡流程。
  defp notify_open_quest_killed(character) do
    meta = character.meta || %{}
    task_id = Map.get(meta, :temp, %{}) |> Map.get("quest_ob")

    if is_binary(task_id) and task_id != "" do
      OpenQuest.npc_killed(task_id, character.id)
    end

    :ok
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end

  defp notify_challenger_killed(character, killer) do
    Kantele.World.Story.Challenger.on_died(character.id, killer)
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end

  def respawn(conn, _event) do
    character = conn.character

    case combat_config(character).spawn_room_id do
      nil ->
        conn

      _room_id ->
        StatusTracker.mark_alive(character.id)

        # NPC 配置的气血上限存在 base_*（创伤只削当前值/max），
        # 从 base 还原；不能用 Vitals.new()（那是玩家默认值）
        v = character.meta.vitals

        vitals = %Vitals{
          v
          | qi: v.base_qi,
            max_qi: v.base_qi,
            jing: v.base_jing,
            max_jing: v.base_jing,
            neili: v.base_neili,
            max_neili: v.base_neili
        }

        # 还原死亡时移入尸体容器的原装备（端口 NPC 原地复活，不是 LPC 重建克隆）
        restored_inventory = Map.get(character.meta, :corpse_inventory, []) || []

        meta =
          character.meta
          |> Map.put(:been_cut, nil)
          |> Map.put(:defeated_by, nil)
          |> Map.delete(:corpse_inventory)

        character =
          character
          |> Map.put(:status, "#{character.name} is here.")
          |> Map.put(:meta, meta)
          |> Map.put(:inventory, restored_inventory)
          |> put_vitals(vitals)
          |> put_combat(Combat.new())

        conn
        |> put_character(character)
        |> Broadcast.publish(Messages.revive_msg(), n1: character.name)
    end
  end

  @doc """
  地府还阳（对应 LPC reincarnate/2 + bai.c 白无常自动接引）

  - 解除幽灵态（ghost=false，同步清 session 级 damage.ghost 与持久化 env.ghost）
  - 气血/精元/内力/精力回满（恢复到**自身**上限，不用 Vitals.new 以免重置上限）
  - 传送至武庙（REVIVE_ROOM，对应 LPC move("/d/city/wumiao")）
  - 落点记为 startroom（对应 LPC set("startroom", REVIVE_ROOM)），并落盘
  """
  @doc """
  地府还阳（对应 LPC reincarnate/2 + bai.c 白无常自动接引）。

  由两种途径触发：
  1. 白无常 death_stage 走完 6 段台词后自动还阳；
  2. 玩家向白无常「ask 还阳」立即还阳（中断 pending 的 death_stage）。

  - 解除幽灵态（ghost=false，同步清 session 级 damage.ghost 与持久化 env.ghost）
  - 气血/精元/内力/精力回满（恢复到**自身**上限，不用 Vitals.new 以免重置上限）
  - 传送至武庙（REVIVE_ROOM，对应 LPC move("/d/city/wumiao")）
  - 落点记为 startroom（对应 LPC set("startroom", REVIVE_ROOM)），并落盘
  """
  def revive(conn, _event) do
    character = current_character(conn)

    # 手动 ask 还阳时中断 pending 的白无常 death_stage（避免自动与手动重复还阳）
    conn = cancel_death_stage_timer(conn, character)
    character = current_character(conn)

    character =
      character
      |> set_ghost(false)
      |> put_vitals(full_vitals(character))
      |> put_combat(Combat.new())
      |> set_env(:startroom, Kantele.World.revive_room_id())

    conn = put_character(conn, character)
    conn = render(conn, CommandView, "revive")
    conn = Teleport.teleport(conn, Kantele.World.revive_room_id())

    # 落盘：startroom 变更需持久化，重登回武庙
    Kantele.Character.Records.save(conn.character)

    conn
  end

  # ---- 死亡/还阳辅助 ----

  @doc """
  死亡阶段台词（对应 LPC bai.c death_stage/2）。

  白无常在鬼门关向幽灵玩家逐段念出台词（每 5s 一段，共 6 段），
  第 6 段后执行还阳。玩家离开鬼门关或手动 ask 还阳均会中断。
  """
  def death_stage(conn, %{data: %{stage: stage}}) do
    character = current_character(conn)

    cond do
      # 检查玩家是否还是幽灵态且仍在鬼门关（白无常所在房间）。
      # 若离开鬼门关或已不再幽灵，中断流程（对应 LPC present(ob) 检查）。
      not (ghost?(character) and character.room_id == Kantele.World.death_room_id()) ->
        conn

      true ->
        # 发送当前段台词（LPC tell_object(me, death_msg[stage])）
        conn = Helpers.render_to_player(conn, Enum.at(@death_stage_msgs, stage))

        cond do
          stage == length(@death_stage_msgs) - 1 ->
            # 最后一段：执行还阳（LPC reincarnate() + 移 REVIVE_ROOM）
            do_reincarnate(conn, character)

          true ->
            # 继续下一段（5s 后，对应 LPC call_out("death_stage", 5, ob, stage+1)）
            conn = schedule_next_death_stage(conn, character, stage + 1)
            conn
        end
    end
  end

  defp start_death_stage(conn, character) do
    ref =
      Process.send_after(
        character.pid,
        %Event{
          from_pid: self(),
          topic: "character/death_stage",
          data: %{stage: 0}
        },
        @death_stage_interval_ms
      )

    character = put_death_stage_ref(character, ref)
    put_character(conn, %{character | meta: character.meta})
  end

  defp schedule_next_death_stage(conn, character, next_stage) do
    ref =
      Process.send_after(
        character.pid,
        %Event{
          from_pid: self(),
          topic: "character/death_stage",
          data: %{stage: next_stage}
        },
        @death_stage_interval_ms
      )

    character = put_death_stage_ref(character, ref)
    put_character(conn, %{character | meta: character.meta})
  end

  defp cancel_death_stage_timer(conn, character) do
    ref = get_death_stage_ref(character)
    if ref, do: Process.cancel_timer(ref)

    character = delete_death_stage_ref(character)
    put_character(conn, character)
  end

  # 核心还阳逻辑：由 death_stage 完成段或手动 ask 还阳调用。
  defp do_reincarnate(conn, character) do
    character =
      character
      |> set_ghost(false)
      |> put_vitals(full_vitals(character))
      |> put_combat(Combat.new())
      |> set_env(:startroom, Kantele.World.revive_room_id())

    conn = put_character(conn, character)
    conn = render(conn, CommandView, "revive")
    conn = Teleport.teleport(conn, Kantele.World.revive_room_id())

    # 落盘：startroom 变更需持久化，重登回武庙
    Kantele.Character.Records.save(conn.character)

    conn
  end

  # ---- 死亡/还阳辅助 ----

  defp set_ghost(character, value) do
    damage = Map.put(character.meta.damage || %{}, :ghost, value)
    env = Map.put(character.meta.env || %{}, :ghost, value)
    %{character | meta: %{character.meta | damage: damage, env: env}}
  end

  defp clear_kill_intent(character) do
    case character.meta do
      %Kantele.Character.PlayerMeta{} = meta ->
        %{
          character
          | meta:
              PlayerMeta.update_attack(meta, fn attack ->
                %{attack | killer: [], want_kills: []}
              end)
        }

      _ ->
        character
    end
  end

  defp full_vitals(character) do
    v = character.meta.vitals

    # eff_qi/eff_jing 非 Vitals 结构体字段（heal_up 以 Map.get 动态读写），
    # 用 Map.put 写入，不可用 `%{v | eff_qi: ...}` 结构体更新（会 KeyError）。
    v
    |> Map.put(:qi, v.max_qi)
    |> Map.put(:jing, v.max_jing)
    |> Map.put(:neili, v.max_neili)
    |> Map.put(:jingli, v.max_jingli)
    |> Map.put(:eff_qi, v.max_qi)
    |> Map.put(:eff_jing, v.max_jing)
  end

  defp set_env(character, key, value) do
    %{
      character
      | meta: Map.update(character.meta, :env, %{key => value}, &Map.put(&1, key, value))
    }
  end

  # ---- 死亡/还阳辅助 ----

  defp current_character(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current_character(%{character: character}), do: character

  defp ghost?(character) do
    Map.get(character.meta.damage || %{}, :ghost) == true or
      Map.get(character.meta.env || %{}, :ghost) == true or
      Map.get(character.meta || %{}, :ghost) == true
  end

  defp put_death_stage_ref(character, ref) do
    %{character | meta: PlayerMeta.put_temp(character.meta, :death_stage_ref, ref)}
  end

  defp delete_death_stage_ref(character) do
    %{character | meta: PlayerMeta.delete_temp(character.meta, :death_stage_ref)}
  end

  defp get_death_stage_ref(character) do
    Map.get(character.meta.temp || %{}, :death_stage_ref)
  end

  # ---- 敌人变化 ----

  # 丐帮简长老 fight.h:lost()：挑战者胜仗后，在攻击方进程落地
  # me->set_temp("newtitle"/"have_cloth") 并发放 gaibang:po_bu（meta.owner/from）。
  def enemy_died(conn, %{data: %{gaibang_lost: true} = data}) do
    character = conn.character

    # LPC me->set_temp("newtitle", query("title")) / set_temp("have_cloth", 1)
    temp =
      Map.merge(Map.get(character.meta, :temp) || %{}, %{
        "newtitle" => Map.get(data, :newtitle),
        "have_cloth" => Map.get(data, :have_cloth)
      })

    meta = Map.put(character.meta, :temp, temp)
    character = %{character | meta: meta}
    conn = put_character(conn, character)

    # LPC ob = new(po_bu); ob->set("owner", me->name(1));
    #   ob->set("from", this_object()->name(1)); command("give po bu to ...")
    item_id = Map.get(data, :item_id)
    owner = Map.get(data, :item_owner)
    from_npc = Map.get(data, :item_from)

    conn =
      case item_id && Kantele.World.Items.get(item_id) do
        {:ok, _item} ->
          Helpers.give_item(conn, item_id, meta: %{"owner" => owner, "from" => from_npc})

        _ ->
          conn
      end

    conn
    |> render(CommandView, "text", %{text: "\n你获得了一块破布。\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  def enemy_died(conn, %{data: %{id: id, exp: exp, potential: potential} = reward}) do
    character = conn.character
    combat = Combat.remove_enemy(character.meta.combat, id)

    # P4-C: 地藏王战败 → 置位 DiZangPass，传送通天门，江湖传闻
    # 注意：room-spawned NPC id 由 loader 生成（非 "death:dizangwang"），故按 name 识别。
    {character, conn} =
      if Map.get(reward, :name) == "地藏王" do
        env = Map.put(character.meta.env || %{}, :DiZangPass, true)
        character = %{character | meta: Map.put(character.meta, :env, env)}
        Kantele.Character.Records.save(character)
        Communication.announce("rumor", "听说#{character.name}在十八层地狱中战胜了地藏王，闯过了地藏王关！")
        conn = Teleport.teleport(conn, "death:tianmen")
        # teleport 已更新 conn.character，重新取最新 character
        character = conn.character
        {character, conn}
      else
        {character, conn}
      end

    # P4-D: 孤独（高处不胜寒）战败 → 置位 SkyPass=1，给予精元丹，传送阎罗殿，江湖传闻
    {character, conn} =
      if Map.get(reward, :name) == "高处不胜寒" do
        env = Map.put(character.meta.env || %{}, :SkyPass, true)
        character = %{character | meta: Map.put(character.meta, :env, env)}

        # 给予精元丹物品实例（对应 LPC lost() 给 ob("jingyuandan")）
        case Kantele.World.Items.get("death:jingyuandan") do
          {:ok, _item} ->
            instance = %Kalevala.World.Item.Instance{
              id: Kalevala.World.Item.Instance.generate_id(),
              item_id: "death:jingyuandan",
              created_at: DateTime.utc_now()
            }

            character = %{character | inventory: [instance | character.inventory]}

          _ ->
            :ok
        end

        Kantele.Character.Records.save(character)
        Communication.announce("rumor", "听说#{character.name}战胜了高处不胜寒，夺得精元丹，SkyPass已置位！")
        conn = Teleport.teleport(conn, "death:yanluodian")
        # teleport 已更新 conn.character，重新取最新 character
        character = conn.character
        {character, conn}
      else
        {character, conn}
      end

    # P-D: 心魔战败 → 给予神魂引踪香、传送回子虚观、清理幻境运行态
    {character, conn} =
      if Map.get(reward, :name) == "心魔" do
        character = grant_xinmo_reward(character)

        # 让 teleport 基于「已带奖励」的角色，避免奖励被后续 conn.character 覆盖
        conn = put_character(conn, character)

        conn =
          conn
          |> Map.put(:private, Map.put(conn.private, :maze_room, nil))
          |> Teleport.teleport("liuxi:zixu_guan")

        # teleport 已把房间写入 update_character；作为后续 stats/save 的基准
        character = conn.private.update_character || conn.character
        {character, conn}
      else
        {character, conn}
      end

    # 决斗胜负：若倒下的正是我 competitor，则这边是胜者，广播胜负
    conn = announce_duel_victory(conn, character, id, Map.get(reward, :name))

    # A-5-c C2：击杀入侵 NPC → 按 LPC invader.c:151-160 写 waidi/born_time
    # 与 waidi/number（跨波重置 number=1，同波累加）。非入侵击杀为 no-op。
    character = apply_waidi_kill(character, Map.get(reward, :waidi_born_time))

    # 敌人已死：杀戮意图完结，从 killer/want_kills 移除
    character = clear_kill_intent(character, id)

    # 戒律：击杀少林僧侣破戒（reward.name 子串启发）→ 增 guilty（落盘由下方 Records.save 统一处理）
    character =
      if Precepts.monk_name?(Map.get(reward, :name)) do
        Precepts.violate(character, :kill_monk)
      else
        character
      end

    # 门派贡献：拜师后击杀累积（A11/N5）；玩家才有关注点，NPC meta 防御兼容
    gongxian_gain =
      case Map.get(character.meta, :family) do
        %{name: name} when is_binary(name) and name != "" -> Map.get(reward, :gongxian) || 0
        _ -> 0
      end

    score = Map.get(reward, :score, 0) || 0
    weiwang = Map.get(reward, :weiwang, 0) || 0

    stats = %{
      character.meta.stats
      | combat_exp: character.meta.stats.combat_exp + (exp || 0),
        potential: character.meta.stats.potential + (potential || 0),
        score: (character.meta.stats.score || 0) + score,
        weiwang: (character.meta.stats.weiwang || 0) + weiwang,
        gongxian: (character.meta.stats.gongxian || 0) + gongxian_gain
    }

    coins = (Map.get(character.meta, :coins) || 0) + (Map.get(reward, :coins) || 0)
    character = Map.put(character, :meta, Map.put(character.meta, :coins, coins))
    character = put_stats(character, stats)
    character = maybe_add_reward_mark(character, reward)
    character = apply_quest_kill(character, id)

    # 掉落物直接入包（v0 简化：不做尸体拾取）
    drops =
      Enum.map(Map.get(reward, :drops) || [], fn item_id ->
        %Kalevala.World.Item.Instance{
          id: Kalevala.World.Item.Instance.generate_id(),
          item_id: item_id,
          created_at: DateTime.utc_now()
        }
      end)

    character = %{character | inventory: character.inventory ++ drops}

    # Task #1411：四神兽药引等「条件掉落」——按杀手侧任务进度门控，
    # 对应 LPC `die()` 里 `me->query("wang_get/…")` 与掉后 `delete("wang_get/…")`。
    character = apply_death_items(character, reward)

    # 击杀计数持久化：PKS/MKS/WPK 及正邪细分（对应 LPC combatd.c）。
    # 写入 combat.temp，由 Records.save/1 落盘，登录时 apply_to_character/2 恢复。
    can_speak = Map.get(reward, :can_speak, false)
    victim_shen = Map.get(reward, :shen, 0) || 0

    combat =
      combat
      |> Map.put(
        :temp,
        Map.put(combat.temp, :PKS, Map.get(combat.temp, :PKS, 0) + if(can_speak, do: 1, else: 0))
      )
      |> Map.put(
        :temp,
        Map.put(combat.temp, :MKS, Map.get(combat.temp, :MKS, 0) + if(can_speak, do: 0, else: 1))
      )
      |> Map.put(
        :temp,
        Map.put(combat.temp, :WPK, Map.get(combat.temp, :WPK, 0) + if(can_speak, do: 1, else: 0))
      )
      |> Map.put(
        :temp,
        Map.put(
          combat.temp,
          :WPK_GOOD,
          Map.get(combat.temp, :WPK_GOOD, 0) + if(victim_shen > 500, do: 1, else: 0)
        )
      )
      |> Map.put(
        :temp,
        Map.put(
          combat.temp,
          :WPK_BAD,
          Map.get(combat.temp, :WPK_BAD, 0) + if(victim_shen < -500, do: 1, else: 0)
        )
      )
      |> Map.put(
        :temp,
        Map.put(
          combat.temp,
          :WPK_NOTGOOD,
          Map.get(combat.temp, :WPK_NOTGOOD, 0) + if(victim_shen < 500, do: 1, else: 0)
        )
      )
      |> Map.put(
        :temp,
        Map.put(
          combat.temp,
          :WPK_NOTBAD,
          Map.get(combat.temp, :WPK_NOTBAD, 0) + if(victim_shen > -500, do: 1, else: 0)
        )
      )

    character = put_combat(character, combat)

    # #53 d/wanjiegu/npc/zhongling.c::die()：
    #   if (objectp(killer = query_last_damage_from()))
    #       killer->set_temp("marks/murder_zhongling", 1);
    character = maybe_add_zhongling_murder_mark(character, reward)

    Kantele.Character.Records.save(character)
    share_team_reward(character, exp, potential)

    conn =
      case Map.get(reward, :competition_text) do
        text when is_binary(text) and byte_size(text) > 0 ->
          render(conn, CommandView, "text", %{text: text})

        _ ->
          conn
      end

    conn
    |> finish_help(character, combat)
    |> render(CommandView, "kill-reward", %{
      exp: exp,
      potential: potential,
      score: Map.get(reward, :score, 0),
      bonus_prompt: Map.get(reward, :bonus_prompt)
    })
    |> prompt(CommandView, "prompt", %{})
  end

  defp maybe_add_reward_mark(
         %{meta: %Kantele.Character.PlayerMeta{} = meta} = character,
         %{mark: mark}
       )
       when is_binary(mark) and byte_size(mark) > 0 do
    %{character | meta: PlayerMeta.put_mark(meta, mark, 1)}
  end

  defp maybe_add_reward_mark(character, _reward), do: character

  defp maybe_add_zhongling_murder_mark(
         %{meta: %Kantele.Character.PlayerMeta{} = meta} = character,
         reward
       ) do
    name = Map.get(reward, :name)

    if is_binary(name) and String.contains?(name, "钟灵") do
      %{character | meta: PlayerMeta.put_temp(meta, "marks/murder_zhongling", 1)}
    else
      character
    end
  end

  defp maybe_add_zhongling_murder_mark(character, _reward), do: character

  @doc """
  狩猎战利品结算（`hunting/drops`，由死者进程发出、在**击杀者进程**执行）。

  对应 LPC `quarry.c` / `snake.c` 的 `die()`：`skill = me->query_skill("hunting", 1)`
  必须是击杀者自己的技能等级，所以判定不能放在死者进程里。严格按
  `Kantele.World.Hunting.roll/2` 掷骰，命中的物品 `move(me, 1)` 直接入背包。
  """
  def hunting_drops(conn, %{data: %{drops: drops, victim_name: victim_name}}) do
    character = conn.character
    skill = Stats.skill(Map.get(character.meta, :stats), "hunting")
    resolved = drops |> Hunting.roll(skill) |> Hunting.resolve()

    case resolved do
      [] ->
        conn

      _ ->
        instances =
          Enum.map(resolved, fn {item_id, _item} ->
            %Kalevala.World.Item.Instance{
              id: Kalevala.World.Item.Instance.generate_id(),
              item_id: item_id,
              created_at: DateTime.utc_now()
            }
          end)

        character = %{character | inventory: (character.inventory || []) ++ instances}
        Kantele.Character.Records.save(character)

        conn
        |> put_character(character)
        |> render(CommandView, "text", %{text: Hunting.message(victim_name, resolved)})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  def hunting_drops(conn, _event), do: conn

  # P-D: 把神魂引踪香实例加入背包（物品必须已在世界缓存中，否则不发放）
  defp grant_xinmo_reward(character) do
    case Kantele.World.Items.get("clone_lib:yinzongxiang") do
      {:ok, _item} ->
        instance = %Kalevala.World.Item.Instance{
          id: Kalevala.World.Item.Instance.generate_id(),
          item_id: "clone_lib:yinzongxiang",
          created_at: DateTime.utc_now()
        }

        %{character | inventory: [instance | character.inventory]}

      _ ->
        character
    end
  end

  # 队伍击杀分享（Batch 6 team）：击杀者本队其余存活成员各获部分经验/潜能
  defp share_team_reward(character, exp, potential) do
    case Map.get(character.meta, :team) do
      %{members: members} ->
        others =
          Enum.reject(members, fn member ->
            not Process.alive?(member.pid) || member.pid == character.pid
          end)

        share_exp = div(exp || 0, 2)
        share_pot = div(potential || 0, 2)

        if share_exp > 0 or share_pot > 0 do
          Enum.each(others, fn member ->
            send(member.pid, %Kalevala.Event{
              from_pid: self(),
              topic: "team/xp-share",
              data: %{exp: share_exp, potential: share_pot}
            })
          end)
        end

      _ ->
        :ok
    end
  end

  def enemy_left(conn, %{data: %{id: id}}) do
    drop_enemy(conn, id)
  end

  def halt(conn, %{data: %{id: id}}) do
    drop_enemy(conn, id)
  end

  defp drop_enemy(conn, id) do
    character = conn.character
    combat = Combat.remove_enemy(character.meta.combat, id)

    # 对手停手/离开/倒下：清理对它的杀戮意图
    character = clear_kill_intent(character, id)

    conn
    |> finish_help(character, combat)
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- 点到即止 ----

  defp yield_to(conn, character, attacker) do
    conn
    |> Broadcast.publish(Messages.winner_msg(), n1: attacker.name, n2: character.name)
    |> send_event(attacker.pid, "combat/yield", %{id: character.id, name: character.name})
  end

  def yield(conn, %{data: %{id: id}}) do
    drop_enemy(conn, id)
  end

  # ---- 目标是尸体：拒绝开战 ----

  def reject_dead(conn, %{data: %{id: id, name: name}}) do
    drop_enemy(conn, id)
    |> render(CommandView, "text", %{text: "#{name}已经倒下了。\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- buff 到期 ----

  def buff_expire(conn, %{data: %{key: key} = data}) do
    character = conn.character
    applies = Map.get(data, :applies, %{})

    combat =
      character.meta.combat
      |> Combat.apply_temp(applies)
      |> Combat.remove_buff(key)

    character = put_combat(character, combat)

    conn =
      case Map.get(data, :message) do
        nil -> conn
        message -> render(conn, CommandView, "text", %{text: message})
      end

    conn
    |> put_character(character)
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- 自然回复 ----

  @doc "自然回复循环：受伤时每 #{@regen_interval}ms 自愈一次，满血自动停止"
  def regen(conn, _event) do
    character = conn.character
    vitals = character.meta.vitals
    fighting? = Combat.fighting?(character.meta.combat)

    # ---- 食物/水每心跳扣 1（LPC feature/damage.c#heal_up 食物/水扣减） ----
    water = Map.get(vitals, :water, 0) || 0
    food = Map.get(vitals, :food, 0) || 0
    new_water = if water > 0, do: water - 1, else: 0
    new_food = if food > 0, do: food - 1, else: 0
    vitals = %{vitals | water: new_water, food: new_food}

    # 水归零：玩家停止自然回复（LPC heal_up 水<1 早返回，不做 qi/jing/jingli/neili 回复）
    if new_water < 1 and is_player_id(character.id) do
      character = apply_hunger(conn, character, new_food, new_water, true)
      character = put_vitals(character, vitals)
      schedule_self("vitals/regen", %{}, @regen_interval)

      conn
      |> put_character(character)
      |> render(CharacterView, "vitals")
    else
      # 正常自然回复（qi/jing/neili + max 上限回升）
      vitals = Vitals.regenerate(vitals, character.meta.stats, fighting?)

      # 食物归零：qi/jing 已回复，但不再继续 jingli/neili 修为（LPC heal_up 食<1 早返回）
      # EX Vitals.regenerate 已含 neili 回复，与 LPC 食<1 早返回略有差异，记为已知差异（P9 G1）

      character = apply_hunger(conn, character, new_food, new_water, false)
      character = put_vitals(character, vitals)

      if injured?(vitals) do
        schedule_self("vitals/regen", %{}, @regen_interval)
      end

      conn
      |> put_character(character)
      |> render(CharacterView, "vitals")
    end
  end

  # ---- 食物/水饥饿条件：施加或移除（对应 LPC kungfu/condition/hunger.c） ----
  #
  # food>0 且 water>0 时移除条件；否则若条件未存在则施加（duration 从 0 开始，
  # 后续由 ConditionEvent.tick/2 每秒递增，在 hunger daemon 内分档发作警告/昏厥）。
  defp apply_hunger(conn, character, food, water, _water_zero) do
    if is_player_id(character.id) do
      conds = get_session(conn, "conditions") || %{}
      hunger_active = Map.has_key?(conds, "hunger")

      cond do
        # 食物和水均正常：移除饥饿条件，重置计时
        food > 0 and water > 0 ->
          conn
          |> ConditionEvent.clear_named("hunger")
          |> put_hunger_duration(character, 0)

          character

        # 饥饿/口渴：若条件未存在则施加；已存在则保留（duration 由 daemon 递增）
        not hunger_active ->
          conn
          |> ConditionEvent.grant("hunger", %{"duration" => 0})
          |> put_hunger_duration(character, 0)

          character

        true ->
          character
      end
    else
      character
    end
  end

  defp put_hunger_duration(conn, character, duration) do
    %{conn | character: put_temp_character(character, "hunger/duration", duration)}
  end

  defp put_temp_character(character, key, value) do
    %{character | meta: %{character.meta | temp: Map.put(character.meta.temp || %{}, key, value)}}
  end

  defp injured?(%Vitals{} = vitals) do
    # 当前值未满 或 上限仍低于基础值（创伤未愈）都算需要回复
    vitals.qi < vitals.max_qi or vitals.jing < vitals.max_jing or
      vitals.neili < vitals.max_neili or
      vitals.max_qi < vitals.base_qi or vitals.max_jing < vitals.base_jing or
      vitals.max_neili < vitals.base_neili
  end

  @doc "启动自然回复循环（登录/NPC 生成时调用）"
  def kick_regen(), do: schedule_self("vitals/regen", %{}, @regen_interval)

  # ---- 工具 ----

  defp clean_enemies(combat) do
    %{combat | enemies: Enum.filter(combat.enemies, &Process.alive?(&1.pid))}
  end

  defp decrement_busy(%Combat{busy: busy} = combat) when busy > 0,
    do: %{combat | busy: busy - 1}

  defp decrement_busy(combat), do: combat

  # NPC 战斗闲聊（#144/#954）：忠实移植 LPC inherit/char/npc.c#chat 的战斗分支。
  # 仅 NPC（NonPlayerMeta）在战斗中、且未忙乱（is_busy() 检查）时触发；
  # 以 chat_chance_combat 概率从 chat_msg_combat 随机挑一条。LPC 对 string 执行
  # say()、对 function 执行 evaluate()；转换器把后者降级成字符串，这里交给
  # CombatChat 按载荷形态还原命令，普通台词仍走 Room.tell_room/2。
  defp maybe_combat_chat(conn, %{meta: %Kantele.Character.NonPlayerMeta{}} = character, combat) do
    if Combat.fighting?(combat) and not Combat.busy?(combat) do
      chance = character.meta.chat_chance_combat
      msgs = character.meta.chat_msg_combat

      if is_integer(chance) and chance > 0 and is_list(msgs) and msgs != [] and
           :rand.uniform(100) <= chance do
        line = Enum.random(msgs)
        CombatChat.run(conn, character, line)
      else
        conn
      end
    else
      conn
    end
  end

  defp maybe_combat_chat(conn, _character, _combat), do: conn

  defp notify_left(conn, character, enemy) do
    send(enemy.pid, %Event{
      from_pid: self(),
      topic: "combat/enemy-left",
      data: %{id: character.id}
    })

    conn
  end

  defp dead?(%{meta: %{combat: %Combat{dead: dead}}}), do: dead

  # 兜底：房间角色快照可能滞后（NPC 已死亡但 room 侧 snapshot 未刷新），
  # 此时 StatusTracker 的 ETS 记录是唯一可信来源（对应 status_tracker.ex 的 TODO）。
  defp dead?(%{id: id}) when is_binary(id), do: StatusTracker.dead?(id)

  defp dead?(_), do: false

  # GAP #912：`rude` 是发起方进程按 `RANK_D->query_rude` 算好的贬称（见 room.ex
  # `start_combat/3`），随 ref 一路带到帮手进程，供 `feature/coagent.c` 的
  # 「好个<rude>！你也来添乱？」复用；ref 重建时必须透传，否则帮手侧只能拿到
  # 缺省称谓（与 LPC 不等价）。
  defp ref(character) do
    base = %{
      id: character.id,
      pid: character.pid,
      name: character.name,
      room_id: character.room_id
    }

    base =
      case challenge_class(character) do
        nil -> base
        class -> Map.put(base, :challenge_class, class)
      end

    case Map.get(character, :rude) do
      nil -> base
      rude -> Map.put(base, :rude, rude)
    end
  end

  # ---- 战斗意图（F_ATTACK killer/want_kills/competitor，LPC kill_ob/duel）----
  #
  # 仅玩家维护杀戮意图（NPC meta 为 NonPlayerMeta，无 attack 字段，直接忽略）

  # kill/aggressive 开战即互记意图：攻击方把对手加入 killer，防守方把攻击者加入
  # want_kills（宣告"有人想杀我"）。fight/touxi 不记意图（点到为止类）。
  # duel 则双方互为 competitor（F_ATTACK 决斗，LPC duel 命令：败者倒下分出胜负）。
  defp record_combat_intent(
         %{meta: %Kantele.Character.PlayerMeta{}} = character,
         enemy,
         initiator_id,
         type
       ) do
    character =
      case type do
        t when t in ["kill", "aggressive", "duel"] ->
          if initiator_id == character.id do
            add_attack(character, :killer, enemy.id)
          else
            add_attack(character, :want_kills, enemy.id)
          end

        _ ->
          character
      end

    case type do
      "duel" -> set_competitor(character, enemy.id)
      _ -> character
    end
  end

  # #968 NPC 侧 competitor（LPC F_ATTACK competitor）：duel/competition_with 写入
  # `meta.combat.competitor`；玩家侧仍走 PlayerMeta.attack_competitor。
  defp record_combat_intent(
         %{meta: %Kantele.Character.NonPlayerMeta{} = meta} = character,
         enemy,
         initiator_id,
         type
       ) do
    # GAP #1027 LPC wenwanfu.c::kill_ob `set_temp("my_killer", ob)`：
    # 被 kill/aggressive 开战时记下凶手，供 die/死亡文案读取。
    meta =
      if type in ["kill", "aggressive"] and initiator_id != character.id do
        %{meta | my_killer: enemy.id}
      else
        meta
      end

    character = %{character | meta: meta}

    if type == "duel" do
      combat = meta.combat || Combat.new()
      put_combat(character, %{combat | competitor: enemy.id})
    else
      character
    end
  end

  defp record_combat_intent(character, _enemy, _initiator_id, _type), do: character

  # 角色害死（enemy-died）时已结算完结，双方意图都在攻击方侧移除对手；
  # 对手死亡/离场/停手则各自从 killer/want_kills 移除对方
  defp clear_kill_intent(%{meta: %Kantele.Character.PlayerMeta{}} = character, id) do
    character
    |> remove_attack(:killer, id)
    |> remove_attack(:want_kills, id)
    |> clear_competitor(id)
  end

  defp clear_kill_intent(
         %{meta: %Kantele.Character.NonPlayerMeta{combat: %Combat{} = combat}} = character,
         _id
       ) do
    put_combat(character, %{combat | competitor: nil})
  end

  defp clear_kill_intent(character, _id), do: character

  defp add_attack(%{meta: %Kantele.Character.PlayerMeta{} = meta} = character, key, id) do
    new_meta =
      PlayerMeta.update_attack(meta, fn attack ->
        list = attack[key] || []

        if id in list do
          attack
        else
          Map.put(attack, key, [id | list])
        end
      end)

    %{character | meta: new_meta}
  end

  defp add_attack(character, _key, _id), do: character

  defp remove_attack(%{meta: %Kantele.Character.PlayerMeta{} = meta} = character, key, id) do
    new_meta =
      PlayerMeta.update_attack(meta, fn attack ->
        Map.put(attack, key, List.delete(attack[key] || [], id))
      end)

    %{character | meta: new_meta}
  end

  defp remove_attack(character, _key, _id), do: character

  defp set_competitor(%{meta: %Kantele.Character.PlayerMeta{} = meta} = character, id) do
    new_meta = PlayerMeta.update_attack(meta, fn attack -> %{attack | competitor: id} end)
    %{character | meta: new_meta}
  end

  defp set_competitor(character, _id), do: character

  defp clear_competitor(%{meta: %Kantele.Character.PlayerMeta{} = meta} = character, id) do
    new_meta =
      PlayerMeta.update_attack(meta, fn attack ->
        if attack.competitor == id do
          %{attack | competitor: nil}
        else
          attack
        end
      end)

    %{character | meta: new_meta}
  end

  defp clear_competitor(character, _id), do: character

  defp combat_config(%{meta: %{combat_config: %{} = config}}), do: config
  defp combat_config(_), do: %{}

  defp respawn_delay(character) do
    case combat_config(character) do
      %{respawn_delay: ms} when is_integer(ms) and ms > 0 -> ms
      _ -> @default_respawn_delay
    end
  end

  defp starting_room_id() do
    Kantele.World.start_room_id()
  end

  defp reward_for(victim_stats) do
    exp = max(div(victim_stats.combat_exp, 10), 5)
    %{exp: exp, potential: max(div(exp, 2), 2)}
  end

  defp coin_reward(), do: 5 + :rand.uniform(10)

  # 落盘清理后的战斗状态；若已在助战且已无敌人，触发 coagent/finish 回 startroom
  defp finish_help(conn, character, combat) do
    conn = conn |> put_character(put_combat(character, combat))

    if Combat.helping?(combat) and Enum.empty?(combat.enemies) do
      # combat/finish 由角色自身控制器处理，经自我定时直投（不走房间路由）
      schedule_self("coagent/finish", %{}, 0)
    end

    conn
  end

  defp put_combat(character, combat),
    do: %{character | meta: Map.put(character.meta, :combat, combat)}

  defp put_vitals(character, vitals),
    do: %{character | meta: Map.put(character.meta, :vitals, vitals)}

  defp put_stats(character, stats),
    do: %{character | meta: Map.put(character.meta, :stats, stats)}

  # 击杀登记：把被杀敌人的裸 key（"zone:key" -> "key"）记入玩家的任务进度
  defp apply_quest_kill(%{meta: %Kantele.Character.NonPlayerMeta{}} = character, _enemy_id) do
    character
  end

  defp apply_quest_kill(character, enemy_id) do
    case PlayerMeta.quests(character.meta) do
      nil ->
        character

      quests ->
        bare_key = enemy_id |> String.split(":") |> List.last()

        # 开放任务用裸键，LPC 静态任务用完整 `zone:key`；一次击杀只给每个任务 +1。
        case Quest.register_kill_any(quests, [bare_key, enemy_id]) do
          {:ok, new_quests} ->
            %{character | meta: Map.put(character.meta, :quests, new_quests)}

          _ ->
            character
        end
    end
  end

  defp send_event(conn, pid, topic, data) do
    send(pid, %Event{from_pid: self(), topic: topic, data: data})
    conn
  end

  # Q4 入侵：检查死者是否为入侵 NPC（meta.kind == "invader" 且有 invader_number）
  defp notify_invasion_killed(character, killer) do
    kind = Map.get(character.meta, :kind)
    number = Map.get(character.meta, :invader_number)

    if kind == "invader" and is_integer(number) do
      Kantele.World.Invasion.on_died(number, killer)
    end
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end

  # A-5-c C2：入侵 NPC 本体携带的波次 born_time（LPC invasiond.c:84）。
  # 非入侵 NPC 返回 nil，reward 里的 :waidi_born_time 为 nil → 杀手侧跳过。
  defp invader_born_time(character) do
    if Map.get(character.meta, :kind) == "invader" do
      Map.get(character.meta, :born_time)
    else
      nil
    end
  end

  # A-5-c C2：杀手侧 waidi 状态写入（LPC invader.c:151-160）。
  #   - 杀手 waidi/born_time != 本次波次 born_time → delete("waidi") 后重置：
  #     set born_time + number = 1；
  #   - 同波 → number += 1。
  # ex 落点：meta.env[:waidi] = %{born_time:, number:}（env 即 LPC set() 仓库）。
  # born_time 为 nil（非入侵击杀）时 no-op。
  defp apply_waidi_kill(%{meta: %Kantele.Character.PlayerMeta{}} = character, born_time)
       when is_integer(born_time) do
    env = character.meta.env || %{}
    waidi = Map.get(env, :waidi) || %{}

    new_waidi =
      if Map.get(waidi, :born_time) == born_time do
        # 同波：add("waidi/number", 1)
        %{waidi | number: (Map.get(waidi, :number) || 0) + 1}
      else
        # 跨波/首次：delete("waidi") → set born_time + add number（0+1=1）
        %{born_time: born_time, number: 1}
      end

    %{character | meta: Map.put(character.meta, :env, Map.put(env, :waidi, new_waidi))}
  end

  defp apply_waidi_kill(character, _born_time), do: character
end
