defmodule Kantele.World.RoomActions.Shenfeng.Feicui2.Climb do
  @moduledoc """
  `d/shenfeng/feicui2.c` 的 `do_climb`（`add_action("do_climb", "climb")`）。

  `climb rattan`：旧房广播（排除行动者）「只见<name>顺着青藤爬了上去。」→
  移到 `shenfeng:feicui1` → 新房广播「\\n$N顺着青藤水淋淋地爬了上来。\\n\\n」。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @dest_room "shenfeng:feicui1"
  @what "你要爬什么？\n"
  @leave_tail "顺着青藤爬了上去。\n"
  @arrive_vision "\n$N顺着青藤水淋淋地爬了上来。\n\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg || "") != "rattan" do
      Helpers.render_to_player(conn, @what)
    else
      name = current(conn).name

      conn
      |> Helpers.broadcast_vision(room_id, "只见" <> name <> @leave_tail, exclude_actor: true)
      |> Helpers.move_to(@dest_room)
      |> Helpers.broadcast_vision(@dest_room, @arrive_vision)
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
