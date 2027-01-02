# A3/A4 共用的按格房间助手。定义在使用方之前，避免异步测试调度时远端调用
# 落到尚未加载的模块上（随机 seed 下曾偶发 UndefinedFunctionError）。
defmodule A3Helpers do
  @moduledoc false

  def register_cell(area_id, x, y) do
    room_id = Kantele.World.Area.room_id(area_id, x, y)

    :ok =
      Kantele.Communication.register("rooms:#{room_id}", Kantele.RoomChannel, room_id: room_id)

    room_id
  end

  def subscribe_cell(area_id, x, y) do
    room_id = register_cell(area_id, x, y)
    options = [character: %Kalevala.Character{id: "player:a4", room_id: room_id}]
    :ok = Kantele.Communication.subscribe("rooms:#{room_id}", options)

    ExUnit.Callbacks.on_exit(fn ->
      Kantele.Communication.unsubscribe("rooms:#{room_id}", options)
    end)

    room_id
  end

  def spawn_cell_listener(parent, room_id, tag) do
    spawn_link(fn ->
      options = [character: %Kalevala.Character{id: "player:a4-listener", room_id: room_id}]
      :ok = Kantele.Communication.subscribe("rooms:#{room_id}", options)

      send(parent, {tag, :ready})
      loop(parent, tag)
    end)
  end

  defp loop(parent, tag) do
    receive do
      {:room_message, text} ->
        send(parent, {tag, {:got, text}})
        loop(parent, tag)

      {:stop_cell_listener, ^tag} ->
        :ok
    after
      1_000 ->
        send(parent, {tag, :silent})
        loop(parent, tag)
    end
  end
end

