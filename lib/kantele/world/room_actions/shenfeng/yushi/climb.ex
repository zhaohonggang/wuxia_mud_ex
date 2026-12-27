defmodule Kantele.World.RoomActions.Shenfeng.Yushi.Climb do
  @moduledoc """
  `d/shenfeng/yushi.c` 的 `do_climb`（`add_action("do_climb", "climb")`）。

  `climb bed`：置玩家 `marks/爬1`（同房 `do_move table` 的前置标记，读完即删）。
  LPC 原文：

      if (! arg || arg != "bed") return notify_fail("你要爬上那里？\\n");
      if (this_player()->query_temp("marks/爬1"))
          return notify_fail("你已经在玉床上了。\\n");
      message_vision("$N一溜身，爬上了玉床。\\n", this_player());
      this_player()->set_temp("marks/爬1", 1);
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.MoveStone

  @mark_key "marks/爬1"
  @what "你要爬上那里？\n"
  @already "你已经在玉床上了。\n"
  @vision "$N一溜身，爬上了玉床。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    cond do
      String.trim(arg || "") != "bed" ->
        Helpers.render_to_player(conn, @what)

      truthy?(MoveStone.temp(conn, @mark_key)) ->
        Helpers.render_to_player(conn, @already)

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, @vision)
        |> MoveStone.put_temp(@mark_key, 1)
    end
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
