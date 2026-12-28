defmodule Kantele.World.RoomActions.Huashan.Stone do
  @moduledoc """
  巨石上 `jump`（`#64`：`d/huashan/stone.c::do_jump`）→ `huashan:shanhongpb`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:stone"

  @impl true
  def run(conn, %{verb: "do_jump", room_id: @room_id}) do
    if Common.busy_or_fighting?(Common.current(conn)) do
      Common.render(conn, "你忙完了再说吧！\n")
    else
      conn
      |> Common.vision(@room_id, "$N纵身跳上瀑布 ……\n")
      |> Helpers.move_to("huashan:shanhongpb")
    end
  end

  def run(_conn, _params), do: :not_handled
end
