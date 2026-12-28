defmodule Kantele.World.RoomActions.Mingjiao.Gudi2.Climb do
  @moduledoc """
  `d/mingjiao/gudi2.c::do_climb`：`climb tree` 失手跌落 `mingjiao:shanjiao` 并昏厥。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @deny "你打算往哪里爬？\n"
  @try "$N手攀松树，摇了两摇，试试是否结实。\n"
  @fall "$N忽然一个失手，向悬崖下直跌下去。\n"
  @target "mingjiao:shanjiao"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg) != "tree" do
      Helpers.render_to_player(conn, @deny)
    else
      conn
      |> Helpers.broadcast_vision(room_id, @try)
      |> Helpers.broadcast_vision(room_id, @fall)
      |> Helpers.move_to(@target)
      |> Break.unconcious()
    end
  end
end
