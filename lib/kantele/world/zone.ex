defmodule Kantele.World.Zone do
  @moduledoc """
  Callbacks for a Kalevala zone
  """

  # A1 area 子系统：zone 内定义的坐标地图（Kantele.World.Area）。
  # 默认 [] 保证既有区零行为变化。
  defstruct [:id, :mini_map, :name, :seed?, characters: [], rooms: [], items: [], areas: []]

  @behaviour Kalevala.World.Zone

  @impl true
  def init(zone), do: zone
end
