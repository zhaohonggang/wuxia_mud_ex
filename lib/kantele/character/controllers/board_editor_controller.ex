defmodule Kantele.Character.Controllers.BoardEditorController do
  @moduledoc """
  留言板发帖编辑器（对应 LPC `feature/edit.c` + `bboard.c::done_post`）。

  由 `post <标题>`（物品动作 `board_post`）切入：
  - 逐行累积正文；单独一行 `.` 结束并保存；
  - `~q` 取消（输出「输入取消。」）；
  - `~e` 内建 vi 编辑器未移植，保持编辑状态（对应 LPC edit.c 的 `~e` 空分支）；
  - 结束后按 `done_post` 语义追加签名并写入 `BoardService`。
  """

  use Kalevala.Character.Controller

  alias Kalevala.Character.Conn
  alias Kantele.Character.CommandController
  alias Kantele.Character.CommandView
  alias Kantele.Editor.Line
  alias Kantele.World.BoardService
  alias Kantele.World.Boards

  @impl true
  def init(conn) do
    case Map.get(conn.private, :board_editor) do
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
    state = Map.get(conn.private, :board_editor)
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
    msg = Boards.apply_sign(raw_text, character, state.sign_index)

    result =
      BoardService.add_note(state.board_id, %{
        title: state.title,
        author: state.author,
        msg: msg
      })

    text =
      case result do
        {:ok, _note} -> "留言完毕。\n"
        {:error, _reason} -> "留言失败。\n"
      end

    conn
    |> put_private(:board_editor, nil)
    |> Conn.render(CommandView, "text", %{text: text})
    |> Conn.put_controller(CommandController)
    |> Conn.assign(:prompt, false)
  end

  defp cancel(conn) do
    conn
    |> put_private(:board_editor, nil)
    |> Conn.render(CommandView, "text", %{text: "输入取消。\n"})
    |> Conn.put_controller(CommandController)
    |> Conn.assign(:prompt, false)
  end

  defp continue(conn, state) do
    conn
    |> put_private(:board_editor, state)
    |> Conn.prompt(CommandView, "prompt", %{})
  end

  defp current_character(conn) do
    conn.private.update_character || conn.character
  end

  defp put_private(conn, key, value) do
    %{conn | private: Map.put(conn.private, key, value)}
  end
end
