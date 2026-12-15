defmodule Kantele.World.MapDataTest do
  use ExUnit.Case, async: true

  alias Kantele.World.MapData

  describe "MAP_D 静态数据" do
    test "地点短名与 been_known" do
      assert MapData.query_map_short("city") == "扬州"
      assert MapData.query_map_short("__unknown__") == "不详地点"
      assert MapData.been_known("city")
      refute MapData.been_known("__unknown__")
      assert "hengyang" in MapData.query_all_map_zone()

      assert length(MapData.query_all_map_zone()) ==
               length(Enum.uniq(MapData.query_all_map_zone()))
    end

    test "中文短名反查 zone" do
      assert MapData.zone_by_short("扬州") == "city"
      assert MapData.zone_by_short("衡山") == "hengyang"
      assert MapData.zone_by_short("不存在") == nil
    end

    test "交通与连接信息" do
      assert MapData.query_trans_info("beijing") == %{name: "北京", room: "/d/beijing/majiu"}
      assert MapData.query_trans_info("__none__") == nil
      assert is_map(MapData.query_trans_info())
      assert length(MapData.query_connect_info()) == 71
      assert {"beijing", "guanwai", 300} in MapData.query_connect_info()
    end
  end

  describe "颜色链与 get_map_line/3" do
    test "color_filter 去掉 LPC 颜色宏，保留正文" do
      assert MapData.color_filter("$HIY$【扬州城图】$NOR$\n") == "【扬州城图】\n"
    end

    test "@X 控制码不占可见宽度" do
      assert MapData.get_map_line("@B123@E", 0, 1) == "@B1"
      assert MapData.get_map_line("@B123@E", 1, 2) == "23"
      assert MapData.get_map_line("@B123@E", 1, -1) == "23@E"
      assert MapData.get_map_line("abc", 0, 0) == ""
    end
  end

  describe "mark_map/2" do
    test "横向匹配插入 @R/@N" do
      assert MapData.mark_map("AAA\nABC\n", "BC") == "AAA\nA@RBC@N\n\n"
    end

    test "纵向匹配插入 @R/@N" do
      assert MapData.mark_map("A-\nB-\n", "AB") == "@RA@N-\n@RB@N-\n\n"
    end

    test "失败时清除临时标记" do
      result = MapData.mark_map("AB\nCD\n", "AX")
      refute String.contains?(result, "@B")
      refute String.contains?(result, "@E")
      refute String.contains?(result, "@R")
    end
  end

  describe "地图正文与房间元数据" do
    test "query_maps 读取并去色" do
      result = MapData.query_maps("city", map_to: %{"city" => ["map_yz"]})
      assert String.contains?(result, "【扬州城图】")
      refute String.contains?(result, "$HIY$")
    end

    test "多地图按序拼接，缺文件逐条提示" do
      text = MapData.query_maps("fake", map_to: %{"fake" => ["map_yz", "__missing__"]})
      assert String.contains?(text, "【扬州城图】")
      assert String.contains?(text, "无法读取地图__missing__。\n")
    end

    test "未映射 zone 返回未有详细地图" do
      assert MapData.query_maps("__none__") == "未有详细地图。\n"
    end

    test "recall 坐标表：已知区域返回 (x, y)" do
      assert MapData.query_recall_coord("changan") == {59, 63}
      assert MapData.query_recall_coord("shaolin") == {66, 66}
      assert MapData.query_recall_coord("xiyu") == {21, 36}
      assert MapData.query_recall_coord("beijing") == {69, 47}
    end

    test "recall 坐标表：未知区域返回 nil" do
      assert MapData.query_recall_coord("__unknown__") == nil
    end

    test "marked_map 用房间短名标记并转成 HIC/NOR" do
      room = %{id: "city:beimen", attrs: %{"short" => "北门"}}

      result =
        MapData.marked_map(room,
          outdoors: %{"city:beimen" => "city"},
          map_to: %{"city" => ["map_yz"]}
        )

      assert String.contains?(result, ~s({color foreground="cyan"}北门{/color}))
    end

    test "marked_map 边界文案" do
      assert MapData.marked_map(nil) == "这里无法获得地图。\n"
      assert MapData.marked_map(%{id: "x:y"}) == "必须在室外察看所处的具体位置。\n"

      assert MapData.marked_map(%{id: "x:y", attrs: %{"short" => "x"}},
               outdoors: %{"x:y" => "__unknown__"}
             ) == "未有详细地图。\n"
    end

    test "outdoors/no_map 从 LPC 房间数据回填" do
      assert MapData.room_outdoors("xiyu:nanjiang") == "xiyu"
      assert MapData.no_map(%{id: "xiyu:shamo"}) == "这里的地形令人困惑，你无从下手绘制地图。\n"
      assert MapData.no_map(%{id: "city:beimen"}) == nil
    end
  end
end
