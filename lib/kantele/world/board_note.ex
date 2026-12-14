defmodule Kantele.World.BoardNote do
  @moduledoc """
  留言板留言（对应 LPC `inherit/misc/bboard.c` 持久化的 `notes` 数组）。

  字段与 LPC 留言 map 一一对应：
  - `board_id`：所属留言板（LPC `query("board_id")`，存盘文件名）
  - `title`：标题（LPC `note["title"]`）
  - `author`：作者串 `"name-id"`（LPC `note["author"]`）
  - `time`：发表时间（Unix 秒，单调递增）
  - `msg`：正文（LPC `note["msg"]`）
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "board_notes" do
    field(:board_id, :string)
    field(:title, :string)
    field(:author, :string)
    field(:time, :integer)
    field(:msg, :string)

    timestamps()
  end

  def changeset(note, attrs) do
    note
    |> cast(attrs, [:board_id, :title, :author, :time, :msg])
    |> validate_required([:board_id, :title, :author, :time, :msg])
  end
end
