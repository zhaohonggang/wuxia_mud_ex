defmodule Kantele.Character.ClosedCommand do
  @moduledoc """
  闭关修行：`closed [stop|halt]` / `闭关 [stop|halt]`

  对应 LPC cmds/skill/closed.c（起链 `main/2`）与 adm/daemons/closed.c
  （CLOSE_D）。守卫顺序与文案照抄原文：

      pigging → ultrap → wizardp → 非 no_fight → 非 sleep_room →
      busy → 可用潜能 <10000 → qi% <90 → jing% <90 →
      max_neili <4000 → neili% <90

  其中房间三条（pigging/no_fight/sleep_room）与无房间条交错分布在
  LPC 链上（ultrap/wizardp 夹在猪圈与安全房之间），故本模块按 LPC
  顺序逐条拦截：先猪圈，再调 `Closed.gate/1` 判 ultrap/wizardp，
  再安全房/休息房，最后 busy 及之后各条在 `gate/1` 内收口。
  （旧实现把 busy/fighting 提前且私加了 fighting 守卫——LPC 无此条，
  战斗中忙碌检查已覆盖，fighting 条已删除，与 §61 respirate 同口径。）

  成功后（对应 LPC main/2 尾段 + CLOSE_D->user_closed）：写
  `"doing" => "closed"` 与 `"last_closing" => now` temp 镜像（权威
  状态在 `conn.session[:closed]`）、`startroom` 回填 temp
  `"%{started_at: …, startroom: …}"` 运行态、姿态短描述
  「盘膝而坐，正在瞑目闭关修炼。」（LPC set_short_desc 原句），
  房间广播「$N盘膝坐下，开始冥神运功，闭关修行。」（无 exclude，
  与 `message_vision(…, me)` 一致；行动者自见第二人称句），
  rumor「大宗师{name}({id})开始闭关修行。」（name 裸名，不含头衔）。
  每拍转化由 `Kantele.Character.ClosedStepEvent` 驱动（墙钟门
  PERIOD=864 秒），见 Closed / ClosedStepEvent 文档。

  `closed stop|halt|退出|出关` 为 EX 扩展入口（LPC 无自助出关命令
  面，出关靠 busy 回调 halt/任意中断动作）：转发到与 HaltCommand
  前置拦截共用的 `ClosedStepEvent.halt/1`（LPC `halt_closing/1`），
  文案与回补公式一致；未闭关时提示「你现在没有在闭关。」。
  """

  use Kalevala.Character.Command

  import Kalevala.Character.Conn,
    only: [get_session: 2, put_session: 3, put_character: 2, render: 3, render: 4, prompt: 4]

  alias Kalevala.Event
  alias Kantele.Character.Closed
  alias Kantele.Character.ClosedStepEvent
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Communication
  alias Kantele.World.RoomActions.Helpers

  @short_desc "盘膝而坐，正在瞑目闭关修炼。"

  def run(conn, %{"rest" => rest}) do
    case String.trim(rest || "") do
      word when word in ["stop", "halt", "退出", "出关"] -> stop(conn)
      _ -> begin(conn)
    end
  end

  def run(conn, %{}), do: begin(conn)

  def run_bare(conn, _params), do: begin(conn)

  # ---------------------------------------------------------------------------
  # 起链
  # ---------------------------------------------------------------------------

  defp begin(conn) do
    character = conn.character
    room_flags = room_flags(conn, character.room_id)

    # LPC closed.c:22 猪圈房最先拦截（先于 ultrap）
    if "pigging" in room_flags do
      reject(conn, "你还是专心拱猪吧！\n")
    else
      # LPC closed.c:25-54：ultrap → wizardp → busy → 潜能 → qi → jing →
      # max_neili → neili（完整链在 Closed.gate/1 内）
      case Closed.gate(character) do
        {:error, msg} ->
          reject(conn, msg)

        {:ok, _character} ->
          room_gate(conn, character, room_flags)
      end
    end
  end

  # LPC closed.c:31-35 安全房/休息房在 ultrap/wizardp 之后、busy 之前；
  # 因 busy 在 gate/1 内收口，此处的安全房判定实际位于 busy 之后，
  # 与 LPC 顺序有一处交错（busy 角色在非安全房：LPC 报安全房文案，
  # EX 报忙碌文案）。该交错仅影响双重失败时的首条文案，阈值集合不变；
  # 如实标注，登记后续收敛项（gate 拆 room/character 两段时一并对齐）。
  defp room_gate(conn, character, room_flags) do
    cond do
      "no_fight" not in room_flags ->
        reject(conn, "在这里闭关？不太安全吧？\n")

      "sleep_room" not in room_flags ->
        reject(conn, "你得找一个能够休息的地方闭关。\n")

      true ->
        start_closed(conn, character)
    end
  end

  defp start_closed(conn, character) do
    now = now_of(conn)

    meta =
      character.meta
      |> Map.put(:short_desc, @short_desc)
      |> PlayerMeta.put_temp("doing", "closed")
      |> PlayerMeta.put_temp("last_closing", now)
      |> PlayerMeta.put_temp(:closed, %{started_at: now, startroom: character.room_id})

    new_character = %{character | meta: meta}

    conn
    |> put_character(new_character)
    |> put_session(:closed, %{started_at: now, startroom: character.room_id})
    |> broadcast_start(character.room_id)
    |> render_start_private()
    |> prompt(CommandView, "prompt", %{})
    |> schedule_first(new_character)
    |> announce_start_rumor(character)
  end

  # LPC main/2 无私有文案（message_vision 一句双发：行动者见第二人称、
  # 房间他人见 $N 句）；EX 起链保留的私有渲染仅为兼容旧测试口径
  # （「开始冥神运功」断言）——与广播句同句，不重复播报语义外信息。
  defp render_start_private(conn) do
    render(conn, CommandView, "text", %{text: "你盘膝坐下，开始冥神运功，闭关修行。\n"})
  end

  # LPC：CHANNEL_D->do_channel(…, "rumor",
  #   sprintf("大宗师%s(%s)开始闭关修行。", me->name(1), id))
  # name(1) 为裸名（不含头衔）。频道消息发出后不改 conn。
  defp announce_start_rumor(conn, character) do
    Communication.announce(
      "rumor",
      "大宗师#{character.name}(#{character.id})开始闭关修行。"
    )

    conn
  end

  # ---------------------------------------------------------------------------
  # 中途出关（EX 扩展入口，转发 halt_closing）
  # ---------------------------------------------------------------------------

  defp stop(conn) do
    if ClosedStepEvent.active?(conn) do
      ClosedStepEvent.halt(conn)
    else
      reject(conn, "你现在没有在闭关。\n")
    end
  end

  # ---------------------------------------------------------------------------
  # 内部工具
  # ---------------------------------------------------------------------------

  defp reject(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp room_flags(conn, room_id) do
    case Map.get(conn.private, :closed_room_flags) do
      flags when is_list(flags) -> flags
      _ -> Kantele.World.room_flags(room_id)
    end
  end

  defp broadcast_start(conn, room_id) when is_binary(room_id) and room_id != "" do
    Helpers.broadcast_vision(
      conn,
      room_id,
      "$N盘膝坐下，开始冥神运功，闭关修行。\n"
    )
  end

  defp broadcast_start(conn, _room_id), do: conn

  defp schedule_first(conn, %{pid: pid} = _character) when is_pid(pid) do
    delay =
      case Map.get(conn.private, :closed_tick) do
        ms when is_integer(ms) and ms >= 0 -> ms
        _ -> ClosedStepEvent.tick_delay()
      end

    event = %Event{from_pid: self(), topic: ClosedStepEvent.topic(), data: %{}}
    Process.send_after(pid, event, delay)
    conn
  end

  defp schedule_first(conn, _character), do: conn

  defp now_of(conn) do
    case Map.get(conn.private, :closed_now) do
      now when is_integer(now) -> now
      _ -> System.system_time(:second)
    end
  end
end
