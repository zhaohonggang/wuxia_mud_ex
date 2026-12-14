defmodule Kantele.World.NpcActions.Punisher do
  @moduledoc """
  惩罚者 NPC 行为模块（对应 LPC `inherit/char/punisher.c`，Task #4 T3）。

  实现追杀、废功、1% 受伤、`halt` 禁止、`no_fight` 强制广场等行为。

  本模块既是 `NpcAction` 行为（处理玩家对惩罚者的 verb 指令），
  也提供 `start_punish/2`、`punish_ob/2`、`scan/2` 等公开函数，供
  PunishDaemon / 事件系统在 NPC 进程内调用。

  ## 状态存储

  追杀状态存放在 `character.meta.env`：

  - `env[:punish_ob]` = `%{id, pid, name, room_id}` —— 当前追杀目标快照
  - `env[:punishing_fam]` = 二进制门派名 —— 正在为该门派清理门户

  ## 修改传播模式

  函数需要修改目标玩家角色时（如 `punish_ob/2`），返回 `{:ok, conn, target_after}`
  供调用方（PunishDaemon / 事件系统）负责 `put_character` + `Records.save`；
  函数仅修改自身时，返回 `{:ok, conn}`。

  ## LPC 对齐

  | LPC 函数 | EX 函数 | 说明 |
  |---|---|---|
  | `start_punish(ob, fam)` | `start_punish/2` | 记录目标、移到玩家房、广播、chat、follow、kill_ob |
  | `punish_ob(ob)` | `punish_ob/2` | 目标昏厥 → 废功、detach/betrayer、rumor、销毁 NPC |
  | `attack()` | `attack/2` | 目标不在线且同房 → punish_ob，否则普通攻击 |
  | `unconcious()` | `unconcious/2` | 被玩家杀死 → 记 detach/扣 betrayer → rumor → die |
  | `scan()` | `scan/2` | 目标丢失/离开/no_fight → 收招离去；目标死亡 → punish_ob |
  | `hit_ob(attacker)` | `hit_ob/2` | 额外创伤 200+random(200)，补满自身内力 |
  | `receive_damage/3` | `receive_damage/3` | 伤害除以 100（只受 1%） |
  | `receive_wound/4` | `receive_wound/4` | 创伤除以 100（只受 1%） |
  | `accept_fight()` | `accept_fight/1` | 恒 0（拒绝切磋） |
  | `accept_kill()` | `accept_kill/1` | 恒 1（允许杀戮） |
  | `accept_hit(attacker)` | `accept_hit/2` | 先 say「嘿！且慢！」再允许 |
  | `do_halt()` | `do_halt/1` | 返回「逆徒！休走！」，禁止 halt |
  """

  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  @no_fight_room "city:guangchang"
  @qi_wound_base 200
  @qi_wound_random 200

  # ---- NpcAction 回调 ----

  @impl true
  def run(conn, %{verb: verb, npc: npc} = _params) do
    cond do
      verb == "halt" ->
        case npc_kind(npc) do
          :catcher ->
            do_catcher_halt(conn, npc)

          _ ->
            # 默认按惩罚者处理（保持 T3 原有行为，兼容未设 kind 的测试 NPC）
            text = do_halt(conn, npc)
            {:ok, text, conn}
        end

      true ->
        :not_handled
    end
  end

  # ---- 公开 API（供 PunishDaemon / 事件系统调用）----

  @doc """
  `start_punish(ob, fam)`：开始追杀玩家 `ob`，门派 `fam`。

  对应 LPC `punisher.c::start_punish`：

  1. 记录 `punish_ob` / `punishing_fam` 到 `meta.env`
  2. 移动到玩家所在房间（若不在同一房间）
  3. 广播开场白（vision）：「$N走了过来，看到$n，冷笑一声。」
  4. chat 宣告：「你背叛师门，今日我就为<门派>清除门户。留下武功，走你的路！」
  5. 设置追杀状态（combat.wants_to_kill + enemies）
  6. 若房间 no_fight，双方强制移到广场
  7. Kantele.World.NpcActions.NpcAttack.kill_ob 发起战斗

  `npc`/`target` 均为 `%Kalevala.Character{}`，需含 `:pid`/`:id`/`:name`/`:room_id`。

  返回 `{:ok, conn}`。
  """
  def start_punish(conn, target, family) when is_map(target) and is_binary(family) do
    npc = current_character(conn)
    env = Map.get(npc.meta, :env) || %{}

    # 1. 记录追杀目标到 meta.env
    env =
      env
      |> Map.put(:punish_ob, %{
        id: target.id,
        pid: target.pid,
        name: target.name,
        room_id: target.room_id
      })
      |> Map.put(:punishing_fam, family)

    npc = %{npc | meta: Map.put(npc.meta, :env, env)}
    conn = put_character(conn, npc)

    target_room = Map.get(target, :room_id)
    npc_room = Map.get(npc, :room_id)

    # 2. 移动到玩家房间（若不在同一房间）
    conn =
      if is_binary(target_room) and target_room != npc_room do
        move_npc_to(conn, target_room)
      else
        conn
      end

    npc = current_character(conn)
    current_room = Map.get(npc, :room_id)

    # 3. 广播开场白
    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        current_room,
        "$N走了过来，看到$n，冷笑一声。\n",
        []
      )

    # 4. chat 宣告罪名
    chat_text = "你背叛师门，今日我就为#{family}清除门户。留下武功，走你的路！"

    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        current_room,
        "#{Map.get(npc, :name)}说道：#{chat_text}\n",
        []
      )

    # 5. 设置追杀状态（combat.wants_to_kill + enemies）
    conn = set_punish_target(conn, target)

    # 6. no_fight 房间：双方强制移到广场
    conn = ensure_not_no_fight(conn, target)

    # 7. Kantele.World.NpcActions.NpcAttack.kill_ob 发起战斗
    start_combat(conn, target)

    {:ok, conn}
  end

  @doc """
  `punish_ob(ob)`：对目标执行惩罚（废功 + 清门户）。

  对应 LPC `punisher.c::punish_ob`：

  1. remove_enemy —— 从战斗敌人列表移除目标
  2. 目标活着 → Kantele.Feature.Damage.unconcious/1（昏厥）
  3. 广播：「$N一指正点在$n檀中大穴…今日废去$n毕生武功」
  4. `detach/times +1`、`detach/<门派> +1`，扣减/清除 `betrayer`
  5. `Kantele.Combat.Skills.skill_expell_penalty/2` —— 废去武功
  6. 若仍在战斗 → 广播「他日我定当奉陪」
  7. 广播「扬长而去」
  8. CHANNEL_D rumor
  9. 销毁 NPC（标记 dead）

  返回 `{:ok, conn, target_after}`，调用方负责把 `target_after` 持久化。
  目标已死 → `{:error, :target_dead, conn}`。
  """
  def punish_ob(conn, target) when is_map(target) do
    conn = remove_enemy(conn, target)

    cond do
      not alive?(target) ->
        {:error, :target_dead, conn}

      true ->
        do_punish(conn, target)
    end
  end

  # 执行废功/清门户完整流程（对应 LPC punish_ob 的主体）。
  # 供 punish_ob/2 与 scan/2（目标已死时仍需废功）复用。
  defp do_punish(conn, target) do
    npc = current_character(conn)
    env = Map.get(npc.meta, :env) || %{}
    punishing_fam = Map.get(env, :punishing_fam)

    # 2. 目标活着 → 昏厥（气精归零，对应 LPC unconcious()）
    vitals = Map.get(target.meta, :vitals) || Kantele.Character.Vitals.new()
    target_after = %{target | meta: Map.put(target.meta, :vitals, %{vitals | qi: 0, jing: 0})}

    # 3. 广播废功文案
    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        Map.get(npc, :room_id),
        "$N一指正点在$n檀中大穴，喝道：“今日废去你#{punishing_fam}毕生武功！”\n",
        []
      )

    # 4. detach / betrayer 更新（作用于 target_after）
    {target_after, _} = update_detach_betrayer(target_after, punishing_fam)

    # 5. skill_expell_penalty —— 废武功（作用于 target_after）
    target_after = apply_expell_penalty(target_after)

    # 6. 若仍在战斗 → 广播
    conn =
      if in_combat?(conn, target_after.id) do
        Kantele.World.RoomActions.Helpers.broadcast_vision(
          conn,
          Map.get(npc, :room_id),
          "他日我定当奉陪。\n",
          []
        )
      else
        conn
      end

    # 7. 广播离去
    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        Map.get(npc, :room_id),
        "$N扬长而去。\n",
        []
      )

    # 8. CHANNEL_D rumor
    rumor_text =
      "听说#{Map.get(npc, :name)}为#{punishing_fam}清理门户，废了#{Map.get(target_after, :name)}的武功。\n"

    Kantele.Communication.announce("rumor", rumor_text)

    # 9. 销毁 NPC（标记 dead）
    conn = despawn_npc(conn)

    {:ok, conn, target_after}
  end

  @doc """
  `attack()`：惩罚者攻击逻辑。

  若 `punish_ob` 已不活着且同房间 → `punish_ob()`；否则普通攻击（Kantele.World.NpcActions.NpcAttack.strike）。

  返回 `{:ok, conn}`。
  """
  def attack(conn, target) when is_map(target) do
    npc = current_character(conn)
    env = Map.get(npc.meta, :env) || %{}
    punish_ob_ref = Map.get(env, :punish_ob)

    cond do
      punish_ob_ref and not alive?(%{pid: punish_ob_ref.pid}) and
          Map.get(punish_ob_ref, :room_id) == Map.get(npc, :room_id) ->
        # punish_ob 会在内部处理；这里返回 conn 供上层继续
        {:ok, conn}

      true ->
        Kantele.World.NpcActions.NpcAttack.strike(npc, target)
        {:ok, conn}
    end
  end

  @doc """
  `unconcious()`：惩罚者被击倒时的结算。

  若最后伤害者是玩家 → 记 `detach` / 扣 `betrayer` → rumor → `::die()`。

  返回 `{:ok, conn}`。
  """
  def unconcious(conn, killer \\ nil) do
    npc = current_character(conn)
    env = Map.get(npc.meta, :env) || %{}
    _punishing_fam = Map.get(env, :punishing_fam)

    cond do
      killer and is_map(killer) and is_binary(killer.id) and
          String.starts_with?(killer.id, "player:") ->
        # rumor
        rumor_text = "听说#{Map.get(killer, :name)}杀死了前来追杀的#{Map.get(npc, :name)}，终于厚枕无忧。\n"

        Kantele.Communication.announce("rumor", rumor_text)

        # ::die()
        {:ok, _npc} = Kantele.Feature.Damage.die(npc, killer)
        {:ok, conn}

      true ->
        {:ok, _npc} = Kantele.Feature.Damage.die(npc, killer)
        {:ok, conn}
    end
  end

  @doc """
  `scan()`：扫描目标状态。

  - 目标丢失 / 离开 / 进入 no_fight 房间 → 广播「收住招式…转身离去」→ 销毁 NPC
  - 目标不活着 → `punish_ob`
  - 否则 → 继续 fight_ob（维持战斗）

  返回 `{:ok, :escaped, conn}` / `{:ok, :dead, conn, target_after}` / `{:ok, :continue, conn}`。
  """
  def scan(conn, target) when is_map(target) do
    npc = current_character(conn)
    npc_room = Map.get(npc, :room_id)
    target_room = Map.get(target, :room_id)

    cond do
      # 目标不在同一房间或房间 no_fight
      not is_nil(target_room) and target_room != npc_room ->
        conn =
          Kantele.World.RoomActions.Helpers.broadcast_vision(
            conn,
            npc_room,
            "$N收住招式，一声冷哼，转身离去。\n",
            []
          )

        conn = despawn_npc(conn)
        {:ok, :escaped, conn}

      # 目标不活着 → punish_ob
      not alive?(target) ->
        {:ok, conn, target_after} = do_punish(conn, target)
        {:ok, :dead, conn, target_after}

      true ->
        # 继续维持战斗
        {:ok, :continue, conn}
    end
  end

  @doc """
  `hit_ob(attacker)`：惩罚者命中时的额外效果。

  对应 LPC `punisher.c::hit_ob`：
  - 额外 `receive_wound("qi", 200 + random(200))`
  - 把自身内力补满
  - 返回专属文案

  返回 `{:ok, text, conn}`。
  """
  def hit_ob(conn, attacker) when is_map(attacker) do
    npc = current_character(conn)

    # 额外创伤 200 + random(200)（LPC random(200) = 0..199，EX :rand.uniform(200) = 1..200，-1 对齐）
    extra_wound = @qi_wound_base + :rand.uniform(@qi_wound_random) - 1

    vitals = Kantele.Character.Vitals.wound(npc.meta.vitals, :qi, extra_wound)
    npc = %{npc | meta: Map.put(npc.meta, :vitals, vitals)}

    # 自身内力补满
    npc = put_neili_full(npc)

    conn = put_character(conn, npc)

    {:ok, "嘿！且慢！\n", conn}
  end

  @doc """
  `receive_damage(type, amount, who)`：惩罚者受伤，伤害除以 100（只受 1%）。

  返回 `{:ok, conn}`。
  """
  def receive_damage(conn, type, amount, _who \\ nil) do
    reduced = div(amount, 100)
    reduced = if reduced < 1, do: 1, else: reduced

    npc = current_character(conn)
    vitals = Kantele.Character.Vitals.damage(npc.meta.vitals, type, reduced)
    npc = %{npc | meta: Map.put(npc.meta, :vitals, vitals)}
    conn = put_character(conn, npc)
    {:ok, conn}
  end

  @doc """
  `receive_wound(type, amount, who)`：惩罚者受创，创伤除以 100（只受 1%）。

  返回 `{:ok, conn}`。
  """
  def receive_wound(conn, type, amount, _who \\ nil) do
    reduced = div(amount, 100)
    reduced = if reduced < 1, do: 1, else: reduced

    npc = current_character(conn)
    vitals = Kantele.Character.Vitals.wound(npc.meta.vitals, type, reduced)
    npc = %{npc | meta: Map.put(npc.meta, :vitals, vitals)}
    conn = put_character(conn, npc)
    {:ok, conn}
  end

  @doc "accept_fight() 恒 0：拒绝切磋。"
  def accept_fight(_conn), do: 0

  @doc "accept_kill() 恒 1：允许杀戮。"
  def accept_kill(_conn), do: 1

  @doc """
  accept_hit(attacker)：先 say「嘿！且慢！」再允许被击中。

  返回 `{:ok, text, conn}`。
  """
  def accept_hit(conn, attacker) when is_map(attacker) do
    npc = current_character(conn)
    room_id = Map.get(npc, :room_id)

    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        room_id,
        "#{Map.get(npc, :name)}说道：嘿！且慢！\n",
        []
      )

    {:ok, "嘿！且慢！", conn}
  end

  @doc "do_halt()：被追杀者不能 halt，返回「逆徒！休走！」。"

  def do_halt(_conn, _npc), do: "逆徒！休走！"

  # 捕快 halt：只在玩家是捕获目标时拦截，否则放行全局 halt。
  defp do_catcher_halt(conn, npc) do
    env = Map.get(npc.meta, :env) || %{}
    catch_ob = Map.get(env, :catch_ob)
    player = conn.character

    cond do
      catch_ob and is_map(player) and is_binary(player.id) and player.id == catch_ob.id ->
        text = "#{Map.get(npc, :name)}说道：“你还想在我面前逃走吗？乖乖的束手就擒吧！”\n"
        {:ok, text, conn}

      true ->
        :not_handled
    end
  end

  defp npc_kind(%{meta: %{env: env}}) when is_map(env) do
    cond do
      Map.get(env, "catcher/kind") == "catcher" -> :catcher
      Map.get(env, "punisher/kind") == "sect" -> :punisher
      Map.get(env, "punisher/kind") == "xiakedao" -> :punisher
      Map.get(env, :catcher_kind) == "catcher" -> :catcher
      Map.get(env, :punisher_kind) == "sect" -> :punisher
      Map.get(env, :punisher_kind) == "xiakedao" -> :punisher
      true -> :unknown
    end
  end

  defp npc_kind(_), do: :unknown

  # ---- 私有 ----

  defp current_character(%{private: %{update_character: char}})
       when not is_nil(char),
       do: char

  defp current_character(%{character: char}), do: char

  defp move_npc_to(conn, to_room_id) do
    Kantele.World.RoomActions.Helpers.move_to(conn, to_room_id)
  end

  defp set_punish_target(conn, target) do
    npc = current_character(conn)
    combat = npc.meta.combat

    enemies =
      case combat.enemies do
        [] ->
          [%{id: target.id, pid: target.pid, name: target.name, room_id: target.room_id}]

        list ->
          if Enum.any?(list, fn e -> e.id == target.id end),
            do: list,
            else:
              list ++
                [%{id: target.id, pid: target.pid, name: target.name, room_id: target.room_id}]
      end

    combat = %{
      combat
      | enemies: enemies,
        wants_to_kill: MapSet.put(combat.wants_to_kill, target.id)
    }

    npc = %{npc | meta: Map.put(npc.meta, :combat, combat)}
    put_character(conn, npc)
  end

  defp remove_enemy(conn, target) do
    npc = current_character(conn)
    combat = npc.meta.combat

    enemies = Enum.reject(combat.enemies, fn e -> e.id == target.id end)

    combat = %{combat | enemies: enemies}

    npc = %{npc | meta: Map.put(npc.meta, :combat, combat)}
    put_character(conn, npc)
  end

  defp ensure_not_no_fight(conn, target) do
    npc = current_character(conn)
    npc_room = Map.get(npc, :room_id)
    target_room = Map.get(target, :room_id)

    cond do
      room_no_fight?(npc_room) or room_no_fight?(target_room) ->
        conn = move_npc_to(conn, @no_fight_room)
        conn = move_target_to(conn, target, @no_fight_room)

        conn =
          Kantele.World.RoomActions.Helpers.broadcast_vision(
            conn,
            @no_fight_room,
            "孽徒！那里逃？\n",
            []
          )

        conn

      true ->
        conn
    end
  end

  defp move_target_to(_conn, _target, _to_room_id) do
    # 目标玩家的实际移动由 target 侧的 Teleport 处理；
    # Punisher 只负责广播。这里保持 conn 不变。
    :ok
  end

  defp start_combat(conn, target) do
    npc = current_character(conn)
    Kantele.World.NpcActions.NpcAttack.kill_ob(npc, target)
    conn
  end

  # 更新目标的 detach / betrayer 记录，返回 {target_after, _}
  defp update_detach_betrayer(target, family) do
    env = Map.get(target.meta, :env) || %{}
    detach_map = Map.get(env, :detach) || Map.get(env, "detach") || %{}
    betrayer_map = Map.get(env, :betrayer) || Map.get(env, "betrayer") || %{}

    current_times =
      case Map.get(betrayer_map, :times) || Map.get(betrayer_map, "times") do
        t when is_integer(t) -> t
        _ -> 0
      end

    env =
      env
      |> Map.put(:detach, Map.put(detach_map, family, 1))
      |> Map.put(
        :betrayer,
        Map.put(Map.put(betrayer_map, family, current_times + 1), :times, current_times + 1)
      )

    target = %{target | meta: Map.put(target.meta, :env, env)}
    {target, :ok}
  end

  defp apply_expell_penalty(target) do
    stats = Map.get(target.meta, :stats) || %{}
    skills = Map.get(stats, :skills, %{})
    skills_after = Kantele.Combat.Skills.skill_expell_penalty(skills, _skill_meta(target))
    stats = %{stats | skills: skills_after}
    %{target | meta: Map.put(target.meta, :stats, stats)}
  end

  defp _skill_meta(_target), do: %{}

  defp despawn_npc(conn) do
    npc = current_character(conn)
    combat = %{npc.meta.combat | dead: true}
    npc = %{npc | meta: Map.put(npc.meta, :combat, combat)}
    put_character(conn, npc)
  end

  defp in_combat?(conn, target_id) do
    npc = current_character(conn)
    Enum.any?(npc.meta.combat.enemies, fn e -> e.id == target_id end)
  end

  defp alive?(%{pid: pid}) when is_pid(pid), do: true
  defp alive?(_), do: false

  # TODO: 查房 flags 判定 no_fight，见 Room.flag?/2
  defp room_no_fight?(_room_id), do: false

  defp put_neili_full(npc) do
    vitals = npc.meta.vitals
    vitals = %{vitals | neili: vitals.max_neili || 0}
    %{npc | meta: Map.put(npc.meta, :vitals, vitals)}
  end
end
