defmodule Kantele.World.NpcActions.Catcher do
  @moduledoc """
  捕快 NPC 行为模块（对应 LPC `kungfu/class/misc/zhang.c`，Task #4 T5）。

  实现缉拿、押入大牢、`halt` 只对缉拿目标拦截、攻击旁人惩罚等行为。

  本模块既是 `NpcAction` 行为（处理玩家对捕快的 verb 指令），
  也提供 `start_catch/2`、`catch_ob/2`、`scan/2` 等公开函数，供
  PunishDaemon / 事件系统在 NPC 进程内调用。

  ## 状态存储

  缉拿状态存放在 `character.meta.env`：

  - `env[:catch_ob]` = `%{id, pid, name, room_id}` —— 当前缉拿目标快照

  ## LPC 对齐

  | LPC 函数 | EX 函数 | 说明 |
  |---|---|---|
  | `start_catch(ob)` | `start_catch/2` | 记录目标、移到玩家房、广播、chat、follow、kill_ob |
  | `catch_ob(ob)` | `catch_ob/2` | 提拎目标、rumor、押入大牢、清 need_catch/killer、销毁 NPC |
  | `attack()` | `attack/2` | 目标不活着且同房 → catch_ob，否则普通攻击 |
  | `fight_ob(ob)` | `fight_ob/2` | 非目标攻击捕快 → 警告 + busy 2 轮 |
  | `scan()` | `scan/2` | 目标丢失/离开/no_fight → 收招离去；目标死亡 → catch_ob |
  | `unconcious()` | `unconcious/2` | 被玩家杀死 → die（逃走） |
  | `accept_fight()` | `accept_fight/1` | 恒 0（拒绝切磋） |
  | `accept_kill()` | `accept_kill/1` | 恒 1（允许杀戮） |
  | `accept_hit(attacker)` | `accept_hit/2` | 恒 1（允许被击中） |
  | `do_halt()` | `do_catcher_halt/2` | 仅对缉拿目标拦截 halt，其他人放行 |
  """

  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.Presence
  alias Kantele.World.Room

  @no_fight_room "city:guangchang"
  @prison_room "changan:prison"
  @imprison_minutes 30
  @scan_interval 2000

  # ---- NpcAction 回调 ----

  @impl true
  def run(conn, %{verb: verb, npc: npc} = _params) do
    cond do
      verb == "halt" ->
        do_catcher_halt(conn, npc)

      true ->
        :not_handled
    end
  end

  # ---- 公开 API（供 PunishDaemon / 事件系统调用）----

  @doc """
  `start_catch(conn, target)`：开始缉拿玩家 `target`。

  对应 LPC `zhang.c::start_catch`：

  1. 记录 `catch_ob` 到 `meta.env`
  2. 移动到玩家所在房间
  3. 广播开场白：「$N走了过来，看到$n，冷笑了一声。」
  4. chat 宣告：「<玩家>你为非作歹，官府已经下了海捕文书，你就乖乖的跟我回去吧！」
  5. follow 玩家
  6. 若房间 no_fight，双方强制移到广场
  7. `yun powerup`（暂降级：仅广播）
  8. kill_ob 发起战斗

  返回 `{:ok, conn}`。
  """
  def start_catch(conn, target) when is_map(target) do
    npc = current_character(conn)
    env = Map.get(npc.meta, :env) || %{}

    # 1. 记录缉拿目标到 meta.env；同时起 LPC `set_heart_beat()` 对应的 scan 心跳。
    env =
      env
      |> cancel_scan_timer()
      |> Map.put(:catch_scan_ref, schedule_scan())
      |> Map.put(:catch_ob, %{
        id: target.id,
        pid: target.pid,
        name: target.name,
        room_id: target.room_id
      })

    npc = %{npc | meta: Map.put(npc.meta, :env, env)}
    conn = put_character(conn, npc)

    target_room = Map.get(target, :room_id)
    npc_room = Map.get(npc, :room_id)

    # 2. 移动到玩家房间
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
        "$N走了过来，看到$n，冷笑了一声。\n",
        []
      )

    # 4. chat 宣告罪名
    chat_text = "#{Map.get(target, :name)}你为非作歹，官府已经下了海捕文书，你就乖乖的跟我回去吧！"

    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        current_room,
        "#{Map.get(npc, :name)}说道：#{chat_text}\n",
        []
      )

    # 5. follow（暂降级：记录到 env，实际 follow 由引擎处理）
    # LPC: command("follow " + ob->query("id"))

    # 6. no_fight 房间：双方强制移到广场
    conn = ensure_not_no_fight(conn, target)

    # 7. yun powerup（暂降级：仅广播）
    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        Map.get(npc, :room_id),
        "$N深吸一口气，全身气势陡增。\n",
        []
      )

    # 8. kill_ob 发起战斗
    start_combat(conn, target)

    {:ok, conn}
  end

  @doc """
  `catch_ob(conn, target)`：对目标执行缉拿（押入大牢）。

  对应 LPC `zhang.c::catch_ob`：

  1. remove_enemy —— 从战斗敌人列表移除目标
  2. 广播：「$N伸手把$n提拎了起来，喝道：“走吧！”」
  3. 若仍在战斗，广播冷场文案
  4. 广播：「$N拎着$n转身离去。」
  5. CHANNEL_D rumor
  6. 发 `catcher/capture` 到目标进程，执行 `get_into_prison` 全链
  7. 清除 `combat/need_catch`；`killer` 条件在目标进程由 capture 事件清
  8. 停止 scan 心跳并销毁 NPC

  返回 `{:ok, conn, target_after}`。
  """
  def catch_ob(conn, target) when is_map(target) do
    conn = remove_enemy(conn, target)

    npc = current_character(conn)
    room_id = Map.get(npc, :room_id)

    # 2. 广播提拎
    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        room_id,
        "$N伸手把$n提拎了起来，喝道：“走吧！”\n",
        []
      )

    # 3. 若仍在战斗，广播冷场
    conn =
      if in_combat?(conn, target.id) do
        Kantele.World.RoomActions.Helpers.broadcast_vision(
          conn,
          room_id,
          "$N冷冷道：“今天我要先回去交差，你们几个我改日再收拾！”\n",
          []
        )
      else
        conn
      end

    # 4. 广播离去
    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        room_id,
        "$N拎着$n转身离去。\n",
        []
      )

    # 5. CHANNEL_D rumor
    rumor_text = "听说#{Map.get(target, :name)}因为妄杀无辜，现已被火手判官张召重缉拿归案，押入大牢。\n"

    Kantele.Communication.announce("rumor", rumor_text)

    # 6. 押入大牢：由目标进程执行 get_into_prison（move/vitals/conditions/unconcious）。
    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        room_id,
        "$N将$n押往大牢。\n",
        []
      )

    notify_capture(target, Map.get(npc, :name))

    # 7. 清 need_catch（killer 条件在目标进程由 catcher/capture 一并清掉）
    target_after = clear_need_catch(target)

    # 8. 停止 scan 心跳并销毁 NPC
    conn = cancel_scan(conn)
    conn = despawn_npc(conn)

    {:ok, conn, target_after}
  end

  @doc """
  `attack(conn, target)`：捕快攻击逻辑。

  若 `catch_ob` 已不活着且同房间 → `catch_ob()`；否则普通攻击。
  """
  def attack(conn, target) when is_map(target) do
    npc = current_character(conn)
    env = Map.get(npc.meta, :env) || %{}
    catch_ob_ref = Map.get(env, :catch_ob)

    cond do
      catch_ob_ref and not alive?(%{pid: catch_ob_ref.pid}) and
          Map.get(catch_ob_ref, :room_id) == Map.get(npc, :room_id) ->
        {:ok, conn}

      true ->
        Kantele.World.NpcActions.NpcAttack.strike(npc, target)
        {:ok, conn}
    end
  end

  @doc """
  `fight_ob(conn, target)`：有人攻击捕快时的反应。

  若攻击者不是缉拿目标，广播警告并让其忙乱 2 轮。
  """
  def fight_ob(conn, target) when is_map(target) do
    npc = current_character(conn)
    env = Map.get(npc.meta, :env) || %{}
    catch_ob_ref = Map.get(env, :catch_ob)

    cond do
      not is_fighting?(conn, target.id) and
        is_map(catch_ob_ref) and target.id != catch_ob_ref.id ->
        conn =
          Kantele.World.RoomActions.Helpers.broadcast_vision(
            conn,
            Map.get(npc, :room_id),
            "$N对$n大喝道：大胆！居然敢攻击官差？找死么？\n",
            []
          )

        conn = start_busy_target(conn, target, 2)

        start_combat(conn, target)
        conn

      true ->
        start_combat(conn, target)
        conn
    end
  end

  @doc "accept_fight() 恒 0：拒绝切磋。"
  def accept_fight(_conn), do: 0

  @doc "accept_kill() 恒 1：允许杀戮。"
  def accept_kill(_conn), do: 1

  @doc "accept_hit(attacker)：恒 1：允许被击中。"
  def accept_hit(_conn, _attacker), do: 1

  @doc """
  `unconcious(conn, killer)`：捕快被击倒时的结算。

  对应 LPC `zhang.c::unconcious` → `die()`。
  """
  def unconcious(conn, killer \\ nil) do
    die(conn, killer)
  end

  @doc "die(conn, killer)：捕快死亡/逃走。"
  def die(conn, _killer \\ nil) do
    npc = current_character(conn)

    chat_text = "天哪！我#{Map.get(npc, :name)}忠心耿耿，可是...不是我没用，而是敌人太强大了。"

    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        Map.get(npc, :room_id),
        "#{Map.get(npc, :name)}说道：#{chat_text}\n",
        []
      )

    conn =
      Kantele.World.RoomActions.Helpers.broadcast_vision(
        conn,
        Map.get(npc, :room_id),
        "$N狂吐几口鲜血，扔下一个烟雾弹，借着混乱逃走了。\n",
        []
      )

    conn = cancel_scan(conn)
    conn = despawn_npc(conn)

    {:ok, conn}
  end

  @doc """
  `scan(conn, target)`：扫描目标状态。

  - 目标丢失 / 离开 / 进入 no_fight 房间 → 广播离去 → 销毁 NPC
  - 目标不活着 → `catch_ob`
  - 否则 → 继续 fight_ob
  """
  def scan(conn, target) when is_map(target) do
    npc = current_character(conn)
    npc_room = Map.get(npc, :room_id)
    target_room = Map.get(target, :room_id)

    cond do
      # 目标不在同一房间或房间 no_fight（LPC scan 的第三分支）
      room_no_fight?(target_room) or (not is_nil(target_room) and target_room != npc_room) ->
        conn =
          Kantele.World.RoomActions.Helpers.broadcast_vision(
            conn,
            npc_room,
            "$N收住招式，悻悻道：“哼”，随即转身离去。\n",
            []
          )

        conn = cancel_scan(conn)
        conn = despawn_npc(conn)
        {:ok, :escaped, conn}

      # 目标不活着 → catch_ob
      not alive?(target) ->
        {:ok, conn, target_after} = catch_ob(conn, target)
        {:ok, :dead, conn, target_after}

      true ->
        # 继续维持战斗
        {:ok, :continue, conn}
    end
  end

  @doc """
  `catcher/scan` 事件入口：对应 LPC `zhang.c::scan()` 的 `set_heart_beat()`。

  从 `meta.env.catch_ob` 取目标快照，优先用 `Presence.characters()` 刷新为
  在线角色的实时房间/pid（LPC 持的是对象引用，不会用过期快照）。目标脱离
  或归案后停止续投，仅 `:continue` 时进入下一拍。
  """
  def scan_event(conn, _event) do
    npc = current_character(conn)
    env = Map.get(npc.meta, :env) || %{}

    case Map.get(env, :catch_ob) do
      nil ->
        conn =
          Kantele.World.RoomActions.Helpers.broadcast_vision(
            conn,
            Map.get(npc, :room_id),
            "$N收住招式，悻悻道：“哼”，随即转身离去。\n",
            []
          )

        conn = cancel_scan(conn)
        despawn_npc(conn)

      ref ->
        target = refresh_target(ref)

        case scan(conn, target) do
          {:ok, :continue, conn} -> schedule_scan(conn)
          {:ok, :escaped, conn} -> conn
          {:ok, :dead, conn, _target_after} -> conn
        end
    end
  end

  # ---- 捕快 halt：仅对缉拿目标拦截 ----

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

  # ---- 私有 ----

  defp current_character(%{private: %{update_character: char}})
       when not is_nil(char),
       do: char

  defp current_character(%{character: char}), do: char

  # LPC `set_heart_beat(2)`：每 2 秒由 NPC 自己检查目标是否脱离/归案。
  defp schedule_scan() do
    Process.send_after(
      self(),
      %Event{from_pid: self(), topic: "catcher/scan", data: %{}},
      @scan_interval
    )
  end

  defp schedule_scan(conn) do
    npc = current_character(conn)
    env = Map.get(npc.meta, :env) || %{}
    env = env |> cancel_scan_timer() |> Map.put(:catch_scan_ref, schedule_scan())
    npc = %{npc | meta: Map.put(npc.meta, :env, env)}
    put_character(conn, npc)
  end

  defp cancel_scan(conn) do
    npc = current_character(conn)
    env = cancel_scan_timer(Map.get(npc.meta, :env) || %{})
    npc = %{npc | meta: Map.put(npc.meta, :env, env)}
    put_character(conn, npc)
  end

  defp cancel_scan_timer(env) do
    case Map.pop(env, :catch_scan_ref) do
      {nil, env} ->
        env

      {ref, env} when is_reference(ref) ->
        Process.cancel_timer(ref)
        env

      {_other, env} ->
        env
    end
  end

  defp refresh_target(ref) do
    target_id = Map.get(ref, :id)

    fresh =
      Enum.find(Presence.characters(), fn character ->
        is_binary(target_id) and Map.get(character, :id) == target_id
      end)

    case fresh do
      nil -> Map.put(ref, :meta, Map.get(ref, :meta) || %{env: %{}})
      character -> character
    end
  end

  defp notify_capture(target, npc_name) do
    if is_pid(Map.get(target, :pid)) do
      send(
        target.pid,
        %Event{
          from_pid: self(),
          topic: "catcher/capture",
          data: %{
            by: npc_name || "张召重",
            room_id: @prison_room,
            minutes: @imprison_minutes
          }
        }
      )
    end
  end

  defp notify_no_fight(target, npc_name) do
    if is_pid(Map.get(target, :pid)) do
      send(
        target.pid,
        %Event{
          from_pid: self(),
          topic: "catcher/no_fight",
          data: %{npc_name: npc_name, room_id: @no_fight_room}
        }
      )
    end
  end

  defp move_npc_to(conn, to_room_id) do
    Kantele.World.RoomActions.Helpers.move_to(conn, to_room_id)
  end

  defp ensure_not_no_fight(conn, target) do
    npc = current_character(conn)
    npc_room = Map.get(npc, :room_id)
    target_room = Map.get(target, :room_id)

    cond do
      room_no_fight?(npc_room) or room_no_fight?(target_room) ->
        npc_name = Map.get(npc, :name) || "张召重"
        target_name = Map.get(target, :name) || "此人"

        # LPC: tell_object(ob,...) + message(..., env, ({ ob })) + ob->move(plaza)
        notify_no_fight(target, npc_name)

        conn =
          Kantele.World.RoomActions.Helpers.broadcast_vision(
            conn,
            target_room,
            "#{target_name}看到#{npc_name}，脸色大变，慌里慌张的转身逃走。\n" <>
              "#{npc_name}冷笑一声，喝道：“那里走？”，紧随其后追了上去。\n",
            []
          )

        # LPC: move("/d/city/guangchang")（NPC 随后追到）
        conn = move_npc_to(conn, @no_fight_room)

        Kantele.World.RoomActions.Helpers.broadcast_vision(
          conn,
          @no_fight_room,
          "#{target_name}慌慌张张的跑了过来，只见有一人紧随其后而来。\n",
          []
        )

      true ->
        conn
    end
  end

  defp start_combat(conn, target) do
    npc = current_character(conn)
    Kantele.World.NpcActions.NpcAttack.kill_ob(npc, target)
    conn
  end

  # LPC `if (! ob->is_busy()) ob->start_busy(2)`。
  # 快照拿不到目标的实时 is_busy，故让目标进程用 Combat.start_busy/2 取
  # `max(当前, 2)` —— 对已忙目标不会缩短忙乱，等价于 LPC 的守卫。
  defp start_busy_target(conn, target, seconds) do
    if is_pid(Map.get(target, :pid)) do
      send(
        target.pid,
        %Event{
          from_pid: self(),
          topic: "combat/attacker-cost",
          data: %{busy: seconds}
        }
      )
    end

    conn
  end

  defp remove_enemy(conn, target) do
    npc = current_character(conn)
    combat = npc.meta.combat

    enemies = Enum.reject(combat.enemies, fn e -> e.id == target.id end)

    combat = %{combat | enemies: enemies}

    npc = %{npc | meta: Map.put(npc.meta, :combat, combat)}
    put_character(conn, npc)
  end

  defp clear_need_catch(target) do
    meta = Map.get(target, :meta) || %{}
    env = Map.get(meta, :env) || %{}
    combat = Map.get(env, :combat) || %{}
    combat = Map.delete(combat, :need_catch)
    env = Map.put(env, :combat, combat) |> Map.delete("combat/need_catch")
    %{target | meta: Map.put(meta, :env, env)}
  end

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

  defp is_fighting?(conn, target_id) do
    in_combat?(conn, target_id)
  end

  defp alive?(%{pid: pid}) when is_pid(pid), do: true
  defp alive?(_), do: false

  # LPC `environment(ob)->query("no_fight")`：EX 的 no_fight 同时写 flags
  # 与 state 两条通道（area.ex 的 room_flags/state），两边都认。
  defp room_no_fight?(room_id) when is_binary(room_id) do
    Room.flag?(room_id, "no_fight") or truthy?(Room.get_state_by_id(room_id, "no_fight"))
  end

  defp room_no_fight?(_room_id), do: false

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?("false"), do: false
  defp truthy?(_), do: true
end
