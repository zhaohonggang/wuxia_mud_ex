defmodule Kantele.World.ItemActions.Board do
  @moduledoc """
  留言板物品动作：`post` / `read` / `discard`（对应 LPC `inherit/misc/bboard.c`）。

  由 `ItemActionHandlers` 按 handler 名分派：
  - `board_post` → `do_post`
  - `board_read` → `do_read`
  - `board_discard` → `do_discard`

  `post` 进入 `Kantele.Character.Controllers.BoardEditorController` 逐行编辑，
  完成后回调 `done_post`（签名处理 + `BoardService.add_note`）。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Character.Conn
  alias Kantele.Admin.Access
  alias Kantele.Character.Controllers.BoardEditorController
  alias Kantele.Character.Records
  alias Kantele.World.BoardService
  alias Kantele.World.Boards
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @impl true
  def run(conn, %{handler: handler, item: item} = params) do
    case {handler, Boards.board_of_item(item)} do
      {"board_post", %{} = board} -> do_post(conn, board, params)
      {"board_read", %{} = board} -> do_read(conn, board, params)
      {"board_discard", %{} = board} -> do_discard(conn, board, params)
      _ -> :not_handled
    end
  end

  # ---- post ----

  defp do_post(conn, board, %{trailing: trailing}) do
    arg = String.trim(trailing || "")

    if arg == "" do
      reply(conn, "留言请指定一个标题。\n")
    else
      {title, sign_index} = parse_post_arg(arg)

      title = if String.replace(title, " ", "") == "", do: "无标题", else: title

      character = current_character(conn)
      author = "#{character.name}-#{character.id}"

      editor = %{
        board_id: board.board_id,
        title: title,
        author: author,
        sign_index: sign_index,
        lines: []
      }

      conn
      |> put_private(:board_editor, editor)
      |> Conn.put_controller(BoardEditorController)
      |> Conn.assign(:prompt, false)
    end
  end

  # LPC `sscanf(arg, "%s with %d", arg, n) != 2 → n = 0`：
  # 仅单字标题 + ` with <数字>` 才解析出签名编号。
  defp parse_post_arg(arg) do
    case Regex.run(~r/^(\S+)\s+with\s+(\d+)\s*$/, arg) do
      [_, title, n] -> {title, String.to_integer(n)}
      _ -> {arg, 0}
    end
  end

  # ---- read ----

  defp do_read(conn, board, %{trailing: trailing}) do
    character = current_character(conn)
    arg = String.trim(trailing || "")

    cond do
      character.room_id == "wizard:noname_room" and not Access.wizardp(character) ->
        reply(conn, "该留言版只有巫师才能查阅。\n")

      true ->
        notes = safe_notes(board.board_id)

        cond do
          notes == [] ->
            reply(conn, "留言板上目前没有任何留言。\n")

          arg == "" ->
            reply(conn, "指令格式：read <留言编号>|new|next\n")

          true ->
            do_read_number(conn, board, character, notes, arg)
        end
    end
  end

  defp do_read_number(conn, board, character, notes, arg) do
    num =
      case arg do
        value when value in ["new", "next"] ->
          case Boards.board_last_read(character, board.board_id) do
            nil ->
              1

            last_read ->
              case Enum.find_index(notes, fn note -> note.time > last_read end) do
                nil -> length(notes) + 1
                index -> index + 1
              end
          end

        _ ->
          case Regex.run(~r/^(\d+)/, arg) do
            [_, n] -> String.to_integer(n)
            _ -> :invalid
          end
      end

    cond do
      num == :invalid ->
        reply(conn, "你要读第几张留言？\n")

      num < 1 or num > length(notes) ->
        reply(conn, "没有这张留言。\n")

      true ->
        note = Enum.at(notes, num - 1)

        header =
          "[#{num}] #{pad_trailing(note.title, 40)} #{note.author}(#{Boards.ctime_date(note.time)})\n" <>
            String.duplicate("-", 70) <> "\n"

        body =
          if String.ends_with?(note.msg, "\n"), do: note.msg, else: note.msg <> "\n"

        updated = Boards.put_board_last_read(character, board.board_id, note.time)
        updated = persist(conn, updated)

        updated
        |> reply(header <> body)
    end
  end

  # ---- discard ----

  defp do_discard(conn, board, %{trailing: trailing}) do
    character = current_character(conn)
    arg = String.trim(trailing || "")

    case Regex.run(~r/^(\d+)/, arg) do
      [_, n] ->
        num = String.to_integer(n)
        notes = safe_notes(board.board_id)

        cond do
          num < 1 or num > length(notes) ->
            reply(conn, "没有这张留言。\n")

          true ->
            note = Enum.at(notes, num - 1)
            own = "#{character.name}-#{character.id}"

            if note.author != own and not Access.archwizp(character) do
              reply(conn, "这个留言不是你写的。\n")
            else
              case BoardService.delete_note(board.board_id, num) do
                :ok -> reply(conn, "删除第 #{num} 号留言....Ok。\n")
                _ -> reply(conn, "没有这张留言。\n")
              end
            end
        end

      _ ->
        reply(conn, "指令格式：discard <留言编号>\n")
    end
  end

  # ---- 工具 ----

  defp current_character(conn) do
    conn.private.update_character || conn.character
  end

  defp persist(conn, character) do
    Records.save(character)
    put_character(conn, character)
  end

  defp safe_notes(board_id) do
    BoardService.notes(board_id)
  rescue
    _ -> []
  catch
    _, _ -> []
  end

  defp put_private(conn, key, value) do
    %{conn | private: Map.put(conn.private, key, value)}
  end

  defp pad_trailing(value, width), do: String.pad_trailing(to_string(value), width)

  defp reply(conn, text), do: RoomHelpers.render_to_player(conn, text)
end
