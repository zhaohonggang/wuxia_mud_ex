defmodule Kantele.World.RoomActions.Shaolin.Zhonglou7.Out do
  @moduledoc """
  `d/shaolin/zhonglou7.c` 的 `do_out`（`out` 动词，从钟楼七层窗台跃下）。

  `600 / dex`、`500 / dex` 计算精/气代价，`start_busy(5)` 在落地后；
  其余判定与 `Kantele.World.RoomActions.Shaolin.TowerJump` 共享。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Shaolin.TowerJump

  @impl true
  def run(conn, %{room_id: room_id}) do
    TowerJump.run(conn, %{
      room_id: room_id,
      dest: "shaolin:zhonglou",
      divisor: :dex,
      busy_before: false
    })
  end
end
