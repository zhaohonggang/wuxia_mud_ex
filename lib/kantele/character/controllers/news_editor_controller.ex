defmodule Kantele.Character.Controllers.NewsEditorController do
  @moduledoc """
  新闻发布编辑器（对应 LPC `feature/edit.c` + `newsd.c::done_post`）。

  由 `news post <标题>` 切入：
  - 逐行累积正文；单独一行 `.` 结束并保存；
  - `~q` 取消（输出「输入取消。」）；
  - `~e` 内建 vi 编辑器未移植，保持编辑状态（对应 LPC edit.c 的 `~e` 空分支）；
  - 结束后按 `done_post` 语义追加签名、做 `color_filter(text)+NOR`，
    写入 `NewsService` 并广播江湖传闻。
  """

  use Kalevala.Character.Controller

  alias Kalevala.Character.Conn
  alias Kantele.Character.CommandController
  alias Kantele.Character.CommandView
  alias Kantele.Communication
  alias Kantele.Editor.Line
  alias Kantele.World.NewsFormat
  alias Kantele.World.NewsService

  @impl true
  def init(conn) do
    case Map.get(conn.private, :news_editor) do
      nil ->
        Conn.put_controller(conn, CommandController)

      _state ->
        conn
        |> Conn.render(CommandView, "text", %{text: Line.instructions()})
        |> Conn.prompt(CommandView, "prompt", %{})
    end
  end

  @impl true
  def recv(conn, ""), do: conn

  def recv(conn, data) do
    state = Map.get(conn.private, :news_editor)
    {state, result} = Line.accumulate(state, data)

    case result do
      {:done, _text} ->
        finish(conn, state)

      :cancel ->
        cancel(conn)

      :use_vi ->
        continue(conn, state)

      :continue ->
        continue(conn, state)
    end
  end

  defp finish(conn, state) do
    # LPC edit.c：每输入一行就 `text += line + "\n"`（末行也带换行）
    raw_text = Enum.map_join(state.lines, "", fn line -> line <> "\n" end)
    character = current_character(conn)
    text = NewsFormat.apply_sign(raw_text, character, state.sign_index)
    content = NewsFormat.color_filter(text) <> NewsFormat.nor()

    result =
      NewsService.add_news(%{
        title: state.title,
        author_name: state.author_name,
        author_id: state.author_id,
        content: content,
        time: state.time
      })

    {reply_text, shout?} =
      case result do
        {:ok, _note} -> {"新闻发布完毕。\n", true}
        {:error, _reason} -> {"新闻发布失败。\n", false}
      end

    if shout? do
      shout_text =
        "\e[1;31m【江湖传闻】\e[0m" <>
          "\e[37m#{character.name}\e[37m[#{character.id}\e[37m]发布了一条新闻。\n\e[0m"

      Communication.announce("general", shout_text)
    end

    conn
    |> put_private(:news_editor, nil)
    |> Conn.render(CommandView, "text", %{text: reply_text})
    |> Conn.put_controller(CommandController)
    |> Conn.assign(:prompt, false)
  end

  defp cancel(conn) do
    conn
    |> put_private(:news_editor, nil)
    |> Conn.render(CommandView, "text", %{text: "输入取消。\n"})
    |> Conn.put_controller(CommandController)
    |> Conn.assign(:prompt, false)
  end

  defp continue(conn, state) do
    conn
    |> put_private(:news_editor, state)
    |> Conn.prompt(CommandView, "prompt", %{})
  end

  defp current_character(conn) do
    conn.private.update_character || conn.character
  end

  defp put_private(conn, key, value) do
    %{conn | private: Map.put(conn.private, key, value)}
  end
end
