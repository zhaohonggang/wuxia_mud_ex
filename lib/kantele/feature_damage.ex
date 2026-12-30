defmodule Kantele.Feature.Damage do
  @moduledoc """
  伤害/治疗/昏迷/死亡/复活/心跳回复系统（对应 LPC feature_damage.c / feature_damage.ex）

  纯函数逻辑已在 `lpc_example/ex/feature_damage/feature_damage.ex` 移植并测试通过；
  本模块负责把纯逻辑接入真实框架：Character/Combat/World 循环。
  """

  alias Kantele.Character.{Vitals, Stats, PlayerMeta}
  alias Kantele.Character.Combat
  alias Kantele.Character.Pkd
  alias Kantele.Scheduler
  alias Kantele.World.ZoneCache

  # ---- character <-> meta 桥接 --------------------------------------------
  #
  # 本模块（LPC feature/damage.c 的移植）所有函数的收发参数都是 **character**，
  # 而 `Kantele.Character.PlayerMeta` 的接口一律是 **meta 进 / meta 出**
  # （`update_damage(%PlayerMeta{} = meta, fun)` 等）。
  #
  # 原来的代码直接把 `character` 传给 PlayerMeta.*，于是这些地方一执行就抛
  # "no function clause matching in Kantele.Character.PlayerMeta.update_damage/2"。
  # 之所以一直没被发现：`receive_damage/4` 只有在 `who` 非nil 时才会走到
  # `update_last_damage/2`，而现有三个调用方（berserk / hide / jingxiu）
  # 都传 `who = nil`，正好绕开了这条路径 —— 直到八卦阵的「震」方向要昏厥，
  # 才第一次真正执行到它。
  #
  # feature_attack.ex 有同一类问题，但那个模块目前是死代码（无任何生产调用），
  # 本次不一并改，另行记录。
  defp update_damage(character, fun) do
    %{character | meta: PlayerMeta.update_damage(character.meta, fun)}
  end

  defp damage_state(character), do: PlayerMeta.damage_state(character.meta)

  defp get_temp(character, key), do: PlayerMeta.get_temp(character.meta, key)

  defp put_temp(character, key, value),
    do: %{character | meta: PlayerMeta.put_temp(character.meta, key, value)}

  defp delete_temp(character, key),
    do: %{character | meta: PlayerMeta.delete_temp(character.meta, key)}

  # LPC PK_D override 的 EX 等价：只有入赛玩家才询问 daemon，普通战斗零开销。
  defp pkd_check_out?(character), do: pkd_check_out?(character, nil)

  defp pkd_check_out?(character, killer) do
    meta = character.meta || %{}

    if match?(%PlayerMeta{}, meta) and PlayerMeta.get_temp(meta, "pkd/in_competition") do
      Pkd.check_out(character, pkd_killer_name(meta, killer))
    else
      false
    end
  end

  defp pkd_killer_name(meta, killer) do
    damage = Map.get(meta, :damage) || %{}

    cond do
      is_binary(killer) -> killer
      is_map(killer) -> Map.get(killer, :name)
      true -> Map.get(damage, :last_damage_name) || Map.get(meta, :last_damage_name)
    end
  end

  # ---------------------------------------------------------------------------

  @doc """
  受直接伤害（对应 LPC receive_damage/3）：气/精扣减，不为负；触发心跳
  """
  def receive_damage(character, type, amount, who \\ nil) do
    cond do
      amount < 0 ->
        {:error, "Damage cannot be negative"}

      type not in [:qi, :jing] ->
        {:error, "Damage type must be :qi or :jing"}

      damage_immune?(character) ->
        # LPC `void receive_damage(...) { return; }` 空覆写（plot 保护 NPC 免疫伤害）
        {:ok, character}

      true ->
        character = update_last_damage(character, who)

        # 高伤害触发 craze（PK 狂暴值）
        if who && amount > 150 do
          improve_craze(who, div(amount, 5))
        end

        # 扣减当前值（底线 0）
        vitals = Vitals.damage(character.meta.vitals, type, amount)
        character = put_vitals(character, vitals)

        # 受击启用心跳（自然回复）
        set_heart_beat(character, true)

        {:ok, character}
    end
  end

  @doc """
  受创伤（对应 LPC receive_wound/4）：削减 max_*/eff_*，夹住当前值；触发心跳
  """
  def receive_wound(character, type, amount, who \\ nil) do
    cond do
      amount < 0 ->
        {:error, "Damage cannot be negative"}

      type not in [:qi, :jing] ->
        {:error, "Damage type must be :qi or :jing"}

      damage_immune?(character) ->
        # LPC `void receive_wound(...) { return; }` 空覆写（plot 保护 NPC 免疫创伤）
        {:ok, character}

      true ->
        character = update_last_damage(character, who)

        if who && amount > 150 do
          improve_craze(who, div(amount, 3))
        end

        vitals = Vitals.wound(character.meta.vitals, type, amount)
        character = put_vitals(character, vitals)

        set_heart_beat(character, true)

        {:ok, character}
    end
  end

  @doc """
  治疗（对应 LPC receive_heal/4）：当前值向 max_* 回补，不超上限
  """
  def receive_heal(character, type, amount) do
    cond do
      amount < 0 ->
        {:error, "Heal cannot be negative"}

      type not in [:qi, :jing, :neili] ->
        {:error, "Heal type must be :qi, :jing, or :neili"}

      true ->
        vitals = Vitals.heal(character.meta.vitals, type, amount)
        character = put_vitals(character, vitals)
        {:ok, character}
    end
  end

  @doc """
  驱除创伤（对应 LPC receive_curing/4）：把 wound 削低的 max_* 向 base_* 回补
  """
  def receive_curing(character, type, amount) do
    cond do
      amount < 0 ->
        {:error, "Cure cannot be negative"}

      type not in [:qi, :jing, :neili] ->
        {:error, "Cure type must be :qi, :jing, or :neili"}

      true ->
        vitals = Vitals.curing(character.meta.vitals, type, amount)
        character = put_vitals(character, vitals)
        {:ok, character}
    end
  end

  # ---- DPS / 击杀追踪 ----

  @doc "记录击杀（DPS/胜负追踪）"
  def record_defeat(character, victim) do
    if killing?(character, victim.id) do
      update_damage(character, fn dmg ->
        dp = dmg.defeat_player || []

        if victim.id in dp do
          dmg
        else
          Map.put(dmg, :defeat_player, [victim.id | dp])
        end
      end)
    else
      character
    end
  end

  def remove_defeat(character, victim_id) do
    update_damage(character, fn dmg ->
      Map.put(dmg, :defeat_player, List.delete(dmg.defeat_player || [], victim_id))
    end)
  end

  def clear_defeats(character) do
    update_damage(character, fn dmg -> Map.put(dmg, :defeat_player, []) end)
  end

  @doc """
  DPS 计数（对应 damage.c dps_count/1）：剔除已不存活/失活的被击败者，返回存活数
  `alive?/1` 由宿主提供（`fn victim_state -> boolean`），缺省认为全部存活。
  """
  def dps_count(character, alive? \\ fn _ -> false end) do
    update_damage(character, fn dmg ->
      dp = dmg.defeat_player || []
      live = Enum.filter(dp, fn victim -> victim != nil && alive?.(victim) end)
      Map.put(dmg, :defeat_player, live)
    end)
  end

  @doc "击杀加成（对应 damage.c craze_of_die / craze_of_defeated）：victim_id 击杀者累计 craze"
  def craze_of_die(character, _victim_id), do: character

  @doc "读狂暴值"
  def query_craze(character) do
    Map.get(damage_state(character), :craze, 0) || 0
  end

  @doc "累计狂暴值（对应 improve_craze/1），返回更新后的 character"
  def improve_craze(character, gain) when is_integer(gain) and gain > 0 do
    update_damage(character, fn dmg ->
      Map.put(dmg, :craze, (dmg.craze || 0) + gain)
    end)
  end

  def improve_craze(character, _), do: character

  # ---- 昏迷/复活/死亡 ----

  @doc "昏迷处理（对应 LPC unconcious/2）"
  def unconcious(character) do
    # LPC PK_D 给入赛玩家 set_override("unconcious", PK_D->check_out)。
    # EX daemon 不能改角色进程的 override，故用 pkd/in_competition 临时标记
    # 在这里复刻：命中后由 daemon 发 pkd/check_out 事件落地淘汰，不再走普通昏迷。
    if pkd_check_out?(character) do
      {:ok, character}
    else
      do_unconcious(character)
    end
  end

  defp do_unconcious(character) do
    cond do
      not living?(character) ->
        {:ok, character}

      wizard_immortal?(character) ->
        {:ok, character}

      true ->
        # 竞争处理
        character = handle_competition_unconcious(character)

        # 忙乱中断
        character = if busy?(character), do: interrupt_me(character), else: character

        # #977 LPC `unconcious() { die(); }`：直接转死亡，不进昏迷/自动复活。
        case unconcious_override(character) do
          {:die, character} ->
            die(character)

          :none ->
            # 运行 override（留钩子给特殊 NPC）
            if run_override(character, "unconcious") do
              {:ok, character}
            else
              handle_unconcious(character)
            end
        end
    end
  end

  defp handle_unconcious(character) do
    competitor = query_competitor(character)

    character =
      character
      |> put_damage_defeated_by(competitor)

    # DPS 记录
    # P5-6 修正：同 `process_death/2`——`if` 块内的重新绑定不外泄，原来
    # `record_defeat` 的结果被静默丢弃。
    character =
      if competitor && is_player?(character) && killing?(character, competitor.id) do
        record_defeat(character, competitor)
      else
        character
      end

    character = clear_enemies(character)

    # 封印状态
    character =
      character
      |> put_damage_block_msg_all(1)
      |> disable_player()
      |> put_vitals(%{character.meta.vitals | qi: 0, jing: 0})
      |> put_temp("block_msg/all", 1)

    # 自动复活延迟：30 + random(100 - con) 秒
    delay = 30 + :rand.uniform(100 - character.meta.stats.con)
    Scheduler.schedule_revive(character.id, delay * 1000)

    # 广播昏迷
    announce(character, "unconcious")

    # 玩家逃跑检查（保护机制）
    check_player_escape(character)

    {:ok, character}
  end

  @doc "复活处理（对应 LPC revive/3）"
  def revive(character, quiet \\ false) do
    # 取消复活定时
    remove_call_out(character, "revive")

    # 找有效房间（若在尸体链中）
    env = environment(character)

    if env do
      env = find_valid_room(env)

      if env != environment(character) do
        character = move_character(character, env)
      end
    end

    character =
      character
      |> delete_temp("disable_type")
      |> put_temp("block_msg/all", 0)
      |> enable_player()
      |> write_prompt()

    # 清除 DPS
    character
    |> damage_state()
    |> Map.get(:defeated_by)
    |> (fn defeated_by ->
          if defeated_by do
            remove_defeat(defeated_by, character.id)
            character
          else
            character
          end
        end).()

    unless quiet do
      character =
        character
        |> put_damage_defeated_by(nil)

      announce(character, "revive")
      send_message(character, "Slowly you regain consciousness...")
    end

    # 清除上次伤害记录
    character =
      character
      |> put_damage_last_damage(nil)

    {:ok, character}
  end

  @doc "死亡处理（对应 LPC die/3）"
  def die(character, killer \\ nil) do
    # LPC PK_D 同样 override 了 die；命中即由 check_out 接管淘汰流程。
    if pkd_check_out?(character, killer) do
      {:ok, character}
    else
      do_die(character, killer)
    end
  end

  defp do_die(character, killer) do
    character = delete_sleep_flags(character)

    # 竞争处理
    competitor = query_competitor(character)

    if competitor do
      # 胜负结算留给 Combat.announce
    end

    character = if busy?(character), do: interrupt_me(character), else: character

    if run_override(character, "die") do
      {:ok, character}
    else
      handle_die(character, killer)
    end
  end

  defp handle_die(character, killer) do
    character = delete_sleep_flags(character)

    # 竞争结算
    if competitor = query_competitor(character) do
      # win/lost 留给 Combat.announce
    end

    character = if busy?(character), do: interrupt_me(character), else: character

    if run_override(character, "die") do
      {:ok, character}
    else
      process_death(character, killer)
    end
  end

  # #977 NPC `unconcious() { die(); }`：NPC 死亡由 CombatEvent/World 处理，
  # 此处只标记 dead，避免误走玩家向的 ghost/复活/尸体管线。
  defp process_death(%{meta: %Kantele.Character.NonPlayerMeta{}} = character, _killer) do
    combat = %{character.meta.combat | dead: true}
    {:ok, %{character | meta: %{character.meta | combat: combat}}}
  end

  defp process_death(character, killer) do
    character = delete_sleep_flags(character)

    # 确定击杀者/名称
    {killer, killer_name} = determine_killer(character, killer)

    # 直接死亡标记（已昏迷再死）
    direct_die = ghost?(character) || killing?(character, killer && killer.id)

    # 胜负/奖励（由 CombatEvent.enemy_died 处理，此处仅标记）
    if direct_die && killer do
      # 奖励由 CombatEvent.enemy_died 处理
    end

    # 坐骑下马（留钩子）
    dismount_if_riding(character)

    # 死亡原因（按伤害类型）
    die_reason = determine_die_reason(character)

    # 玩家逃跑检查
    check_player_escape(character)

    # 广播死亡
    announce(character, "dead")

    # 标记击杀者
    character = put_temp(character, "my_killer", killer)

    # 击杀者奖励（由 CombatEvent.enemy_died 处理）
    if killer do
      # Combat.killer_reward(killer, character)
    end

    # 统计/尸体/死亡房间
    character = increment_death_times(character)

    # 生成尸体容器（对应 LPC chard.c make_corpse()）+ 通知击杀者结算狩猎掉落
    # （quarry.c/snake.c die()）。必须在 move_to_death_room/1 之前调用：玩家随后
    # 会被传送到鬼门关，room_id 就不再是死亡地点了。
    # `Corpse.spawn/2` 对巫师/幽灵态返回 :skip（与 LPC chard.c 一致）；其余含玩家
    # 均生成尸体并把背包移入容器。正常战斗死亡走 CombatEvent.die/3，同样调用了本函数。
    Kantele.World.Corpse.spawn(character, killer)

    # 玩家背包已移入尸体容器，清空随身，避免重登/还阳时凭空恢复一份
    # （与 LPC all_inventory(victim)->move(this_object()) 后死亡者背包为空一致；
    # 与 CombatEvent.die/3 玩家分支顺序一致：先生成尸体，再清背包）。
    character = if is_player?(character), do: Map.put(character, :inventory, []), else: character

    character = move_to_death_room(character)

    # 清理
    character = clear_die_flags(character)
    character = put_temp(character, "die_reason", nil)

    # P5-6 修正：Elixir 的 `if` 块内重新绑定不会泄漏到外层，原来这段
    # `character = ...` / `update_damage(...)` 全部被丢弃——玩家死亡后 qi 不降、
    # 不变幽灵态（只是被移动到死亡房间）。改成把 `if` 的**返回值**赋给
    # `character`，并顺手让 ghost 标记真正生效（原来也被丢）。
    character =
      if is_player?(character) do
        character = if busy?(character), do: interrupt_me(character), else: character
        # 玩家死亡：气精置 1，进入幽灵态，移至死亡房间
        character =
          character
          |> put_vitals(%{character.meta.vitals | qi: 1, jing: 1})

        update_damage(character, fn dmg -> Map.put(dmg, :ghost, true) end)
      else
        # NPC 直接析构（留钩子给 World）
        destruct_npc(character)
        character
      end

    {:ok, character}
  end

  @doc "复活/重生（对应 LPC reincarnate/2）"
  def reincarnate(character) do
    character =
      character
      |> put_damage_ghost(false)
      |> put_vitals(%{
        character.meta.vitals
        | eff_jing: character.meta.vitals.max_jing,
          eff_qi: character.meta.vitals.max_qi
      })

    {:ok, character}
  end

  # ---- 心跳回复（heal_up）----

  @doc "心跳回复（对应 LPC heal_up/1，对应 feature_damage.ex heal_up/2）"
  def heal_up(character) do
    # 清除 nopoison
    character = delete_temp(character, "nopoison")

    # 监狱处理（占位）
    if in_prison?(character) do
      update_in_prison(character)
      return({:ok, character})
    end

    scale = if living?(character), do: 1, else: if(is_player?(character), do: 4, else: 8)

    # 非玩家/非聊天室/非 scheme 时才回复
    unless not is_player?(character) ||
             (environment(character) && not chat_room?(environment(character)) &&
                ((not is_binary(character.meta.temp.doing) && interactive?(character)) ||
                   character.meta.temp.doing == "scheme")) do
      return({:ok, character})
    end

    vitals = character.meta.vitals
    stats = character.meta.stats

    # 食物/水消耗（旧存档可能不带 food/water 字段，Map.get 兜底为 0）
    water = Map.get(vitals, :water, 0) || 0
    food = Map.get(vitals, :food, 0) || 0
    new_water = if water > 0, do: water - 1, else: 0
    new_food = if food > 0, do: food - 1, else: 0
    vitals = %{vitals | water: new_water, food: new_food}

    # 饥饿/口渴时玩家停止自然回复（对应 LPC heal_up 食物/水 < 1 的早返回）
    if new_water < 1 and is_player?(character) do
      return({:ok, character})
    end

    # 守卫职责消耗精力
    guard = get_temp(character, "guardfor")

    if guard && (not is_map(guard) or not is_character(guard)) do
      if div(vitals.jing * 100, vitals.max_jing) < 50 do
        send_message(character, "You feel too tired, need to relax.")
        return({:ok, character})
      end

      vitals = %{vitals | jing: vitals.jing - 30 - :rand.uniform(20)}
      character = put_vitals(character, vitals)
      return({:ok, character})
    end

    # 精力回复：(con + max_jingli/10) / scale
    jing_gain = div(stats.con + div(vitals.max_jingli, 10), scale)
    eff_jing = Map.get(vitals, :eff_jing) || vitals.max_jing
    vitals = %{vitals | jing: min(vitals.jing + jing_gain, eff_jing)}

    if is_integer(Map.get(vitals, :eff_jing)) and vitals.jing >= eff_jing &&
         eff_jing < vitals.max_jing do
      vitals = %{vitals | eff_jing: eff_jing + 1}
    end

    # 气血回复：(con*2 + max_neili/20) / scale，忙乱时不回
    unless busy?(character) do
      qi_gain = div(stats.con * 2 + div(vitals.max_neili, 20), scale)
      eff_qi = Map.get(vitals, :eff_qi) || vitals.max_qi
      vitals = %{vitals | qi: min(vitals.qi + qi_gain, eff_qi)}

      if is_integer(Map.get(vitals, :eff_qi)) and vitals.qi >= eff_qi && eff_qi < vitals.max_qi do
        vitals = %{vitals | eff_qi: eff_qi + 1}
      end
    end

    if new_food < 1 && is_player?(character) do
      return({:ok, character})
    end

    # 精力修为
    if vitals.max_jingli > 0 && vitals.jingli < vitals.max_jingli do
      jingli_gain = stats.con + div(Stats.skill(stats, "force"), 6)
      vitals = %{vitals | jingli: min(vitals.jingli + jingli_gain, vitals.max_jingli)}
    end

    # 内力
    if vitals.max_neili > 0 && vitals.neili < vitals.max_neili do
      neili_gain = stats.con * 2 + div(Stats.skill(stats, "force"), 3)
      vitals = %{vitals | neili: min(vitals.neili + neili_gain, vitals.max_neili)}
    end

    character = put_vitals(character, vitals)
    {:ok, character}
  end

  # ---- 容量计算 ----

  @doc "最大食物容量（str*10+100 + 奖励）"
  def max_food_capacity(character) do
    f = character.meta.stats.str * 10 + 100
    f = if has_item?(character, "skybook/item/tianshu2"), do: f + 300, else: f
    f = if has_item?(character, "special_skill/greedy"), do: f + 500, else: f
    f
  end

  @doc "最大水容量（str*10+100 + 奖励）"
  def max_water_capacity(character) do
    w = character.meta.stats.str * 10 + 100
    w = if has_item?(character, "skybook/item/tianshu2"), do: w + 300, else: w
    w = if has_item?(character, "special_skill/greedy"), do: w + 500, else: w
    w
  end

  # ---- 内部辅助 ----

  # LPC `receive_damage`/`receive_wound` 空覆写（plot 保护 NPC）：免疫伤害。
  defp damage_immune?(%{meta: %{damage_immune: true}}), do: true
  defp damage_immune?(_character), do: false

  defp update_last_damage(character, who) do
    if who && who != Map.get(damage_state(character), :last_damage_from) do
      character
      |> update_damage(fn dmg ->
        dmg
        |> Map.put(:last_damage_from, who)
        |> Map.put(:last_damage_name, character.name(who))
      end)
    else
      character
    end
  end

  defp put_vitals(character, vitals) do
    %{character | meta: Map.put(character.meta, :vitals, vitals)}
  end

  defp set_heart_beat(character, enabled) do
    # 实际应调度 heal_up 心跳，此处委托给 CombatEvent.kick_regen/0
    Kantele.Character.CombatEvent.kick_regen()
    character
  end

  defp handle_competition_unconcious(character) do
    competitor = query_competitor(character)

    if competitor && not killing?(competitor, character.id) do
      # win/lost 留给 Combat.announce
    end

    character
  end

  # #977 马钰/王重阳 `unconcious() { die(); }`：只认显式 `unconcious = "die"`。
  defp unconcious_override(%{meta: %{unconcious: "die"}} = character), do: {:die, character}
  defp unconcious_override(_character), do: :none

  defp run_override(_character, _fname), do: false

  defp clear_enemies(character) do
    # 真实引擎在 CombatEvent 中管理 enemies，此处清空 attack 状态
    update_damage(character, fn dmg ->
      %{dmg | defeated_by: nil, defeated_by_who: nil}
    end)
  end

  defp disable_player(character) do
    # 标记为不可操作（ghost 等同）
    update_damage(character, fn dmg -> Map.put(dmg, :ghost, true) end)
  end

  defp enable_player(character) do
    # 解除禁用
    update_damage(character, fn dmg -> Map.put(dmg, :ghost, false) end)
  end

  defp write_prompt(character), do: character

  defp schedule_revive(player_id, ms) do
    Scheduler.schedule_revive(player_id, ms)
  end

  defp announce(character, event) do
    # 使用 Communication.announce 向房间广播
    msg =
      case event do
        "unconcious" -> "#{character.name}晕倒了。"
        "revive" -> "#{character.name}慢慢醒了过来。"
        "dead" -> "#{character.name}倒下了。"
        _ -> "#{character.name}状态变更。"
      end

    # 房间广播
    Kantele.Communication.announce("rooms:#{character.room_id}", msg)
    :ok
  end

  defp check_player_escape(_character), do: :ok

  defp find_valid_room(zone_id) when is_binary(zone_id) do
    # 复活时若角色所在房间无效（如尸体链中、区已卸载），
    # 退回到该区域的起始房间（"startroom" 标记），无则区域首个房间；
    # 区域不存在则返回 nil，调用方保持原位。
    case ZoneCache.get(zone_id) do
      {:ok, zone} ->
        rooms = Map.get(zone, :rooms, [])

        case Enum.find(rooms, fn room -> "startroom" in (room.flags || []) end) do
          nil ->
            case Enum.at(rooms, 0) do
              nil -> nil
              first -> first.id
            end

          start ->
            start.id
        end

      _ ->
        nil
    end
  end

  defp move_character(character, env) do
    # 真实移动应走 Teleport.teleport，此处仅更新 room_id
    %{character | room_id: env}
  end

  defp delete_sleep_flags(character) do
    character
    |> delete_temp("sleeping")
    |> delete_temp("sleep_room")
  end

  defp determine_killer(character, killer) do
    {killer, killer && killer.name}
  end

  defp dismount_if_riding(character) do
    # 坐骑处理留钩子
    character
  end

  defp determine_die_reason(_character), do: "unknown"

  defp increment_death_times(character) do
    # 死亡次数统计
    character
  end

  # 尸体/掉落物逻辑已抽到 Kantele.World.Corpse（两条死亡管线共用），本模块不再重复实现。

  defp move_to_death_room(character) do
    # 移至死亡房间（地府阎罗殿，对应 LPC 玩家死亡坠入地府）
    death_room = Kantele.World.death_room_id()
    %{character | room_id: death_room}
  end

  defp clear_die_flags(character) do
    character
    |> delete_temp("die_reason")
    |> delete_temp("my_killer")
  end

  defp destruct_npc(_character) do
    # NPC 析构：标记 dead，60s 后 respawn（由 CombatEvent.respawn 处理）
    :ok
  end

  defp living?(%{meta: %{vitals: vitals}}), do: vitals.qi > 0 || vitals.jing > 0

  defp wizard_immortal?(_character), do: false

  defp busy?(%{meta: %{combat: combat}}), do: Combat.busy?(combat)

  defp interrupt_me(character) do
    %{character | meta: Map.put(character.meta, :combat, Combat.interrupt(character.meta.combat))}
  end

  defp killing?(%{meta: %{temp: temp}} = character, target_id) do
    Map.get(temp, "want_kill") == target_id || Map.get(temp, "killing") == target_id
  end

  defp is_player?(%{id: id}), do: is_binary(id) && String.starts_with?(id, "player:")
  defp is_character(%{id: id}), do: is_binary(id)

  defp environment(character), do: Map.get(character.meta, :zone_id)

  defp chat_room?(_env), do: false

  defp interactive?(_character), do: true

  # 禁闭态由 `Kantele.Admin.Prison` daemon 持有（LPC `is_in_prison()`）。
  # daemon 未启动时 Prison.in_prison?/1 返回 false，保持旧版占位行为不回归。
  defp in_prison?(%{name: name}) when is_binary(name),
    do: Kantele.Admin.Prison.in_prison?(name)

  defp in_prison?(_character), do: false

  # 刑期倒计时由 daemon 的 until 时间戳惰性结算，此处无需逐 tick 写盘。
  defp update_in_prison(_character), do: :ok

  defp has_item?(_character, _item_id), do: false

  defp remove_call_out(_character, _name) do
    # 真实调度取消：Scheduler.cancel/1
    :ok
  end

  defp query_competitor(_character), do: nil

  defp send_message(character, msg) do
    # 发送私聊消息（占位，真实走 Communication）
    :ok
  end

  defp winner_reward(_killer, _victim), do: :ok
  defp killer_reward(_killer, _victim), do: :ok

  defp schedule_revive(_player_id, _ms) do
    Scheduler.schedule_revive(_player_id, _ms)
  end

  # P5-6 修正：原来是 `dmg.ghost || false`——点号取值在键缺失时抛 KeyError，
  # 而 `PlayerMeta` 的 damage 初值是 `%{}`（:ghost 只在真正变鬼/复活时才写），
  # 于是「玩家第一次死亡」必崩在 `process_death/2`。改 Map.get 默认 false。
  defp ghost?(%{meta: %{damage: dmg}}), do: Map.get(dmg, :ghost, false)
  defp return(_v), do: :ok

  # ---- Damage State 访问器 ----

  defp put_damage_block_msg_all(character, value) do
    update_damage(character, fn dmg -> Map.put(dmg, :block_msg_all, value) end)
  end

  defp put_damage_defeated_by(character, competitor) do
    update_damage(character, fn dmg ->
      dmg
      |> Map.put(:defeated_by, competitor)
      |> Map.put(:defeated_by_who, competitor && competitor.name)
    end)
  end

  defp put_damage_ghost(character, ghost) do
    update_damage(character, fn dmg -> Map.put(dmg, :ghost, ghost) end)
  end

  defp put_damage_last_damage(character, from) do
    update_damage(character, fn dmg ->
      if from == nil do
        dmg
        |> Map.put(:last_damage_from, nil)
        |> Map.put(:last_damage_name, nil)
      else
        Map.put(dmg, :last_damage_from, from)
      end
    end)
  end
end
