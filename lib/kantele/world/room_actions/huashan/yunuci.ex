defmodule Kantele.World.RoomActions.Huashan.Yunuci do
  @moduledoc """
  玉女祠 `jump cliff`（`#64`：`d/huashan/yunuci.c::do_jump`）。

  `dex < 30` 摔落并昏厥（播惨叫 + 到达摔落文案），否则飘然落至 `huashan:kuihua_2`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:yunuci"
  @target "huashan:kuihua_2"

  @impl true
  def run(conn, %{verb: "do_jump", trailing: arg, room_id: @room_id}) do
    if String.trim(to_string(arg || "")) != "cliff" do
      Common.render(conn, "你打算往哪里跳？\n")
    else
      character = Common.current(conn)

      conn
      |> Common.vision(@room_id, "$N深吸了一口气，飞身向山崖跳去。\n")
      |> then(fn conn ->
        if Common.dex(character) < 30 do
          conn
          |> Common.vision(@room_id, "结果$N惨叫了一声，跌下了山崖。\n")
          |> Helpers.move_to(@target)
          |> Common.vision(@target, "只听$N一声惨叫，从上面的山峰上重重的摔了下来。\n")
          |> Break.unconcious()
        else
          conn
          |> Common.vision(@room_id, "只见$N身法矫健，轻轻一纵，飘然落至崖底。\n")
          |> Helpers.move_to(@target)
          |> Common.vision(@target, "只见$N从上面的山峰轻轻的落了下来。\n")
        end
      end)
    end
  end

  def run(_conn, _params), do: :not_handled
end
