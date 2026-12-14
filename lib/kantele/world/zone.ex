defmodule Kantele.World.Zone do
  @moduledoc """
  Callbacks for a Kalevala zone
  """

  # A1 area 子系统：zone 内定义的坐标地图（Kantele.World.Area）。
  # 默认 [] 保证既有区零行为变化。
  #
  # virtual_mazes：LPC `inherit VRM` 虚拟迷宫（`Kantele.World.VirtualMaze`）。
  # 与 areas 不同，它**不是** `zone.rooms` 的成员 —— 迷宫房间按需启动，
  # 这里只存迷宫定义（生成好的坐标网格 + 出入口参数）。
  defstruct [
    :id,
    :mini_map,
    :name,
    :seed?,
    characters: [],
    rooms: [],
    items: [],
    areas: [],
    virtual_mazes: []
  ]

  @behaviour Kalevala.World.Zone

  @impl true
  def init(zone), do: zone
end
