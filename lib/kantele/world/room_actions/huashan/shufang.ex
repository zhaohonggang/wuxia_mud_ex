defmodule Kantele.World.RoomActions.Huashan.Shufang do
  @moduledoc """
  华山书房 `zhengli`（`#64`：`d/huashan/shufang.c::do_zhengli`）。

  扣气 5；房间 state `book_count`（初值 1，无房间 reset 心跳故首次使用补种）> 0
  且 `random(5) == 3` 时找到 `clone_lib:sword_book2` 并减 1，否则白忙。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:shufang"
  @book_count "book_count"

  @impl true
  def run(conn, %{verb: "do_zhengli", room_id: @room_id}) do
    conn = Common.damage_vital(conn, :qi, 5)
    remaining = book_count()

    if remaining > 0 and :rand.uniform(5) == 3 do
      Common.put_room_state(@room_id, @book_count, remaining - 1)

      conn
      |> Common.vision(@room_id, "$N辛辛苦苦整理了好半天，居然在破杂物堆里发现了一本书。\n")
      |> Helpers.give_item("clone_lib:sword_book2")
    else
      Common.vision(conn, @room_id, "$N辛辛苦苦整理了好半天，啥都没找到，真是白忙了。\n")
    end
  end

  def run(_conn, _params), do: :not_handled

  defp book_count do
    value = Common.get_room_state(@room_id, @book_count)
    if is_integer(value), do: value, else: 1
  end
end
