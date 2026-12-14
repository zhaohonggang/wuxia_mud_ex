defmodule Kantele.World.BoardDisplay do
  @moduledoc """
  留言板 `short()` / `long()` 渲染（对应 LPC `inherit/misc/bboard.c`）。

  - `short_text/2`：房间/物品列表中的短名，带留言数/未读数；
  - `long_text/3`：`look <留言板>` 的长描述（基础描述 + 使用说明 + 最近 50 条留言），
    `wizard:noname_room` 非巫师只显示限制文案。

  留言从 `Kantele.World.BoardService` 读取；DB 不可用（如纯函数测试）时降级为
  空留言列表，不影响既有 `look` 渲染。
  """

  alias Kantele.Admin.Access
  alias Kantele.World.BoardService
  alias Kantele.World.Boards

  @hic "\e[1;36m"
  @hiy "\e[1;33m"
  @hir "\e[1;31m"
  @nor "\e[0m"

  @doc "LPC `bboard.c::short()`（无留言板元数据时返回物品名）"
  def short_text(item, viewer) do
    case Boards.board_of_item(item) do
      nil ->
        item.name

      board ->
        notes = safe_notes(board.board_id)

        if notes == [] do
          item.name <> " [ 没有任何留言 ]"
        else
          last_read = Boards.board_last_read(viewer, board.board_id)
          unread = unread_count(notes, last_read)

          if unread > 0 do
            "#{@hic}#{item.name}#{@nor} [ #{length(notes)} 张留言，#{@hiy}#{unread}#{@nor} 张" <>
              "#{@hir}未读#{@nor}]"
          else
            "#{item.name} [ #{length(notes)} 张留言 ]"
          end
        end
    end
  end

  @doc "LPC `bboard.c::long()`"
  def long_text(item, viewer, room_id) do
    case Boards.board_of_item(item) do
      nil ->
        item.description || ""

      board ->
        if room_id == "wizard:noname_room" and not Access.wizardp(viewer) do
          "该留言版只有巫师才能查阅。\n"
        else
          notes = safe_notes(board.board_id)
          description = item.description || ""

          if notes == [] do
            description
          else
            msg = description <> "留言版的使用方法请见 help board。\n"
            last_read = Boards.board_last_read(viewer, board.board_id) || 0
            offset = max(length(notes) - 50, 0)

            lines =
              notes
              |> Enum.drop(offset)
              |> Enum.with_index(offset + 1)
              |> Enum.map(fn {note, index} ->
                color = if note.time > last_read, do: @hiy, else: ""

                "#{color}[#{String.pad_leading(to_string(index), 2)}]#{@nor}  " <>
                  "#{String.pad_trailing(note.title, 40)} " <>
                  "#{String.pad_leading(note.author, 12)} (#{Boards.ctime_15(note.time)})\n"
              end)

            msg <> Enum.join(lines)
          end
        end
    end
  end

  @doc "未读留言数（`time > last_read`）"
  def unread_count(notes, last_read) do
    last_read = last_read || 0
    Enum.count(notes, fn note -> note.time > last_read end)
  end

  defp safe_notes(board_id) do
    BoardService.notes(board_id)
  rescue
    _ -> []
  catch
    _, _ -> []
  end
end
