defmodule Kantele.World.Area do
  @moduledoc """
  坐标区域（LPC `inherit AREA` 的一张坐标地图）。

  对应 LPC：
  - `mudcore/inherit/area/area.c`（is_area / set_loads / reset / setup）
  - `mudcore/inherit/area/map.c`（check_scope / move_in / move_out / query_inventory /
    set_area_exit / set_area_detail / query_area_detail）
  - `mudcore/system/kernel/simul_efun/area.c`（area_move / area_move_side / area_environment）

  A1 范围（数据基础）：Area 结构 + 纯网格函数（坐标校验、格内对象增删、loads、detail、area_exit）
  + 入口传送门。移动/广播/present 重写属于 A2–A4，不在本批次。

  ## 与 Room.x/y/z 的区别
  Room 的 x/y/z 是房间在世界地图上的**展示坐标**（UCL `rooms "x" { x = 1 y = 3 }`）；
  Area 的坐标是**单对象内部网格格**（一张 100×100 的地图是一个对象，玩家站在某格）。
  两者概念不同，不可复用。

  ## 格数据结构（对齐 LPC `area[y][x]` mapping）
  `%Area.cell{objects: [对象 id], loads: %{文件 => 数量}, detail: %{标题 => 正文}, area_exit: nil | %{...}}`
  """

  defstruct [
    :id,
    :name,
    :x_size,
    :y_size,
    :no_fight,
    # %{{x, y} => %__MODULE__.Cell{}}
    cells: %{},
    # 入口传送门：%{room_id, exit_name, area_id, x_axis, y_axis}
    portals: []
  ]

  defmodule Cell do
    @moduledoc "LPC `area[y][x]` 的一格，字段对齐 map.c 的 mapping 键。"
    defstruct objects: [], loads: %{}, detail: %{}, area_exit: nil
  end

  @doc "构造一张空地图（按 x_size×y_size 初始化所有格）。"
  def new(opts) when is_list(opts), do: new(Map.new(opts))

  def new(opts) when is_map(opts) do
    x_size = Map.get(opts, :x_size, 0)
    y_size = Map.get(opts, :y_size, 0)

    cells =
      for y <- 0..(y_size - 1), x <- 0..(x_size - 1), into: %{} do
        {{x, y}, %Cell{}}
      end

    %__MODULE__{
      id: Map.get(opts, :id),
      name: Map.get(opts, :name),
      x_size: x_size,
      y_size: y_size,
      no_fight: Map.get(opts, :no_fight, false),
      cells: cells,
      portals: Map.get(opts, :portals, [])
    }
  end

  @doc "LPC `check_scope(x, y)`：坐标是否在地图范围内。"
  def check_scope(%__MODULE__{x_size: xs, y_size: ys}, x, y)
      when is_integer(x) and is_integer(y) do
    x >= 0 and y >= 0 and x < xs and y < ys
  end

  def check_scope(_area, _x, _y), do: false

  @doc "LPC `query_inventory(x, y)`：该格的对象 id 列表（越界返回 []）。"
  def query_inventory(%__MODULE__{} = area, x, y) do
    case cell(area, x, y) do
      %Cell{objects: objects} -> objects
      nil -> []
    end
  end

  @doc "LPC `query_loaded(x, y)`：该格的 loads 映射。"
  def query_loads(%__MODULE__{} = area, x, y) do
    case cell(area, x, y) do
      %Cell{loads: loads} -> loads
      nil -> %{}
    end
  end

  @doc "LPC `set_loads(x, y, filename, amount)`：设置某格要载入的对象档与数量。"
  def set_loads(%__MODULE__{} = area, x, y, filename, amount)
      when amount > 0 do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      {:ok, put_in(area.cells[{x, y}], %{c | loads: Map.put(c.loads, filename, amount)})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  def set_loads(_area, _x, _y, _filename, _amount), do: {:error, :invalid}

  @doc "LPC `move_in(x, y, ob)`：把对象 id 加入该格（已在格中则幂等返回）。"
  def move_in(%__MODULE__{} = area, x, y, object_id) do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      objects = if object_id in c.objects, do: c.objects, else: [object_id | c.objects]
      {:ok, put_in(area.cells[{x, y}], %{c | objects: objects})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  @doc "LPC `move_out(x, y, ob)`：把对象 id 从该格移出（不在格中则幂等返回）。"
  def move_out(%__MODULE__{} = area, x, y, object_id) do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      {:ok, put_in(area.cells[{x, y}], %{c | objects: List.delete(c.objects, object_id)})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  @doc "LPC `set_area_detail(x, y, title, detail)`：设置某格的描述。"
  def set_detail(%__MODULE__{} = area, x, y, title, detail) do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      {:ok, put_in(area.cells[{x, y}], %{c | detail: Map.put(c.detail, title, detail)})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  @doc "LPC `query_area_detail(x, y)`：取某格描述映射。"
  def query_detail(%__MODULE__{} = area, x, y) do
    case cell(area, x, y) do
      %Cell{detail: detail} -> detail
      nil -> %{}
    end
  end

  @doc "LPC `set_area_exit(x, y, filename, exit_x, exit_y)`：设置格内到另一格的传送门。"
  def set_area_exit(%__MODULE__{} = area, x, y, filename, exit_x, exit_y) do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      exit = %{filename: filename, x_axis: exit_x, y_axis: exit_y}
      {:ok, put_in(area.cells[{x, y}], %{c | area_exit: exit})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  @doc "LPC `query_exits(x, y)` 的 area_exit 部分：格的传送门。"
  def query_area_exit(%__MODULE__{} = area, x, y) do
    case cell(area, x, y) do
      %Cell{area_exit: exit} -> exit
      nil -> nil
    end
  end

  @doc "LPC `area_environment(ob1, ob2)`：两对象是否同地图同格。"
  def area_environment(%__MODULE__{} = area, {x1, y1}, {x2, y2}) do
    check_scope(area, x1, y1) and check_scope(area, x2, y2) and x1 == x2 and y1 == y2
  end

  @doc "按 room_id + exit_name 找入口传送门（A5 命令入口用）。"
  def portal(%__MODULE__{} = area, room_id, exit_name) do
    Enum.find(area.portals, fn p ->
      Map.get(p, :room_id) == room_id and Map.get(p, :exit_name) == exit_name
    end)
  end

  defp cell(%__MODULE__{} = area, x, y), do: Map.get(area.cells, {x, y})
end
