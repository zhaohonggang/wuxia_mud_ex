defmodule Kantele.Character.NewsAutoNoticeEvent do
  @moduledoc """
  离线新闻定时提醒（对应 LPC `adm/daemons/newsd.c::auto_notice`）。

  LPC 在 `prompt_user` 的「已有 `last_read_news`」登录分支里
  `start_call_out(bind(auto_notice), 10 + random(10))`；`auto_notice` 每次：
  1. 若最新新闻时间 `<= last_read_news`（或没有新闻）→ 停止，不再续约；
  2. 否则先续约 `30 + random(30)` 秒；
  3. 若玩家不在活体状态（`!living` 或 `block_msg/all`）→ 本次不显示，等待下一次；
  4. 找出最早一条未读新闻，输出离线更新提示 + 该新闻，并把 `last_read_news`
     推进到该新闻时间后落盘。

  EX 以角色进程自投递事件实现：`Process.send_after(character.pid, %Kalevala.Event{
  topic: "character/news_auto_notice"})`，由本模块 `step/2` 在 Foreman 进程内
  安全读写角色与落盘（与 `ClosedStepEvent` 同模式）。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Character.Carry
  alias Kantele.Character.CommandView
  alias Kantele.Character.Records
  alias Kantele.World.NewsFormat
  alias Kantele.World.NewsPrompt
  alias Kantele.World.NewsService

  @topic "character/news_auto_notice"
  @initial_min 10
  @initial_max 10
  @repeat_min 30
  @repeat_max 30

  @hic "\e[1;36m"
  @hiy "\e[1;33m"
  @wht "\e[37m"
  @cyn "\e[36m"
  @nor "\e[0m"
  @rule76 String.duplicate("-", 76)

  @doc "事件 topic（供测试与调用方引用）"
  def topic, do: @topic

  @doc "登录后启动首次提醒（LPC `10 + random(10)` 秒）。"
  def schedule_initial(pid) when is_pid(pid) do
    Process.send_after(pid, event(), (@initial_min + :rand.uniform(@initial_max) - 1) * 1000)
  end

  def schedule_initial(_), do: nil

  defp schedule_next(pid) when is_pid(pid) do
    Process.send_after(pid, event(), (@repeat_min + :rand.uniform(@repeat_max) - 1) * 1000)
  end

  defp schedule_next(_), do: nil

  defp event do
    %Event{from_pid: self(), topic: @topic, data: %{}}
  end

  @doc "事件处理：一次 `auto_notice` 检查/提醒。"
  def step(conn, _event) do
    character = conn.character
    notes = NewsService.all_notes()
    last_read = NewsPrompt.last_read_news(character) || 0

    cond do
      notes == [] ->
        conn

      List.last(notes).time <= last_read ->
        conn

      true ->
        # LPC：先续约，再判断活体/屏蔽消息
        schedule_next(Map.get(character, :pid))

        if not Carry.living?(character) do
          conn
        else
          index = Enum.find_index(notes, fn note -> note.time > last_read end) || 0
          note = Enum.at(notes, index)

          text =
            @wht <>
              "\n在你离线期间「" <>
              @hiy <>
              "炎黄群侠传之炎黄武魂" <>
              @nor <>
              @wht <>
              "」有过更新，请认真阅读以下新闻。\n\n" <>
              @nor <>
              " [#{index + 1}] #{pad_trailing(note.title, 40)} #{author_string(note)}" <>
              "#{@wht}『 #{@cyn}#{NewsFormat.ctime_date(note.time)}#{@nor}#{@wht} 』\n" <>
              @hic <>
              "≡" <>
              @hiy <>
              @rule76 <>
              @hic <>
              "≡\n" <>
              @nor <>
              note.content <> "\n"

          conn =
            if note.time > last_read do
              updated = put_last_read_news(character, note.time)
              Records.save(updated)
              put_character(conn, updated)
            else
              conn
            end

          conn
          |> render(CommandView, "text", %{text: text})
          |> prompt(CommandView, "prompt", %{})
        end
    end
  end

  defp put_last_read_news(character, time) do
    meta = character.meta
    env = Map.get(meta, :env) || %{}
    %{character | meta: %{meta | env: Map.put(env, :last_read_news, time)}}
  end

  defp author_string(note), do: "#{note.author_name}-#{note.author_id}"
  defp pad_trailing(value, width), do: String.pad_trailing(to_string(value), width)
end