defmodule Kantele.World.AreaTest do
  @moduledoc """
  area 子系统：A1 数据落位 + A2 坐标移动 + A3 按格广播 + A4 消费点接线。
  
  对齐 LPC `mudcore/inherit/area/{area,map}.c` 与 `world/area/*.c`：
  - check_scope / move_in / move_out / query_inventory（map.c）
  - set_loads / set_area_detail / area_environment（area.c + area.c simul_efun）
  - 三张真实地图尺寸 + city:mudren 入口传送门数据落位
  """
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.World.Area
  alias Kantele.World.AreaPattern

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
      # 与 sa save 测试隔离：该测试会写 data/area_data/*.ucl，loader 只应读
      # 本用例自己的空 overlay 目录，避免随机 seed 下用例顺序影响断言。
      overlay_dir =
        Path.join(System.tmp_dir!(), "area_loader_#{System.unique_integer([:positive])}")

      File.mkdir_p!(overlay_dir)
      on_exit(fn -> File.rm_rf(overlay_dir) end)

      world = Kantele.World.Loader.load(%{area_data_path: overlay_dir})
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
      world = Kantele.World.TestWorld.load()
      world_area = Enum.find(world.areas, &(&1.id == "city:world"))
      assert %{} = portal = Area.portal(world_area, "city:mudren", "enter")
      assert portal.x_axis == 75
      assert portal.y_axis == 69
    end

    @tag :world_data
    test "city:mudren 恢复 enter 出口，终点是华夏地图 (75,69) 格 room" do
      world = Kantele.World.TestWorld.load()
      room = Enum.find(world.rooms, &(&1.id == "city:mudren"))

      exit = Enum.find(room.exits, &(&1.exit_name == "enter"))
      assert %Kalevala.World.Exit{} = exit
      assert exit.start_room_id == "city:mudren"
      assert exit.end_room_id == "area:city:world:75:69"
    end
  end

  describe "A2 坐标房间与方向移动" do
    test "room_id / parse_room_id 支持含冒号的 area id" do
      assert Area.room_id("city:world", 75, 69) == "area:city:world:75:69"
      assert Area.parse_room_id("area:city:world:75:69") == {:ok, "city:world", 75, 69}
      assert Area.parse_room_id("area:city:town:0:0") == {:ok, "city:town", 0, 0}
      assert Area.parse_room_id("city:mudren") == :error
      assert Area.room_id?("area:city:world:1:2")
      refute Area.room_id?("city:mudren")
    end

    test "exits 只给地图范围内的八向；move_coords 越界失败" do
      area = Area.new(id: "city:world", x_size: 3, y_size: 3)

      center = Area.exits(area, 1, 1)
      assert length(center) == 8

      assert Enum.map(center, & &1.exit_name) |> Enum.sort() ==
               [
                 "east",
                 "north",
                 "northeast",
                 "northwest",
                 "south",
                 "southeast",
                 "southwest",
                 "west"
               ]

      assert Enum.map(Area.exits(area, 0, 0), & &1.exit_name) |> Enum.sort() == [
               "east",
               "south",
               "southeast"
             ]

      assert Area.move_coords(area, 1, 1, "north") == {:ok, 1, 0}
      assert Area.move_coords(area, 0, 0, "north") == {:error, :out_of_scope}
      assert Area.move_coords(area, 0, 0, "jump") == {:error, :bad_direction}
    end

    test "virtual_room 是普通 Room，x/y/z 为 nil 且继承 no_fight" do
      area = Area.new(id: "city:world", name: "华夏地图", x_size: 3, y_size: 3, no_fight: true)

      room = Area.virtual_room(area, 1, 1)
      assert %Kantele.World.Room{} = room
      assert room.id == "area:city:world:1:1"
      assert room.zone_id == "city"
      assert room.name == "华夏地图（1, 1）"
      assert {room.x, room.y, room.z} == {nil, nil, nil}
      assert room.flags == ["no_fight"]
      assert length(room.exits) == 8
    end
  end

  describe "A2 area_info 四字段落盘语义" do
    defp player(room_id \\ "city:mudren") do
      %Kalevala.Character{
        id: "player:1",
        name: "测试玩家",
        room_id: room_id,
        meta: %Kantele.Character.PlayerMeta{env: %{}}
      }
    end

    test "进入 area 写四字段，普通房间之间移动保持不变，离开 area 删除" do
      p = player()
      assert Area.area_info(p) == nil

      p = Area.sync_area_info(p, "city:mudren", "area:city:world:75:69")

      assert Area.area_info(p) == %{
               area_id: "city:world",
               x_axis: 75,
               y_axis: 69,
               x_axis_old: 75,
               y_axis_old: 69
             }

      p = Area.sync_area_info(p, "city:mudren", "city:zuixianlou")
      assert Area.area_info(p).x_axis == 75

      p = Area.sync_area_info(p, "area:city:world:75:69", "city:mudren")
      assert Area.area_info(p) == nil
    end

    test "area 内换格同步 old 坐标" do
      p = player("area:city:world:75:69")
      p = Area.sync_area_info(p, "area:city:world:75:69", "area:city:world:74:69")

      info = Area.area_info(p)
      assert {info.x_axis, info.y_axis} == {74, 69}
      assert {info.x_axis_old, info.y_axis_old} == {74, 69}
    end

    test "area_move_side 把目标放到参照者的同格" do
      target = player()
      reference = Area.put_area_info(player("area:city:town:5:7"), "city:town", 5, 7)

      assert {:ok, "area:city:town:5:7", moved} = Area.area_move_side(target, reference)
      assert Area.area_info(moved).area_id == "city:town"
      assert {Area.area_info(moved).x_axis, Area.area_info(moved).y_axis} == {5, 7}
    end

    test "area_info 在 Meta.trim 后仍保留（房间侧能按格找人）" do
      p = player()
      p = Area.sync_area_info(p, "city:mudren", "area:city:world:75:69")
      trimmed = Kalevala.Meta.trim(p.meta)

      assert Area.area_info(trimmed) != nil
      assert Area.area_info(trimmed).x_axis == 75
    end
  end

  describe "A2 city:mudren valid_leave 门" do
    @handler Kalevala.World.Room.Callbacks.Kantele.World.Room

    test "NPC 不能 enter，玩家放行" do
      world = Kantele.World.TestWorld.load()
      room = Enum.find(world.rooms, &(&1.id == "city:mudren"))
      exit = Enum.find(room.exits, &(&1.exit_name == "enter"))
      ctx = %Kalevala.World.Room.Context{data: room}

      request = fn mover ->
        event = %Kalevala.Event{
          topic: Kalevala.Event.Movement.Request,
          from_pid: self(),
          data: %Kalevala.Event.Movement.Request{character: mover, exit_name: "enter"}
        }

        @handler.movement_request(room, ctx, event, exit)
      end

      npc = %{id: "clone_lib:mudren_mm", pid: self(), meta: %{}}
      assert {:abort, _event, {:guarder_denied, msg}} = request.(npc)
      assert msg =~ "奇异的力场"

      player = %Kalevala.Character{
        id: "player:1",
        pid: self(),
        room_id: "city:mudren",
        meta: %Kantele.Character.PlayerMeta{env: %{}}
      }

      assert {:proceed, _event, ^exit} = request.(player)
    end
  end

  describe "A3 tell_area 按格广播" do
    defp register_cell(area_id, x, y) do
      room_id = Area.room_id(area_id, x, y)

      :ok =
        Kantele.Communication.register("rooms:#{room_id}", Kantele.RoomChannel, room_id: room_id)

      room_id
    end

    defp subscribe_cell(area_id, x, y) do
      room_id = register_cell(area_id, x, y)
      options = [character: %Kalevala.Character{id: "player:a3", room_id: room_id}]

      :ok = Kantele.Communication.subscribe("rooms:#{room_id}", options)
      on_exit(fn -> Kantele.Communication.unsubscribe("rooms:#{room_id}", options) end)
      room_id
    end

    defp spawn_cell_listener(parent, room_id, tag) do
      spawn_link(fn ->
        options = [character: %Kalevala.Character{id: "player:a3-listener", room_id: room_id}]
        :ok = Kantele.Communication.subscribe("rooms:#{room_id}", options)

        send(parent, {tag, :ready})
        cell_listener_loop(parent, tag)
      end)
    end

    defp cell_listener_loop(parent, tag) do
      receive do
        {:room_message, text} ->
          send(parent, {tag, {:got, text}})
          cell_listener_loop(parent, tag)

        {:stop_cell_listener, ^tag} ->
          :ok
      after
        1_000 ->
          send(parent, {tag, :silent})
          cell_listener_loop(parent, tag)
      end
    end

    test "只发给目标格 occupants，不串到相邻格" do
      area_id = "a3-cell-#{System.unique_integer([:positive])}"
      subscribe_cell(area_id, 1, 1)
      neighbor_room_id = register_cell(area_id, 1, 2)

      spawn_cell_listener(self(), neighbor_room_id, :neighbor)
      assert_receive {:neighbor, :ready}, 1_000

      assert :ok = Area.tell_area(area_id, 1, 1, "目标格消息")
      assert_receive {:room_message, "目标格消息"}, 1_000

      assert :ok = Area.tell_area(area_id, 1, 2, "邻格消息")
      assert_receive {:neighbor, {:got, "邻格消息"}}, 1_000
      refute_receive {:room_message, "邻格消息"}, 100
    end

    test "exclude 接受 pid 或角色结构，发送者自己收不到但同格他人收得到" do
      area_id = "a3-exclude-#{System.unique_integer([:positive])}"
      room_id = subscribe_cell(area_id, 3, 4)

      spawn_cell_listener(self(), room_id, :other)
      assert_receive {:other, :ready}, 1_000

      assert :ok = Area.tell_area(area_id, 3, 4, "排除 pid", self())
      assert_receive {:other, {:got, "排除 pid"}}, 1_000
      refute_receive {:room_message, "排除 pid"}, 100

      character = %Kalevala.Character{id: "player:a3-self", pid: self(), room_id: room_id}

      assert :ok = Area.tell_area(area_id, 3, 4, "排除角色", [character])
      assert_receive {:other, {:got, "排除角色"}}, 1_000
      refute_receive {:room_message, "排除角色"}, 100
    end

    test "%Area{} 越界坐标不广播；角色 area_info 可定位当前格" do
      area = Area.new(id: "a3-scope", x_size: 2, y_size: 2)
      subscribe_cell(area.id, 0, 0)

      assert :ok = Area.tell_area(area, 9, 9, "越界消息")
      refute_receive {:room_message, "越界消息"}, 100

      player = %Kalevala.Character{
        id: "player:a3-info",
        room_id: "area:a3-scope:1:1",
        meta: %Kantele.Character.PlayerMeta{env: %{}}
      }

      player = Area.sync_area_info(player, "city:mudren", "area:a3-scope:1:1")
      subscribe_cell(area.id, 1, 1)

      assert :ok = Area.tell_area(player, "按角色坐标")
      assert_receive {:room_message, "按角色坐标"}, 1_000

      outside = %Kalevala.Character{
        id: "player:a3-out",
        meta: %Kantele.Character.PlayerMeta{env: %{}}
      }

      assert :ok = Area.tell_area(outside, "无坐标")
      refute_receive {:room_message, "无坐标"}, 100
    end
  end

  describe "A4 消费点接线" do
    test "格 detail 映射成 look <标题>（query_area_detail_arug）与 long 描述" do
      area = Area.new(id: "a4:detail", name: "测试地图", x_size: 3, y_size: 3, no_fight: true)

      {:ok, area} = Area.set_detail(area, 1, 1, "long", "这里是一条长街。\n")
      {:ok, area} = Area.set_detail(area, 1, 1, "城门", "高大的城门。")

      room = Area.virtual_room(area, 1, 1)

      assert room.description == "这里是一条长街。\n"
      assert Kantele.World.Room.item_desc_entry(room, "城门") == {:static, "高大的城门。"}
      assert Kantele.World.Room.item_desc_entry(room, "不存在") == nil
      assert room.flags == ["no_fight"]
      assert room.state["no_fight"] == true
      assert room.state["is_area"] == true
    end

    test "World.room_flags 对 area 格回退到 no_fight（普通房间仍优先）" do
      area = Area.new(id: "a4flags:world", x_size: 3, y_size: 3, no_fight: true)
      normal = %Kantele.World.Room{id: "a4flags:shop", flags: ["no_sleep_room"]}

      Kantele.World.ZoneCache.cache(%Kantele.World.Zone{
        id: "a4flags",
        rooms: [normal],
        areas: [area]
      })

      assert Kantele.World.room_flags("area:a4flags:world:1:1") == ["no_fight"]
      assert Kantele.World.room_flags("a4flags:shop") == ["no_sleep_room"]
      assert Kantele.World.room_flags("area:a4flags:world:9:9") == []
    end

    test "Room.flag?/get_state_by_id 对运行中的格 Room 读到 area no_fight" do
      area_id = "a4state-#{System.unique_integer([:positive])}"
      room_id = Area.room_id(area_id, 2, 2)

      sup = :"a4_room_sup_#{System.unique_integer([:positive])}"
      start_supervised!({DynamicSupervisor, name: sup, strategy: :one_for_one})

      room = %Kantele.World.Room{
        id: room_id,
        name: "测试格",
        description: "",
        exits: [],
        flags: ["no_fight"],
        state: %{"no_fight" => true, "is_area" => true}
      }

      {:ok, _pid} =
        Kalevala.World.start_room(room, [], %{
          supervisor_name: sup,
          callback_module: Kantele.World.Room
        })

      on_exit(fn -> :global.unregister_name({Kalevala.World.Room, room_id}) end)

      assert Kantele.World.Room.flag?(room_id, "no_fight")
      assert Kantele.World.Room.get_state_by_id(room_id, "no_fight") == true
    end

    test "赠礼落到 area 格只投该格（storyd area_move_side + tell_area 等价）" do
      area_id = "a4gift-#{System.unique_integer([:positive])}"
      room_id = A3Helpers.subscribe_cell(area_id, 4, 5)
      neighbor = A3Helpers.register_cell(area_id, 4, 6)

      # gift 的落物需要真实房间进程；格身份仍由 room_id 保证。
      sup = :"a4_gift_sup_#{System.unique_integer([:positive])}"
      start_supervised!({DynamicSupervisor, name: sup, strategy: :one_for_one})

      room = %Kantele.World.Room{
        id: room_id,
        name: "测试格",
        description: "",
        exits: [],
        flags: [],
        state: %{}
      }

      {:ok, _pid} =
        Kalevala.World.start_room(room, [], %{
          supervisor_name: sup,
          callback_module: Kantele.World.Room
        })

      on_exit(fn -> :global.unregister_name({Kalevala.World.Room, room_id}) end)

      A3Helpers.spawn_cell_listener(self(), neighbor, :neighbor)
      assert_receive {:neighbor, :ready}, 1_000

      assert :ok = Kantele.World.Story.Gift.drop_to_room(room_id, "gift/int2", "赠品到了")
      assert_receive {:room_message, "赠品到了"}, 1_000
      refute_receive {:neighbor, {:got, "赠品到了"}}, 100
    end
  end

  describe "A5 命令入口" do
    defp output_text(conn) do
      conn.output
      |> Enum.flat_map(fn
        %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
        _ -> []
      end)
      |> Enum.join("")
    end

    defp a5_player(room_id, wiz_level \\ 0) do
      %Kalevala.Character{
        id: "player:a5-#{System.unique_integer([:positive])}",
        name: "测试巫师",
        pid: self(),
        room_id: room_id,
        attributes: %{"wiz_level" => wiz_level},
        meta: %Kantele.Character.PlayerMeta{
          env: %{},
          vitals: Kantele.Character.Vitals.new(),
          stats: Kantele.Character.Stats.new(),
          combat: Kantele.Character.Combat.new()
        }
      }
    end

    defp seed_area(opts \\ []) do
      zone_id = "a5-#{System.unique_integer([:positive])}"

      area =
        Area.new(Keyword.merge([id: "#{zone_id}:map", name: "测试地图", x_size: 3, y_size: 3], opts))

      Kantele.World.ZoneCache.cache(%Kantele.World.Zone{id: zone_id, areas: [area]})
      {zone_id, area}
    end

    test "area 命令：区域内展示静态全图，普通房间提示不适用" do
      {_zone_id, area} = seed_area(map_ansi: "MAP\n")

      conn =
        Kantele.Character.AreaCommand.run(
          build_conn(a5_player("area:#{area.id}:1:1")),
          %{}
        )

      assert output_text(conn) == "MAP\n"

      conn = Kantele.Character.AreaCommand.run(build_conn(a5_player("city:mudren")), %{})
      assert output_text(conn) =~ "只適用在區域環境中"
    end

    test "area 命令：无静态地图档时按 LPC 提示" do
      {_zone_id, area} = seed_area()

      conn = Kantele.Character.AreaCommand.run(build_conn(a5_player("area:#{area.id}:0:0")), %{})

      assert output_text(conn) == "目前這個區域沒有地圖檔。\n"
    end

    test "sa 命令：权限门槛与格数据读写（detail / loads / area_exit / delete）" do
      {_zone_id, area} = seed_area()

      room_id = "area:#{area.id}:1:1"
      normal = a5_player(room_id, 1)
      wizard = a5_player(room_id, 3)

      conn = Kantele.Character.SaCommand.run(build_conn(normal), %{})
      assert output_text(conn) =~ "這指令只能在區域中使用"

      # world:* 地区按 LPC 要求 wiz_level >= 4；本地测试区无此限制。
      conn = Kantele.Character.SaCommand.run(build_conn(wizard), %{"arg" => "detail 大樹 這是一棵大樹。"})
      assert output_text(conn) =~ "設定細節描述成功"

      conn =
        Kantele.Character.SaCommand.run(build_conn(wizard), %{"arg" => "loads /world/npc/a 2"})

      assert output_text(conn) =~ "區域載入对象設定成功"

      conn =
        Kantele.Character.SaCommand.run(build_conn(wizard), %{
          "arg" => "area_exit /world/area/wild 5 6"
        })

      assert output_text(conn) =~ "區域形式出口設定成功"

      {:ok, updated, 1, 1} = Area.find_by_room_id(room_id)
      assert Area.query_detail(updated, 1, 1) == %{"大樹" => "這是一棵大樹。"}
      assert Area.query_loads(updated, 1, 1) == %{"/world/npc/a" => 2}

      assert Area.query_area_exit(updated, 1, 1) == %{
               filename: "/world/area/wild",
               x_axis: 5,
               y_axis: 6
             }

      conn = Kantele.Character.SaCommand.run(build_conn(wizard), %{"arg" => "loads delete"})
      assert output_text(conn) =~ "資料刪除"
      {:ok, updated, 1, 1} = Area.find_by_room_id(room_id)
      assert Area.query_loads(updated, 1, 1) == %{}
    end

    test "sa 命令：save 类操作落盘 overlay 与地图档" do
      {zone_id, area} = seed_area(name: "测试地图")
      wizard = a5_player("area:#{area.id}:1:1", 3)
      overlay = Kantele.World.AreaStore.path(zone_id)
      stem = area.id |> String.replace(":", "_")
      ansi = Path.join("data/area_map", stem <> ".ansi")
      html = Path.join("data/area_map", stem <> ".html")

      on_exit(fn ->
        Enum.each([overlay, ansi, html], fn path ->
          if File.exists?(path), do: File.rm!(path)
        end)
      end)

      conn = Kantele.Character.SaCommand.run(build_conn(wizard), %{"arg" => "save"})
      assert output_text(conn) =~ "區域儲存成功"
      assert File.exists?(overlay)
      assert File.read!(overlay) =~ "name_code = \"b64:"

      conn = Kantele.Character.SaCommand.run(build_conn(wizard), %{"arg" => "save_ansi"})
      assert output_text(conn) =~ "儲存ANSI檔成功"
      assert File.exists?(ansi)

      conn = Kantele.Character.SaCommand.run(build_conn(wizard), %{"arg" => "save_html"})
      assert output_text(conn) =~ "儲存HTML檔成功"
      assert File.exists?(html)

      conn = Kantele.Character.SaCommand.run(build_conn(wizard), %{"arg" => "pattern"})
      assert output_text(conn) =~ "boat_n_s1.c"
    end

    test "recall / summon 在 area 内按 LPC 文案拒绝" do
      {_zone_id, area} = seed_area()
      room_id = "area:#{area.id}:1:1"

      conn = Kantele.Character.RecallCommand.run(build_conn(a5_player(room_id)), %{})
      assert output_text(conn) == "你目前不能使用recall指令😅\n"

      conn =
        Kantele.Character.SummonCommand.run(
          build_conn(a5_player(room_id)),
          %{"item" => "ruyi"}
        )

      assert output_text(conn) == "这里暂不支持召唤。\n"
    end

    test "goto 接受 area 坐标 room_id（Teleport 负责启动目标格）" do
      {_zone_id, area} = seed_area()
      target = "area:#{area.id}:2:2"
      wizard = a5_player("city:mudren", 1)

      conn = Kantele.Character.GotoCommand.run(build_conn(wizard), %{"target" => target})

      refute output_text(conn) =~ "找不到目标地点"
      assert Enum.any?(conn.events, &(&1.topic == Kalevala.Event.Movement))
    end
  end

  describe "A6 Area Pattern（areapatternd.c）" do
    test "30 个 LPC pattern 全部转换，名称逐字保留" do
      assert AreaPattern.count() == 30
      assert Enum.at(AreaPattern.all(), 0)["file"] == "boat_n_s1"
      assert AreaPattern.name(0) == "小船 - 朝北"
      assert AreaPattern.get(30) == nil
      assert AreaPattern.list_text() =~ "/world/area_pattern/forest9_r_01.c"
    end

    test "固定 pattern 的 icon/block 与 LPC 源一致" do
      index = pattern_index("room9_s_01")
      style = AreaPattern.style(index, fn _ -> 0 end)

      assert Enum.at(style["icon"], 0) == ["╔=", "==", "=╗"]
      assert Enum.at(style["block"], 1) == [1, 0, 1]
      assert AreaPattern.info_text(index, fn _ -> 0 end) =~ "icon:\n"
    end

    test "getSample pattern 每格独立从 LPC 样本池取值" do
      index = pattern_index("green9_r_01")
      style = AreaPattern.style(index, fn _ -> 0 end)
      [[first | _] | _] = style["icon"]

      assert first == Enum.at(AreaPattern.get(index)["sample_pool"], 0)
      assert String.contains?(first, "〃") or first == "  "
    end

    test "getRandomColor pattern 整张图共用一次随机底色" do
      index = pattern_index("room9_s_r01")
      style = AreaPattern.style(index, fn _ -> 3 end)
      color = Enum.at(AreaPattern.get(index)["color_pool"], 3)

      assert Enum.at(style["icon"], 0) |> hd() |> String.starts_with?(color)
      assert Enum.at(style["icon"], 2) |> List.last() |> String.starts_with?(color)
    end

    test "sea pattern 按 LPC setup 权重生成 50x50 网格" do
      reef = pattern_index("sea2304_s_02")
      water = AreaPattern.style(reef, fn _ -> 99 end)
      rock = AreaPattern.style(reef, fn _ -> 15 end)
      fish = AreaPattern.style(reef, fn _ -> 0 end)

      assert length(water["icon"]) == 50
      assert length(water["icon"] |> hd()) == 50
      assert hd(water["icon"]) |> hd() |> String.contains?("  ")
      assert hd(rock["icon"]) |> hd() |> String.contains?("礁")
      assert hd(fish["gaffing"]) |> hd() == 1
    end

    test "mist pattern 保留 noChange 格，其余按权重随机" do
      index = pattern_index("mist900_s_01")
      pattern = AreaPattern.get(index)
      style = AreaPattern.style(index, fn _ -> 0 end)

      {mx, my} =
        pattern["fixed_mask"]
        |> Enum.with_index()
        |> Enum.flat_map(fn {row, y} ->
          row |> Enum.with_index() |> Enum.map(fn {value, x} -> {value, x, y} end)
        end)
        |> Enum.find_value(fn
          {1, x, y} -> {x, y}
          _ -> nil
        end)

      assert Enum.at(style["icon"], my) |> Enum.at(mx) ==
               Enum.at(pattern["styles"]["icon"], my) |> Enum.at(mx)

      assert Enum.at(style["icon"], 0) |> hd() |> String.contains?("霧")
    end

    test "apply_to_area 以当前格为原点写入 pattern 数据" do
      area = Area.new(id: "city:world", name: "华夏地图", x_size: 5, y_size: 5)
      index = pattern_index("room9_s_01")

      {:ok, updated, lines, style} = AreaPattern.apply_to_area(area, index, 1, 1, fn _ -> 0 end)

      assert Area.query_data(updated, 1, 1, "icon") == "╔="
      assert Area.query_data(updated, 2, 2, "block") == 0
      assert Enum.at(style |> Map.new() |> Map.fetch!("icon"), 0) == ["╔=", "==", "=╗"]
      assert Enum.at(lines, 0) == "(1,1) icon -> ╔=\n"
    end
  end

  defp pattern_index(file) do
    AreaPattern.all() |> Enum.find_index(&(&1["file"] == file))
  end
end
