defmodule Kantele.Character.SuicideStepEvent do
  @moduledoc """
  自杀倒计时心跳（对应 LPC `cmds/usr/suicide.c` 的 `slow_suicide/1` callback busy）。

  密码校验通过后由 `Kantele.Character.SuicideCommand` 在 `conn.session[:suicide]`
  写入 `%{started_at, last, from}`（对应 LPC `suicide/time|last|from` 三个 temp），
  并以 `Process.send_after(character.pid, %Kalevala.Event{topic: "character/suicide_step"})`
  自投递本事件，经 `Kantele.Character.Events` 玩家 scope 路由到 `step/2`
  （与 `ClosedStepEvent` / `NewsAutoNoticeEvent` 同模式；EX 无 callback busy 引擎，
  故用会话态 + 自投递 tick 等价表达）。

  每拍语义照抄 LPC `slow_suicide/1`：

  - `t = now - started_at`；`t < last`（时钟回拨）→ 清状态停链；
  - `t < 15` 且距上次提醒不足 5 秒 → 静默续拍；
  - `t < 15` 且已满 5 秒 → 提醒「你还有X秒钟仔细考虑(halt停止)」并续拍；
  - `t >= 15` → 执行删档链（告别 → rumor/日志 → 房间消息 → `delete_by_name` → halt）。

  `halt` 后悔期由 `Kantele.Character.HaltCommand` 先行拦截：检测到
  `session[:suicide]` 时清状态并输出 LPC `halt_suicide` 文案。

  已知架构差异（如实标注，不假装等价）：

  - LPC 的 `suicide/from` 来自 `query_ip_number(me)`；EX 连接层无 IP 存取口，
    日志中联线来源留空，**不伪造 IP**。
  - LPC 密码为隐藏 `input_to` + `crypt(ad_password)`；EX `passwd` 沿用明文
    `meta.password` 约定，`suicide -f <密码>` 内联校验（见 SuicideCommand 文档）。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Communication
  alias Kantele.World.Room
  alias Kantele.Util.ChineseNumber
  alias ExVenture.Characters

  @topic "character/suicide_step"
  @tick_interval 1000
  @window_seconds 15
  @remind_interval 5
  @log_file "data/logs/suicide.log"

  @hir "\e[1;31m"
  @hig "\e[1;32m"
  @hic "\e[1;36m"
  @hiy "\e[1;33m"
  @hiw "\e[1;37m"
  @nor "\e[0m"

  @doc "事件 topic（供 `suicide` 起链与 `halt` 复用）"
  def topic, do: @topic

  @doc "tick 间隔（毫秒）"
  def tick_delay, do: @tick_interval

  @doc "倒计时窗口（秒，对应 LPC 的 15）"
  def window_seconds, do: @window_seconds

  @doc "是否处于倒计时中（`halt` 拦截与 `suicide` 重入守卫用）"
  def active?(conn), do: get_session(conn, :suicide) != nil

  @doc """
  清除倒计时状态（对应 LPC `delete_temp("suicide")`）：清 session 与 temp 镜像。
  供 `halt` 后悔中止复用。
  """
  def clear_state(conn) do
    character = conn.character

    new_meta =
      case character.meta do
        %PlayerMeta{} = meta -> PlayerMeta.delete_temp(meta, :suicide)
        meta when is_map(meta) -> PlayerMeta.delete_temp(meta, :suicide)
        _ -> character.meta
      end

    conn
    |> put_character(%{character | meta: new_meta})
    |> put_session(:suicide, nil)
  end

  @doc """
  起链首拍：向角色进程自投递 step 事件（延迟可由 `conn.private[:suicide_tick]` 覆盖，供测试）。
  """
  def schedule_first(conn, %{pid: pid} = _character) when is_pid(pid) do
    delay = Map.get(conn.private || %{}, :suicide_tick, @tick_interval)
    Process.send_after(pid, %Event{from_pid: self(), topic: @topic, data: %{}}, delay)
    conn
  end

  def schedule_first(conn, _character), do: conn

  @doc "事件处理：一次 `slow_suicide` 检查。"
  def step(conn, _event) do
    case get_session(conn, :suicide) do
      nil -> conn
      state -> tick(conn, state)
    end
  end

  # ---------------------------------------------------------------------------
  # 每拍（照抄 LPC slow_suicide 的判定顺序）
  # ---------------------------------------------------------------------------

  defp tick(conn, state) do
    started_at =
      Map.get(state, :started_at) || Map.get(state, :time) || System.system_time(:second)

    last = Map.get(state, :last) || 0
    t = System.system_time(:second) - started_at

    cond do
      t < last ->
        # LPC: t < suicide/last -> delete_temp("suicide/") 并返回 0 停链
        clear_state(conn)

      t < @window_seconds ->
        if t - last < @remind_interval do
          schedule_next(conn)
        else
          new_last = div(t, @remind_interval) * @remind_interval
          remaining = ChineseNumber.to_chinese(@window_seconds - t)

          text =
            @hir <>
              "\n你还有" <>
              remaining <> "秒钟仔细考虑(" <> @hic <> "halt停止" <> @hir <> ")。\n" <> @nor

          conn
          |> put_session(:suicide, Map.put(state, :last, new_last))
          |> render(CommandView, "text", %{text: text})
          |> prompt(CommandView, "prompt", %{})
          |> schedule_next()
        end

      true ->
        expire(conn)
    end
  end

  # ---------------------------------------------------------------------------
  # 到期删档链（顺序照抄 LPC slow_suicide 后半段）
  # ---------------------------------------------------------------------------

  defp expire(conn) do
    character = conn.character
    name = character.name
    room_id = character.room_id

    conn = clear_state(conn)

    # LPC: write(HIW "\n既然如此…那就……永别了，" + name + "。\n" HIC ...「炎黄群侠传」...)
    farewell =
      @hiw <>
        "\n既然如此…那就……永别了，#{name}。\n" <>
        @hic <> "欢迎您能够以新的身份再次光临「" <> @hiy <> "炎黄群侠传" <> @hic <> "」。\n\n" <> @nor

    conn =
      conn
      |> assign(:prompt, false)
      |> render(CommandView, "text", %{text: farewell})

    # LPC: if (combat_exp >= 1000) { rumor 广播; log_file("static/suicide", ...) }
    if combat_exp(character) >= 1000 do
      Communication.announce("rumor", "#{name}自杀了，以后你再也看不到这个人了。\n")
      log_path = Map.get(conn.private || %{}, :suicide_log_file, @log_file)
      log_suicide(log_path, character)
    end

    # LPC: tell_room(environment(me), name + "在你的面前化作轻烟，渐渐消失了……\n", ({me}))
    if is_binary(room_id) do
      Room.tell_room(%{id: room_id}, "#{name}在你的面前化作轻烟，渐渐消失了……\n", character.pid)
    end

    # LPC: UPDATE_D->remove_user(me->query("id"))
    Characters.delete_by_name(name)

    halt(conn)
  end

  defp schedule_next(conn) do
    case conn.character do
      %{pid: pid} when is_pid(pid) ->
        Process.send_after(
          pid,
          %Event{from_pid: self(), topic: @topic, data: %{}},
          @tick_interval
        )

        conn

      _ ->
        conn
    end
  end

  defp combat_exp(character) do
    case character.meta do
      %{stats: %{combat_exp: exp}} when is_integer(exp) -> exp
      _ -> 0
    end
  end

  # LPC log_time() + log_id(me) + query_ip_number(me)；EX 无 IP 口，联线留空（见 moduledoc）。
  defp log_suicide(path, character) do
    File.mkdir_p!(Path.dirname(path))

    line =
      "#{DateTime.utc_now() |> DateTime.to_iso8601()} 用户（#{character.id || character.name}）自杀档案来自联线 。\n"

    File.write(path, line, [:append])
  rescue
    _ -> :ok
  catch
    _, _ -> :ok
  end

  @doc "LPC `halt_suicide` 文案（供 `halt` 复用）"
  def halt_text, do: @hig <> "你打消了寻死的念头。\n" <> @nor
end
