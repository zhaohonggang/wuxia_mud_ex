defmodule Kantele.Character.ClosedStepEvent do
  @moduledoc """
  闭关心跳（对应 LPC cmds/skill/closed.c 的 `closing/1` +
  `halt_closing/1`，CLOSE_D 的 `user_closed`/`user_opened`）

  `closed` 起链后，每一拍由本模块以
  `Process.send_after(character.pid, %Kalevala.Event{topic: "character/closed_step"})`
  投递到玩家进程，经 `Kantele.Character.Events` 路由到 `step/2`。
  驱动节拍仅为自投递间隔；是否产出由 `Closed.tick/3` 的墙钟门
  （PERIOD=864 秒）决定——未满周期不产出、直接续拍。

  收尾两路（均先清会话态/姿态/镜像并落盘，再发房间行与 rumor）：

  - 潜能耗尽（LPC closing/1 前段）：私有「你的潜能耗尽了。」、
    房间「$N睁开双目，缓缓吐了一口气，站了起来。」（排除行动者）、
    rumor「听说{name}({id})闭关功德圆满。」。
  - 中断（LPC halt_closing/1）：私有「你中止了闭关。」、
    房间 HIY「$N大喝一声，睁开眼来，一股气流登时将众人迫退四步。\n\n」、
    rumor「听说{name}闭关中途突然复出。」；潜能回补
    `div(learned_points - potential, 2)`（仅 >0 时加潜，与 LPC
    `add("potential", …)` 的负数收敛等价）。

  `halt/1` 供 HaltCommand 前置拦截与 `closed stop` 转发复用；
  tick 内战斗/死亡中断同走此路（与 RespirateEvent 同构）。

  ## 与 LPC 的已知模型差异（如实标注，不假装等价）

  - LPC `start_busy` 是 callback busy（每跳回调 closing/1，game tick
    驱动）；EX 无 callback busy 引擎，用角色进程自投递 tick + 会话态
    `conn.session[:closed]` 等价表达；墙钟门保证产出周期与 LPC 一致。
  - 离线非交互收尾（LPC 耗尽且 `!interactive(me)` 时 `chat* haha` +
    `user_quit` 强制下线）依赖 CLOSE_D 离线续跑，登记二期
    （见 Closed 文档）；本期在线耗尽分支照 LPC 在线路径处理。

  ## 测试注入

  `conn.private[:closed_tick]` 覆盖自投递间隔（毫秒）；
  `conn.private[:closed_now]` 覆盖墙钟秒（默认 `System.system_time/1`）；
  `conn.private[:closed_rng]` 覆盖随机函数（默认 LPC 风格）；
  `conn.private[:closed_no_save]` 为真时跳过落盘（事件层测试用，
  与 Accounts/RoomActions 既有测试私键惯例一致）。
  """

  use Kalevala.Character.Event

  # 不整表 import Conn：其 halt/1 会与本地 halt/1（LPC halt_closing）冲突；
  # 本模块需要的 Conn 函数逐个 import（与 RespirateEvent 同理）。
  import Kalevala.Character.Conn,
    only: [get_session: 2, put_session: 3, put_character: 2, render: 3, render: 4, prompt: 4]

  alias Kalevala.Event
  alias Kantele.Character.Closed
  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Communication
  alias Kantele.World.RoomActions.Helpers

  @topic "character/closed_step"
  @tick_interval 5000

  # LPC ansi.h 的 HIY/NOR
  @hiy "\e[1;33m"
  @nor "\e[0m"

  @doc "事件 topic（供 `closed` 起链复用）"
  def topic, do: @topic

  @doc "tick 自投递间隔（毫秒，驱动节拍；产出周期由墙钟门决定）"
  def tick_delay, do: @tick_interval

  @doc "是否处于闭关中（`halt` 拦截与重入守卫用；权威状态在 session）"
  def active?(conn), do: get_session(conn, :closed) != nil

  @doc """
  闭关中断（对应 LPC `halt_closing/1`）：回补潜能、清会话态/姿态/镜像
  并落盘，私发 + 房间广播（排除行动者）+ rumor。供 HaltCommand 与
  `closed stop` 转发复用；tick 内战斗/死亡中断同走此路。
  """
  def halt(conn) do
    character = conn.character
    stats = character.meta.stats

    # LPC halt_closing：add("potential", (learned_points - potential) / 2)
    refund = div((stats.learned_points || 0) - (stats.potential || 0), 2)
    stats = if refund > 0, do: Stats.add_potential(stats, refund), else: stats

    character =
      %{character | meta: Map.put(character.meta, :stats, stats)}
      |> clear_closed_state()

    Records.save(character)

    conn
    |> put_session(:closed, nil)
    |> put_character(character)
    |> render(CommandView, "text", %{text: "你中止了闭关。\n"})
    |> broadcast_halt_room(character.room_id)
    |> prompt(CommandView, "prompt", %{})
    |> then(&announce_halt_rumor(&1, character))
  end

  def step(conn, _event) do
    case get_session(conn, :closed) do
      nil -> conn
      _state -> tick(conn)
    end
  end

  # ---------------------------------------------------------------------------
  # 每拍
  # ---------------------------------------------------------------------------

  defp tick(conn) do
    character = conn.character
    combat = character.meta.combat

    # 与 RespirateEvent 同构：战斗/死亡中断走 halt（LPC 职责由 busy
    # 回调中断承担；EX 无 callback 引擎，故 tick 内显式判定）。
    if Combat.fighting?(combat) or combat.dead do
      halt(conn)
    else
      now = now_of(conn)
      rng = rng_of(conn)

      case Closed.tick(character, now, rng) do
        {:done, done_character, _messages} ->
          finish_done(conn, done_character)

        {:wait, waited_character, _messages} ->
          # 未满周期（或时钟回拨已重置时间戳）：无转化、直接续拍
          conn
          |> put_character(waited_character)
          |> persist()
          |> schedule_next(conn)

        {:ok, new_character, messages} ->
          conn
          |> put_character(new_character)
          |> render_round(new_character, messages)
          |> persist()
          |> schedule_next(conn)
      end
    end
  end

  # 潜能耗尽收尾（LPC closing/1 前段，在线路径）
  defp finish_done(conn, character) do
    character = clear_closed_state(character)
    Records.save(character)

    conn
    |> put_session(:closed, nil)
    |> put_character(character)
    |> render(CommandView, "text", %{text: "你的潜能耗尽了。\n"})
    |> broadcast_done_room(character.room_id)
    |> prompt(CommandView, "prompt", %{})
    |> then(&announce_done_rumor(&1, character))
  end

  # 一轮私有文案：Closed.tick 的 messages 在前，技能升级回调文案在后
  # （与 take_character_notices 的调用顺序约定一致）。
  defp render_round(conn, character, messages) do
    {character, notices} = SkillUpgrade.take_character_notices(character)

    conn = put_character(conn, character)

    texts = List.wrap(messages) ++ List.wrap(notices)

    Enum.reduce(texts, conn, fn msg, acc ->
      acc
      |> render(CommandView, "text", %{text: to_string(msg)})
      |> prompt(CommandView, "prompt", %{})
    end)
  end

  # ---------------------------------------------------------------------------
  # 房间广播与 rumor
  # ---------------------------------------------------------------------------

  # LPC closing/1 尾段 message_vision（行动者自见「你睁开双目…」？
  # message_vision 对行动者渲染第二人称——EX 广播排除行动者，行动者
  # 只见私发的「你的潜能耗尽了。」（与 RespirateEvent finish 同口径）。
  defp broadcast_done_room(conn, room_id)
       when not is_binary(room_id) or room_id == "",
       do: conn

  defp broadcast_done_room(conn, room_id) do
    Helpers.broadcast_vision(
      conn,
      room_id,
      "$N睁开双目，缓缓吐了一口气，站了起来。\n",
      exclude_actor: true
    )
  end

  # LPC halt_closing 的 message_vision：HIY "$N" HIY "大喝一声…\n\n" NOR。
  # EX broadcast_vision 不处理 ANSI 模板标记，色标直接嵌入模板字符串。
  defp broadcast_halt_room(conn, room_id)
       when not is_binary(room_id) or room_id == "",
       do: conn

  defp broadcast_halt_room(conn, room_id) do
    Helpers.broadcast_vision(
      conn,
      room_id,
      @hiy <> "$N" <> @hiy <> "大喝一声，睁开眼来，一股气流登时将众人迫退四步。\n\n" <> @nor,
      exclude_actor: true
    )
  end

  # LPC rumor 是频道消息（do_channel），不是房间广播；发出后不改 conn。
  defp announce_done_rumor(conn, character) do
    Communication.announce(
      "rumor",
      "听说#{character.name}(#{character.id})闭关功德圆满。"
    )

    conn
  end

  defp announce_halt_rumor(conn, character) do
    Communication.announce("rumor", "听说" <> character.name <> "闭关中途突然复出。")
    conn
  end

  # ---------------------------------------------------------------------------
  # 内部工具
  # ---------------------------------------------------------------------------

  # 清姿态与镜像（对应 LPC user_opened：delete doing、set_short_desc(0)、
  # delete_temp last_closing、delete startroom）。EX 无 startroom 字段，
  # doing/last_closing 均在 temp，以 delete 表示「不在闭关」。
  defp clear_closed_state(character) do
    meta =
      character.meta
      |> Map.put(:short_desc, nil)
      |> PlayerMeta.delete_temp(:closed)
      |> PlayerMeta.delete_temp("doing")
      |> PlayerMeta.delete_temp("last_closing")

    %{character | meta: meta}
  end

  defp persist(conn) do
    unless Map.get(conn.private, :closed_no_save) do
      Records.save(conn.private.update_character || conn.character)
    end

    conn
  end

  defp now_of(conn) do
    case Map.get(conn.private, :closed_now) do
      now when is_integer(now) -> now
      _ -> System.system_time(:second)
    end
  end

  defp rng_of(conn) do
    case Map.get(conn.private, :closed_rng) do
      fun when is_function(fun, 1) -> fun
      _ -> &lpc_random/1
    end
  end

  defp schedule_next(conn, original_conn) do
    character = original_conn.character

    case character do
      %{pid: pid} when is_pid(pid) ->
        delay =
          case Map.get(original_conn.private, :closed_tick) do
            ms when is_integer(ms) and ms >= 0 -> ms
            _ -> @tick_interval
          end

        event = %Event{from_pid: self(), topic: @topic, data: %{}}
        Process.send_after(pid, event, delay)
        conn

      _ ->
        conn
    end
  end

  # LPC random(n) 返回 0..n-1；n<=0 时为 0
  defp lpc_random(n) when n > 0, do: :rand.uniform(n) - 1
  defp lpc_random(_), do: 0
end
