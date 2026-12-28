defmodule Kantele.World.RoomActions.Huashan.Ziqitai do
  @moduledoc """
  紫气台 `climb teng`（`#64`：`d/huashan/ziqitai.c::do_climb`）。

  拉紫藤爬下至 `jinshe:shanbi`，广播到达文案并 `start_busy(2)`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:ziqitai"
  @target "jinshe:shanbi"

  @impl true
  def run(conn, %{verb: "do_climb", trailing: arg, room_id: @room_id}) do
    cond do
      String.trim(to_string(arg || "")) != "teng" ->
        :not_handled

      Common.busy?(Common.current(conn)) ->
        Common.render(conn, "你的动作还没有完成，不能移动。\n")

      true ->
        conn
        |> Common.vision(@room_id, "$N拉着紫藤，慢慢的爬了下去。\n")
        |> Helpers.move_to(@target)
        |> Common.vision(@target, "$N顺着紫藤从上面的紫气台爬了下来。\n")
        |> Common.start_busy(2)
    end
  end

  def run(_conn, _params), do: :not_handled
end
