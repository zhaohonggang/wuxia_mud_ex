defmodule Kantele.Character.CoagentEvent do
  @moduledoc """
  帮手（coagent）事件处理（对应 `feature/coagent.c`）

  `coagent/help`：受保护的 NPC（mate）被攻击时，投递给其登记在案的帮手。
  帮手以自身实时状态跑 `Coagent.start_help/1` 决策：

    - `{:noop}` / `{:already}`：不动
    - `{:fight, id}`：已在目标房间，就地参战
    - `{:move, room, id}`：异地，瞬移至目标房间后参战

  战斗与移动副作用由宿主在事件层执行（复用 `Teleport` 与 `combat/start`）。

  ## 台词（GAP #912）

  ex 的 `coagent/help` 同时承载 LPC 的两条互救路径，故台词按路径分流：

  1. **`feature/coagent.c#start_help`（框架通用，`help_msg` 未配置）** —— 逐字复刻：
     - `command("yun powerup")` → `CombatChat.run(conn, character, "yun powerup")`
     - 同房间且未在杀该目标：
       `message_vision(HIW "$N冷笑不止：“好个<rude>！你也来添乱？”\\n", me)`
     - 异地：`"<me->name()>微微一愣，似乎听到了什么，双足一点，扑了出去。"`
       → `move(env)` → `random(2)` 二选一：
       `"$N高声应道：“$n！不必惊慌，我$N来了！”"` /
       `"$N一声长吟：“且慢，还有我$N呢，接招！”"`
  2. **各 NPC `kill_ob` 覆写（如 `chen.c`/`mei.c`，`help_msg` 已配置）** —— 这是
     `feature/guarder.c` 之外的**独立路径**：被攻击方 `kill_ob` 里 `present(...)` 找
     同房间帮手，`guard && !guard->is_fighting()` 时直接 `guard->kill_ob(ob)`，
     并广播 `HIW "\\n$N大怒道：居然欺负到我们黑风双煞头上来了，死吧！\\n\\n"`，
     `$N` 指向**帮手**。**不进 `start_help`，因此没有 `yun powerup`、没有异地追击**。
     该文案由被攻击方在 UCL 的 `coagents[].help_msg` 声明（`$N` 保留原样），
     由帮手侧广播。

  `coagent/finish`：`finish_help`，逐字复刻两句走动文案。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.CombatChat
  alias Kantele.Character.Teleport
  alias Kantele.Npc.Coagent
  alias Kantele.World.RoomActions.Helpers

  @doc "帮手被召唤（mate 受击）：决策并执行移动/参战"
  def help(conn, %{data: %{attacker: attacker, mate_room: mate_room} = data}) do
    character = conn.character
    combat = character.meta.combat
    help_msg = Map.get(data, :help_msg)
    kill_ob_mode? = is_binary(help_msg) and help_msg != ""

    cond do
      dead?(character) ->
        conn

      # LPC chen.c::kill_ob / mei.c::kill_ob 的 `present("...", environment(me))`：
      # 帮手不在被攻击者房间时 guard 为 nil，整条互救链不会发生。
      kill_ob_mode? and character.room_id != mate_room ->
        conn

      # LPC `guard && ! guard->is_fighting()`：已在战斗中的帮手不会被拉来。
      kill_ob_mode? and Combat.fighting?(combat) ->
        conn

      true ->
        case decision(character, combat, attacker, mate_room) do
          {:noop} ->
            conn

          {:already} ->
            conn

          {:fight, _id} ->
            conn
            |> maybe_powerup(kill_ob_mode?)
            |> same_room_greeting(help_msg, attacker)
            |> engage(attacker)

          # LPC kill_ob 覆写没有跨房间追击；只有 coagent.c#start_help 才 move。
          {:move, _room, _id} when kill_ob_mode? ->
            conn

          {:move, room, _id} ->
            conn
            |> powerup()
            |> dash_out()
            |> engage_after_move(attacker, room)
            |> announce_arrival(data)
        end
    end
  end

  @doc "助战结束（被 `combat/tick` 在无敌人且已在助战时调用）：回 startroom"
  def finish(conn) do
    character = conn.character
    combat = character.meta.combat
    startroom = spawn_room_id(character)

    combat = Combat.set_helping(combat, false)
    character = put_combat(character, combat)
    conn = put_character(conn, character)

    cond do
      startroom == nil or character.room_id == startroom ->
        conn

      true ->
        conn
        # LPC message_vision("$N看了看四周，匆匆地离开了。\n", me)
        |> vision(character.room_id, "$N看了看四周，匆匆地离开了。\n")
        |> Teleport.teleport(startroom)
        # LPC message_vision("$N匆匆地赶了过来，拍了拍尘土，仿佛什么都没有发生似的。\n", me)
        |> vision(startroom, "$N匆匆地赶了过来，拍了拍尘土，仿佛什么都没有发生似的。\n")
    end
  end

  # ---- 决策 ----

  defp decision(character, combat, attacker, mate_room) do
    Coagent.start_help(%{
      in_target_room?: character.room_id == mate_room,
      already_killing?: Combat.enemy?(combat, attacker.id),
      helping?: Combat.helping?(combat),
      fighting?: Combat.fighting?(combat),
      target_room: mate_room,
      target_id: attacker.id,
      living?: alive?(character)
    })
  end

  # ---- 台词 ----

  # LPC `command("yun powerup")` 只出现在 `coagent.c#start_help`；
  # chen/mei 的 kill_ob 覆写直接 `guard->kill_ob(ob)`，不经过它。
  defp maybe_powerup(conn, true), do: conn

  defp maybe_powerup(conn, false) do
    CombatChat.run(conn, latest(conn), "yun powerup")
  end

  defp powerup(conn), do: CombatChat.run(conn, latest(conn), "yun powerup")

  # 同房间：`help_msg`（NPC kill_ob 覆写）优先，否则 coagent.c 的「冷笑不止」。
  defp same_room_greeting(conn, help_msg, attacker) do
    character = latest(conn)

    cond do
      is_binary(help_msg) and help_msg != "" ->
        vision(conn, character.room_id, help_msg)

      true ->
        rude = Map.get(attacker, :rude) || "家伙"
        vision(conn, character.room_id, "$N冷笑不止：“好个#{rude}！你也来添乱？”\n")
    end
  end

  # 异地：先在原房间喊一句，再走（LPC 用 `me->name()` 直呼其名，非 $N）。
  defp dash_out(conn) do
    character = latest(conn)
    vision(conn, character.room_id, "#{character.name}微微一愣，似乎听到了什么，双足一点，扑了出去。\n")
  end

  # 落地后的应声（LPC `random(2)` 二选一，`$n` = 被救的同伴）。
  defp announce_arrival(conn, %{mate_name: mate_name}) do
    character = latest(conn)

    template =
      if :rand.uniform(2) == 1 do
        "$N高声应道：“#{mate_name}！不必惊慌，我$N来了！”\n"
      else
        "$N一声长吟：“且慢，还有我$N呢，接招！”\n"
      end

    vision(conn, character.room_id, template)
  end

  defp announce_arrival(conn, _data), do: conn

  # `message_vision/2` 桥接：`$N` 归一为 `{npc}` 交给 VisionView 渲染
  # （帮手自己看到「你」，旁观者看到名字）。
  defp vision(conn, room_id, template) when is_binary(room_id) and is_binary(template) do
    Helpers.broadcast_vision(conn, room_id, template)
  end

  defp vision(conn, _room_id, _template), do: conn

  # ---- 参战 ----

  defp engage(conn, attacker) do
    conn
    |> mark_helping()
    |> start_fight(attacker)
    |> send_enemy_start(attacker)
  end

  defp engage_after_move(conn, attacker, room) do
    conn
    |> mark_helping()
    |> Teleport.teleport(room)
    |> start_fight(attacker)
    |> send_enemy_start(attacker)
  end

  defp mark_helping(conn) do
    character = latest(conn)
    combat = character.meta.combat |> Combat.set_helping(true)
    conn |> put_character(put_combat(character, combat))
  end

  # 自己把攻击方加入敌人列表并启动心跳。
  # 注意 combat/start 由角色自身控制器处理（非房间），必须直接投递 self()，
  # 不能走 conn |> event（那会路由到房间路由器）。
  defp start_fight(conn, attacker) do
    character = latest(conn)

    send(self(), %Event{
      from_pid: self(),
      topic: "combat/start",
      data: %{enemy: ref(attacker), initiator_id: character.id}
    })

    conn
  end

  # 让攻击方把我加入敌人列表（直接投递对方）
  defp send_enemy_start(conn, attacker) do
    character = latest(conn)

    if Process.alive?(attacker.pid) do
      send(attacker.pid, %Event{
        from_pid: self(),
        topic: "combat/start",
        data: %{enemy: ref(character), initiator_id: character.id}
      })
    end

    conn
  end

  # ---- 工具 ----

  defp latest(conn), do: conn.private.update_character || conn.character

  defp spawn_room_id(%{meta: %{combat_config: %{spawn_room_id: id}}}), do: id
  defp spawn_room_id(_), do: nil

  defp alive?(%{meta: %{combat: %Combat{dead: dead}}}), do: not dead
  defp alive?(_), do: true

  defp dead?(%{meta: %{combat: %Combat{dead: true}}}), do: true
  defp dead?(_), do: false

  defp ref(character),
    do: %{
      id: character.id,
      pid: character.pid,
      name: character.name,
      room_id: character.room_id
    }

  defp put_combat(character, combat),
    do: %{character | meta: Map.put(character.meta, :combat, combat)}
end
