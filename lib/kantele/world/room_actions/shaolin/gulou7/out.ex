defmodule Kantele.World.RoomActions.Shaolin.Gulou7.Out do
  @moduledoc """
  `d/shaolin/gulou7.c` 的 `do_out`（`out` 动词，从鼓楼七层窗台跃下）。

  `600 / int`、`500 / int` 计算精/气代价，`start_busy(5)` 在起跳前
  （与 `zhonglou7` 位于落地后的顺序相反），其余判定与
  `Kantele.World.RoomActions.Shaolin.TowerJump` 共享。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Shaolin.TowerJump

  @impl true
  def run(conn, %{room_id: room_id}) do
    TowerJump.run(conn, %{
      room_id: room_id,
      dest: "shaolin:gulou",
      divisor: :int,
      busy_before: true
    })
  end
end
