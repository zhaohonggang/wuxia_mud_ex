defmodule Kantele.Character.MoveEvent do
  use Kalevala.Character.Event

  require Logger

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.MoveView
  alias Kantele.Character.Presence
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Team
  alias Kantele.World.Area
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.Room
  alias Kantele.World.RoomLeaveHandlers
  alias Kantele.World.SnowRegion

  # 按房间 id + 方向广播离开消息（对应 LPC valid_leave 中 return 1 后的
  # message_vision）。ex 的 exit_vetoes 只负责「阻断」语义，本机制负责
  # 「允许离开 + 广播」的副作用，不影响阻断逻辑。
  @room_leave_messages %{
    "pk:ready" => %{
      "south" => "$N四处张望了一下，溜出了休息室。\n"
    }
  }

  def commit(conn, %{data: event}) do
    character = conn.character
    old_room = character.room_id
    pending = Map.get(character.meta.temp || %{}, "drive/pending")

    conn = notify_enemies_left(conn, character)
    notify_followers(character, event.exit_name)
    notify_team(character, event.exit_name)

    # 先更新自身 room_id 再排队移动事件：
    # 移动事件携带的角色快照（Private.character）必须带新房间号，
    # 否则目标房间存档的玩家 room_id 是旧值，战斗同房校验会误判
    # A2：进/出/换格时同步 LPC `area_info` 四字段。坐标写在 meta.env，
    # 随既有 character_metadata.env 列落盘；普通房间之间移动则保持不变。
    character =
      character
      |> Map.put(:room_id, event.to)
      |> Area.sync_area_info(old_room, event.to)

    # 格 Room 由 movement_request 保证已启动；这里再兜底一次（跨节点/重启竞态）。
    Area.ensure_room_started(event.to)

    conn =
      conn
      |> put_character(character)
      |> move(:from, old_room, MoveView, "leave", %{})
      |> broadcast_room_leave_message(old_room, event.exit_name)
      |> then(&RoomLeaveHandlers.run(&1, old_room, event.exit_name))
      |> move(:to, event.to, MoveView, "enter", %{})
      |> unsubscribe("rooms:#{old_room}", [], &unsubscribe_error/2)
      |> subscribe("rooms:#{event.to}", [], &subscribe_error/2)
      |> event("room/look")

    # `drive` 成功后的车辆跟随、驾车专属文案与技能提升。LPC drive.c 在
    # GO_CMD->main 成功之后才做这些，故必须挂在移动成功事件上。
    conn = finish_drive(conn, old_room, event.to, pending)

    # 出关寒冷（LPC gwxuedi.h valid_leave）：冬月离开关外房间以 3 倍系数结算寒冷伤害。
    # 经 snow/cold 事件落到玩家自身进程，由 SnowRegionEvent.cold 统一处理扣气/文案/冻伤。
    conn =
      case SnowRegion.cold_event_for(conn.character, old_room, 3) do
        %Kalevala.Event{} = cold_event -> send(self(), cold_event)
        _ -> conn
      end

    conn
  end

  # 按 {old_room, exit_name} 查表广播离开消息；命中则向旧房间广播（排除
  # 离开者本人），未命中则原样放行。不修改任何阻断逻辑。
  defp broadcast_room_leave_message(conn, old_room, exit_name)
       when is_binary(old_room) and is_binary(exit_name) do
    case Map.get(@room_leave_messages, old_room) do
      nil ->
        conn

      dir_msgs ->
        case Map.get(dir_msgs, exit_name) do
          nil ->
            conn

          msg ->
            msg = String.replace(msg, "$N", conn.character.name)
            Room.tell_room(%{id: old_room}, msg, [conn.character.pid])
            conn
        end
    end
  end

  defp broadcast_room_leave_message(conn, _old_room, _exit_name), do: conn

  # 触发跟随者沿同一出口移动（Batch 5 follow）：只通知存活进程
  defp notify_followers(character, exit_name) when is_binary(exit_name) and exit_name != "" do
    followers = Map.get(character.meta, :followers, [])

    Enum.each(followers, fn follower ->
      if is_map(follower) && Process.alive?(follower.pid) do
        send(follower.pid, %Kalevala.Event{
          from_pid: self(),
          topic: "follow/move",
          data: %{exit_name: exit_name}
        })
      end
    end)
  end

  defp notify_followers(_character, _exit_name), do: :ok

  # 触发队伍成员沿同一出口移动（Batch 6 team）：队长移动时带队员
  # 对每个在线成员调用 Team.follow?/3，按 dex 判定是否跟随；
  # 返回 {:follow, _} 时发 follow/move 事件，返回 :no_follow 时提示“跟不上了”。
  defp notify_team(character, exit_name) when is_binary(exit_name) and exit_name != "" do
    case Map.get(character.meta, :team) do
      team = %{members: members} ->
        leader_dex = character.meta.stats.dex || 0
        leader_pid = character.pid
        online = Map.new(Presence.characters(), fn c -> {c.pid, c} end)

        Enum.each(
          members,
          &notify_team_member(&1, team, leader_pid, leader_dex, online, exit_name)
        )

      _ ->
        :ok
    end
  end

  defp notify_team(_character, _exit_name), do: :ok

  defp notify_team_member(member, _team, _leader_pid, _leader_dex, _online, _exit_name)
       when not is_map(member),
       do: :ok

  defp notify_team_member(member, _team, leader_pid, _leader_dex, _online, _exit_name)
       when member.pid == leader_pid,
       do: :ok

  defp notify_team_member(member, team, leader_pid, leader_dex, online, exit_name) do
    if Process.alive?(member.pid) do
      follower = online[member.pid]
      follower_dex = if follower, do: follower.meta.stats.dex || 0, else: 0

      case Team.follow?(team, member.id, %{
             dex: follower_dex,
             leader_dex: leader_dex,
             no_follow: false
           }) do
        {:follow, _role} ->
          send(member.pid, %Kalevala.Event{
            from_pid: self(),
            topic: "follow/move",
            data: %{exit_name: exit_name}
          })

        :no_follow ->
          send(member.pid, %Kalevala.Event{
            from_pid: self(),
            topic: "follow/no_follow",
            data: %{text: "跟不上了，你被甩在后面。\n"}
          })
      end
    else
      :ok
    end
  end

  # 离开房间时通知自己的敌人移除自己（对应 LPC clean_up_enemy 的环境校验）
  defp notify_enemies_left(conn, character) do
    combat = character.meta.combat

    case combat do
      %Kantele.Character.Combat{} ->
        Enum.each(combat.enemies, fn enemy ->
          if Process.alive?(enemy.pid) do
            send(enemy.pid, %Kalevala.Event{
              from_pid: self(),
              topic: "combat/enemy-left",
              data: %{id: character.id}
            })
          end
        end)

      _ ->
        :ok
    end

    conn
  end

  # #61 明教迷宫 `valid_leave` 里 `me->move(...); return -1`：先按 LPC 文案提示，
  # 再经 trap/effect 的 force_move 落到目标房间（不按原出口走）。
  def abort(conn, %{data: %{reason: {:veto_redirect, _msg, target, effects}} = data} = event) do
    conn = abort(conn, %{event | data: %{data | reason: :exit_vetoed}})

    send(self(), %Kalevala.Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: effects ++ [{:force_move, target}]}
    })

    conn
  end

  # #62 侠客岛茶室 valid_leave：拦下并下发副作用（如 message_vision），但不做位移。
  def abort(conn, %{data: %{reason: {:veto_text, msg, effects}} = data} = event) do
    conn = abort(conn, %{event | data: %{data | reason: {:veto_text_only, msg}}})

    if effects != [] do
      send(self(), %Kalevala.Event{
        from_pid: self(),
        topic: "trap/effect",
        data: %{effects: effects}
      })
    end

    conn
  end

  def abort(conn, %{data: event}) do
    pending = Map.get(conn.character.meta.temp || %{}, "drive/pending")

    conn =
      conn
      |> render(MoveView, "fail", event)
      |> abort_drive(pending)

    conn =
      if is_map(pending) do
        clear_drive_pending(conn, pending, save: true)
      else
        conn
      end

    prompt(conn, CommandView, "prompt")
  end

  # GO_CMD->main 失败时 drive.c 的原文：query_fail_msg() +
  # "你现在没法赶着<车辆>前进。\n"。移动失败的大车留在原房间，
  # pending 必须清掉，否则下一次普通移动会误触发车辆跟随。
  defp abort_drive(conn, %{"vehicle" => vehicle}) when is_binary(vehicle) do
    render(conn, CommandView, "text", %{text: "你现在没法赶着#{vehicle}前进。\n"})
  end

  defp abort_drive(conn, _pending), do: conn

  defp finish_drive(conn, _old_room, _to_room, nil), do: conn

  defp finish_drive(conn, old_room, to_room, pending) when is_map(pending) do
    character = conn.private.update_character || conn.character
    instance_id = Map.get(pending, "instance_id")
    vehicle = Map.get(pending, "vehicle") || "大车"
    direction = Map.get(pending, "direction") || "north"

    move_vehicle(old_room, to_room, instance_id, character.id)

    {leave_msg, arrival_msg} = drive_messages(character, vehicle, direction)
    Room.tell_room(%{id: old_room}, leave_msg, [character.pid])
    Room.tell_room(%{id: to_room}, arrival_msg, [character.pid])

    target_room = Room.snapshot(to_room)
    short = Map.get(target_room.attrs || %{}, "short") || to_room

    conn =
      render(conn, CommandView, "text", %{
        text: "你赶着#{vehicle}到了#{short}。\n"
      })

    {stats, _} = LearnGate.improve_skill(character.meta.stats || %Stats{}, "driving")

    combat = character.meta.combat || %Combat{}

    combat =
      if Map.get(pending, "busy_on_success"), do: Combat.start_busy(combat, 1), else: combat

    character = %{
      character
      | meta: %{character.meta | stats: stats, combat: combat}
    }

    conn = put_character(conn, character)
    conn = clear_drive_pending(conn, pending, save: false)
    Records.save(conn.private.update_character || conn.character)
    conn
  end

  defp move_vehicle(old_room, to_room, instance_id, owner_id)
       when is_binary(instance_id) and is_binary(to_room) do
    case Room.get_item(old_room, instance_id) do
      {:ok, instance} ->
        :ok = Room.remove_item(old_room, instance_id)

        :ok =
          Room.add_item(to_room, %{
            instance
            | meta: Map.put(instance.meta, "owner_id", owner_id)
          })

      _ ->
        :ok
    end
  end

  defp move_vehicle(_old_room, _to_room, _instance_id, _owner_id), do: :ok

  defp clear_drive_pending(conn, _pending, opts) do
    character = conn.private.update_character || conn.character
    meta = character.meta || %{}
    temp = Map.delete(meta.temp || %{}, "drive/pending")
    character = %{character | meta: %{meta | temp: temp}}
    conn = put_character(conn, character)

    if Keyword.get(opts, :save, false) do
      Records.save(character)
      conn
    else
      conn
    end
  end

  @drive_dirs %{
    "north" => "北",
    "south" => "南",
    "east" => "东",
    "west" => "西",
    "northup" => "北边",
    "southup" => "南边",
    "eastup" => "东边",
    "westup" => "西边",
    "northdown" => "北边",
    "southdown" => "南边",
    "eastdown" => "东边",
    "westdown" => "东边",
    "northeast" => "东北",
    "northwest" => "西北",
    "southeast" => "东南",
    "southwest" => "西南"
  }

  @reverse_dirs %{
    "north" => "south",
    "south" => "north",
    "east" => "west",
    "west" => "east",
    "northup" => "southdown",
    "southup" => "northdown",
    "eastup" => "westdown",
    "westup" => "eastdown",
    "northdown" => "southup",
    "southdown" => "northup",
    "eastdown" => "westup",
    "westdown" => "eastup",
    "northeast" => "southwest",
    "northwest" => "southeast",
    "southeast" => "northwest",
    "southwest" => "northeast"
  }

  defp drive_messages(character, vehicle, direction) do
    cdir = Map.get(@drive_dirs, direction) || direction
    reverse_dir = Map.get(@reverse_dirs, direction) || direction
    rdir = Map.get(@drive_dirs, reverse_dir) || reverse_dir

    messages = [
      {"#{character.name}一声吆喝，赶着#{vehicle}向#{cdir}驶去。\n",
       "只听一声吆喝，#{character.name}赶着#{vehicle}从#{rdir}驶来。\n"},
      {"#{character.name}一言不发，只是赶着#{vehicle}向#{cdir}驶去。\n",
       "只见#{character.name}闷头闷脑的赶着#{vehicle}从#{rdir}驶了过来。\n"},
      {"#{character.name}喝道：“让开了！让开了”，只见人和#{vehicle}已经滚滚朝着#{rdir}去了。\n",
       "远远的只听一阵喝声，紧接着就见#{character.name}赶着#{vehicle}滚滚的从#{rdir}驶了过来。\n"},
      {"#{character.name}抹了抹汗，继续赶着#{vehicle}往#{rdir}去了。\n",
       "只见#{character.name}一边抹汗，一边赶着#{vehicle}从#{rdir}驶了过来。\n"},
      {"只听隆隆声响，就见#{character.name}急冲冲的赶着#{vehicle}奔#{cdir}去了。\n",
       "只听隆隆声响，就见#{character.name}急冲冲的赶着#{vehicle}从#{rdir}驶来。\n"}
    ]

    Enum.random(messages)
  end

  def notice(conn, %{data: event}) do
    conn = room_item_init(conn, event)
    conn = npc_init(conn, event)
    greet(conn, event)

    conn
    |> assign(:character, event.character)
    |> assign(:direction, event.direction)
    |> assign(:reason, event.reason)
    |> render(MoveView, "notice")
    |> prompt(CommandView, "prompt")
  end

  # 房间内**物品**的 `init()`（LPC 玩家进屋时房间里每个对象收到 init）。
  # 只对「自己」那条 notice 生效：`conn.character` 是 `player:*` 即为进入者。
  defp room_item_init(conn, %{direction: :to}) do
    case conn.character do
      %{id: "player:" <> _, room_id: room_id} ->
        Kantele.World.RoomItemInit.on_enter(conn, room_id)

      _ ->
        conn
    end
  end

  defp room_item_init(conn, _event), do: conn

  # NPC 的 LPC init()（如大宗师对 ultrap 玩家的微笑/皱眉/冷笑）：
  # 与 greet 一样只对「玩家进屋、NPC 收到 notice」这条路径生效。
  defp npc_init(conn, %{character: character, direction: :to}) do
    npc = conn.character

    cond do
      is_nil(npc) or String.starts_with?(npc.id, "player:") ->
        conn

      # LPC `if (!interactive(me = this_player())) return;`：只对玩家进屋生效。
      not is_binary(character.id) or not String.starts_with?(character.id, "player:") ->
        conn

      true ->
        case Kantele.World.NpcInit.init(npc, character, conn) do
          {:vision, text} ->
            room = %Kantele.World.Room{id: npc.room_id}
            Kantele.World.Room.tell_room(room, render_greeting(text, npc, character))
            conn

          _ ->
            conn
        end
    end
  end

  defp npc_init(conn, _event), do: conn

  # NPC 欢迎（对应 LPC greeting()）：有玩家进入房间且在欢迎台词，随机挑一句
  # 广播到房间。NPC 自己（player:*）或没有 greetings 的 NPC 直接跳过。
  # 台词自身已含 NPC 名与称谓（LPC say 的 "$N" 即说话者），直接原样广播。
  defp greet(conn, %{character: character, direction: :to}) do
    npc = conn.character

    cond do
      is_nil(npc) || String.starts_with?(npc.id, "player:") ->
        :ok

      # LPC `init()` 里的 `!is_fighting()`：NPC 在战斗时不问候
      fighting?(npc) ->
        :ok

      true ->
        # 先查逐 NPC 条件问候派发（LPC greeting() 忠实移植）；未注册回退静态池。
        case Kantele.World.NpcGreeting.greet(npc, character) do
          {:say, lines, action} when is_list(lines) ->
            # 台词按序全广播后，再执行收尾动作（如老鸨骂完把太监踢出门）
            Enum.each(lines, &emit_greeting(npc, character, &1))
            run_greeting_action(npc, character, action)

          {:say, lines} when is_list(lines) and lines != [] ->
            # handler 返回的台词按序全广播（对应 LPC 多次 command("say")）
            Enum.each(lines, &emit_greeting(npc, character, &1))

          :skip ->
            :ok

          _ ->
            case Map.get(npc.meta, :greetings) do
              lines when is_list(lines) and lines != [] ->
                # 静态池是「择一」台词池（LPC switch random），随机取一句
                say_greeting(npc, character, Enum.random(lines))

              _ ->
                :ok
            end
        end
    end
  end

  defp greet(_conn, _event), do: :ok

  defp say_greeting(npc, character, line) do
    room = %Kantele.World.Room{id: npc.room_id}
    Kantele.World.Room.tell_room(room, render_greeting(line, npc, character))
  end

  # handler 台词条目：二进制 = `command("say ...")`；
  # `{:vision, text}` / `{:vision, text, room_id, except}` = LPC `message("vision", ...)`
  # （`room_id`/`except` 可为 nil：默认 NPC 所在房间、不排除任何人）。
  defp emit_greeting(npc, character, {:vision, text, room_id, except}) when is_binary(text) do
    room = %Kantele.World.Room{id: room_id || npc.room_id}
    Kantele.World.Room.tell_room(room, render_greeting(text, npc, character), except)
  end

  defp emit_greeting(npc, character, {:vision, text}) when is_binary(text) do
    emit_greeting(npc, character, {:vision, text, nil, nil})
  end

  defp emit_greeting(npc, character, text) when is_binary(text) do
    say_greeting(npc, character, text)
  end

  # 台词播完后的收尾动作（对应 LPC greeting() 里 say 之后的副作用）。
  # `{:teleport, room_id}` = `me->move(<room>)`：NPC 进程没有玩家 conn，
  # 只能发事件让玩家进程自己走 `Teleport.teleport/2`。
  defp run_greeting_action(npc, character, {:teleport, room_id}) when is_binary(room_id) do
    # 两个 pid 都要是活的才投得动（房间快照里的 NPC/玩家理论上都有 pid，
    # 单测里可能没挂，宁可什么都不做也不要 send/2 抛 ArgumentError）
    if is_pid(Map.get(character, :pid)) and is_pid(Map.get(npc, :pid)) do
      send(character.pid, %Kalevala.Event{
        from_pid: npc.pid,
        topic: "character/teleport",
        data: %{room_id: room_id}
      })
    end

    :ok
  end

  # LPC qiu.c greeting 的 `kill_ob(ob)`：台词播完后由 NPC 向玩家发起 kill。
  defp run_greeting_action(npc, character, {:kill, _player}) do
    Kantele.World.NpcActions.NpcAttack.kill_ob(npc, character)
    :ok
  end

  # LPC greeting() 中对玩家 set_temp / delete_temp 的副作用（如马贼设 mazei 标记）。
  # meta 只有角色进程能安全修改并落盘，故经 trap/effect 事件投回。
  defp run_greeting_action(npc, character, {:trap_effects, effects}) when is_list(effects) do
    if is_pid(Map.get(character, :pid)) do
      send(character.pid, %Kalevala.Event{
        from_pid: if(is_pid(Map.get(npc, :pid)), do: npc.pid, else: self()),
        topic: "trap/effect",
        data: %{effects: effects}
      })
    end

    :ok
  end

  defp run_greeting_action(_npc, _character, _action), do: :ok

  # LPC `RANK_D->query_respect(me)`（me = 进屋玩家）：按性别/身份/年龄动态敬称。
  # 旧实现把 {respect} 写死为「客官」，与 LPC rankd.c:748-831 不等价（GAP #758）。
  defp render_greeting(line, npc, player) do
    line
    |> String.replace("{npc}", npc.name)
    |> String.replace("{name}", player.name)
    |> String.replace("{respect}", respect_of(player))
    |> String.replace("{rude}", "")
    |> String.replace("{expr}", "")
  end

  # trimmed 角色 / 无 meta 时 Helpers.respect/1 仍能按缺省（男性/20岁/无身份）返回。
  defp respect_of(player), do: Helpers.respect(player)

  # LPC `!is_fighting()`：NPC 在战斗时不问候。`meta.combat` 非空即战斗中。
  defp fighting?(%{meta: %{combat: %Combat{} = combat}}), do: Combat.fighting?(combat)
  defp fighting?(_), do: false

  def unsubscribe_error(conn, error) do
    Logger.error("Tried to unsubscribe from the old room and failed - #{inspect(error)}")

    conn
  end

  def subscribe_error(conn, error) do
    Logger.error("Tried to subscribe to the new room and failed - #{inspect(error)}")

    conn
  end
end
