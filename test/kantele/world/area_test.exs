defmodule Kantele.World.AreaTest do
  @moduledoc """
  A1 area 子系统：Area 纯网格函数 + loader 数据落位。

  对齐 LPC `mudcore/inherit/area/{area,map}.c` 与 `world/area/*.c`：
  - check_scope / move_in / move_out / query_inventory（map.c）
  - set_loads / set_area_detail / area_environment（area.c + area.c simul_efun）
  - 三张真实地图尺寸 + city:mudren 入口传送门数据落位
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Area

  describe "构造与坐标校验（check_scope）" do
    test "按尺寸初始化所有格" do
      area = Area.new(id: "city:world", name: "华夏地图", x_size: 3, y_size: 2)
      assert map_size(area.cells) == 6
      assert Area.check_scope(area, 0, 0)
      assert Area.check_scope(area, 2, 1)
      refute Area.check_scope(area, 3, 0)
      refute Area.check_scope(area, 0, 2)
      refute Area.check_scope(area, -1, 0)
    end

    test "非整数坐标一律越界" do
      area = Area.new(id: "x", x_size: 10, y_size: 10)
      refute Area.check_scope(area, "1", 2)
      refute Area.check_scope(area, nil, 0)
    end
  end

  describe "格内对象增删（move_in/move_out/query_inventory）" do
    test "move_in 加入对象，重复加入幂等" do
      area = Area.new(id: "x", x_size: 5, y_size: 5)
      {:ok, area} = Area.move_in(area, 1, 2, "player:1")
      {:ok, area} = Area.move_in(area, 1, 2, "player:1")
      assert Area.query_inventory(area, 1, 2) == ["player:1"]
      assert Area.query_inventory(area, 2, 1) == []
    end

    test "move_out 移出对象，重复移出幂等" do
      area = Area.new(id: "x", x_size: 5, y_size: 5)
      {:ok, area} = Area.move_in(area, 1, 2, "player:1")
      {:ok, area} = Area.move_out(area, 1, 2, "player:1")
      {:ok, area} = Area.move_out(area, 1, 2, "player:1")
      assert Area.query_inventory(area, 1, 2) == []
    end

    test "越界增删返回 error，不改动地图" do
      area = Area.new(id: "x", x_size: 2, y_size: 2)
      assert Area.move_in(area, 5, 5, "p") == {:error, :out_of_scope}
      assert Area.move_out(area, -1, 0, "p") == {:error, :out_of_scope}
    end
  end

  describe "loads / detail / area_exit" do
    test "set_loads 设置格载入对象档与数量" do
      area = Area.new(id: "x", x_size: 2, y_size: 2)
      {:ok, area} = Area.set_loads(area, 0, 0, "/world/npc/a", 3)
      assert Area.query_loads(area, 0, 0) == %{"/world/npc/a" => 3}
      assert Area.set_loads(area, 0, 0, "a", 0) == {:error, :invalid}
      assert Area.set_loads(area, 9, 9, "a", 1) == {:error, :out_of_scope}
    end

    test "set_detail 与 query_detail" do
      area = Area.new(id: "x", x_size: 2, y_size: 2)
      {:ok, area} = Area.set_detail(area, 1, 1, "城门", "高大的城门。")
      assert Area.query_detail(area, 1, 1) == %{"城门" => "高大的城门。"}
    end

    test "set_area_exit 设置格传送门" do
      area = Area.new(id: "x", x_size: 2, y_size: 2)
      {:ok, area} = Area.set_area_exit(area, 0, 0, "/world/area/wild.c", 10, 20)

      assert Area.query_area_exit(area, 0, 0) == %{
               filename: "/world/area/wild.c",
               x_axis: 10,
               y_axis: 20
             }

      assert Area.query_area_exit(area, 1, 1) == nil
    end
  end

  describe "area_environment（area.c simul_efun）" do
    test "同地图同格为真，异格/越界为假" do
      area = Area.new(id: "x", x_size: 3, y_size: 3)
      assert Area.area_environment(area, {1, 1}, {1, 1})
      refute Area.area_environment(area, {1, 1}, {1, 2})
      refute Area.area_environment(area, {1, 1}, {9, 9})
    end
  end

  describe "portal（A5 入口数据）" do
    test "按 room_id + exit_name 查入口传送门" do
      portal = %{room_id: "city:mudren", exit_name: "enter", x_axis: 75, y_axis: 69}
      area = Area.new(id: "city:world", x_size: 100, y_size: 100, portals: [portal])
      assert Area.portal(area, "city:mudren", "enter") == portal
      assert Area.portal(area, "city:mudren", "out") == nil
    end
  end

  describe "loader 数据落位（city.ucl areas 块）" do
    test "三张真实地图从 UCL 加载，尺寸/格数/no_fight 逐字" do
      world = Kantele.World.Loader.load()
      assert length(world.areas) == 3

      by_id = Map.new(world.areas, &{&1.id, &1})

      world_area = Map.fetch!(by_id, "city:world")
      assert world_area.name == "华夏地图"
      assert {world_area.x_size, world_area.y_size} == {100, 100}
      assert map_size(world_area.cells) == 10_000
      assert world_area.no_fight == true

      town = Map.fetch!(by_id, "city:town")
      assert {town.name, town.x_size, town.y_size} == {"夜色镇", 39, 29}
      assert map_size(town.cells) == 1_131

      wild = Map.fetch!(by_id, "city:wild")
      assert {wild.name, wild.x_size, wild.y_size} == {"艾尔文森林", 100, 100}
    end

    test "city:mudren 的 enter 入口传送门数据落位（LPC x=75 y=69）" do
      world = Kantele.World.Loader.load()
      world_area = Enum.find(world.areas, &(&1.id == "city:world"))
      assert %{} = portal = Area.portal(world_area, "city:mudren", "enter")
      assert portal.x_axis == 75
      assert portal.y_axis == 69
    end
  end
end
