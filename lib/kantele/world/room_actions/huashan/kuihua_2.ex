defmodule Kantele.World.RoomActions.Huashan.Kuihua2 do
  @moduledoc """
  玉女祠下山崖 `climb`（`#64`：`d/huashan/kuihua_2.c::do_climb`）。

  `dodge > 100` 爬上 `huashan:kuihua_1` 并播到达文案，否则跌下昏厥。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:kuihua_2"

  @impl true
  def run(conn, %{verb: "do_climb", room_id: @room_id}) do
    character = Common.current(conn)

    conn
    |> Common.vision(@room_id, "$N深吸了一口气，慢慢沿着山壁向上爬。\n")
    |> then(fn conn ->
      if Common.skill(character, "dodge") > 100 do
        conn
        |> Common.vision(@room_id, "$N爬了半天，手肘膝盖都被坚石割得鲜血淋漓，终于爬上了上面的山崖。\n")
        |> Helpers.move_to("huashan:kuihua_1")
        |> Common.vision("huashan:kuihua_1", "$N从下面的山崖爬了上来。\n")
      else
        conn
        |> Common.vision(@room_id, "$N爬了一会，一个不留神，跌了下去。\n")
        |> Break.unconcious()
      end
    end)
  end

  def run(_conn, _params), do: :not_handled
end
