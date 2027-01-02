defmodule Kantele.World.VirtualMazeTest do
  use ExUnit.Case, async: true

  import Bitwise

  alias Kantele.World.VirtualMaze

  # {方向名, bit, 坐标增量} —— 与 LPC `query_maze_room` 的顺序一致。
  @dirs [
    {"west", VirtualMaze.west_bit(), {-1, 0}},
    {"east", VirtualMaze.east_bit(), {1, 0}},
    {"north", VirtualMaze.north_bit(), {0, 1}},
    {"south", VirtualMaze.south_bit(), {0, -1}}
  ]

  @opposite %{
    VirtualMaze.north_bit() => VirtualMaze.south_bit(),
    VirtualMaze.south_bit() => VirtualMaze.north_bit(),
    VirtualMaze.east_bit() => VirtualMaze.west_bit(),
    VirtualMaze.west_bit() => VirtualMaze.east_bit()
  }

  @maze %VirtualMaze{
    id: "death:heisenlin",
    zone_id: "death",
    key: "heisenlin",
    size: 10,
    grid: %{
      {5, 0} => 12,
      {5, 1} => 10,
      {4, 1} => 1,
      {5, 9} => 8
    },
    enter: {5, 0},
    leave: {5, 9},
    entry_dir: "south",
    link_entry_dir: "south",
    link_entry_room: "death:jimiesi",
    link_exit_dir: "north",
    link_exit_room: "death:baihuxue",
    entry_short: "黑森林",
    entry_description: "入口描述",
    exit_short: "黑森林",
    exit_description: "出口描述",
    room_short: "黑森林",
    room_descriptions: ["迷宫描述"]
  }

  # ---- 位标志 / 方向 ----

  test "bit values match LPC #define N 8 / S 4 / W 2 / E 1" do
    assert VirtualMaze.north_bit() == 8
    assert VirtualMaze.south_bit() == 4
    assert VirtualMaze.west_bit() == 2
    assert VirtualMaze.east_bit() == 1
    assert VirtualMaze.all_bits() == 15
  end

  test "reverse_dir/1 mirrors LPC reverse_dir mapping" do
    assert VirtualMaze.reverse_dir("north") == "south"
    assert VirtualMaze.reverse_dir("south") == "north"
    assert VirtualMaze.reverse_dir("east") == "west"
    assert VirtualMaze.reverse_dir("west") == "east"
    assert VirtualMaze.reverse_dir("up") == nil
  end

  # ---- 迷宫生成（LPC create_maze） ----

  describe "generate/2" do
    test "entry sits at the middle of the entry edge (LPC to_int(l / 2))" do
      assert {:ok, {5, 0}, _leave, _grid} = VirtualMaze.generate(10, "south")
      assert {:ok, {5, 9}, _leave, _grid} = VirtualMaze.generate(10, "north")
      assert {:ok, {0, 5}, _leave, _grid} = VirtualMaze.generate(10, "west")
      assert {:ok, {9, 5}, _leave, _grid} = VirtualMaze.generate(10, "east")
    end

    test "leave always lands on the edge opposite the entry" do
      for entry_dir <- ["south", "north", "west", "east"], _ <- 1..10 do
        assert {:ok, enter, leave, grid} = VirtualMaze.generate(10, entry_dir)

        on_opposite_edge? =
          case entry_dir do
            "south" -> fn {_x, y} -> y == 9 end
            "north" -> fn {_x, y} -> y == 0 end
            "west" -> fn {x, _y} -> x == 9 end
            "east" -> fn {x, _y} -> x == 0 end
          end

        assert on_opposite_edge?.(leave),
               "leave #{inspect(leave)} is not on the opposite edge for #{entry_dir}"

        assert leave != enter
        assert Map.get(grid, leave, 0) != 0
      end
    end

    test "every opened cell is reachable from the entry" do
      for _ <- 1..20 do
        assert {:ok, enter, _leave, grid} = VirtualMaze.generate(10, "south")
        assert MapSet.size(reachable(grid, enter)) == map_size(grid)
      end
    end

    test "exits are symmetric and stay inside the grid" do
      for _ <- 1..20 do
        assert {:ok, enter, leave, grid} = VirtualMaze.generate(10, "south")
        # 入口/出口格各带一个「朝外」的 bit（LPC create_maze 收尾故意置的，
        # 运行时会被 `<maze>/entry`、`<maze>/exit` 覆盖），它们不在格内。
        interior = Enum.reject(grid, fn {coords, _bits} -> coords in [enter, leave] end)

        for {{x, y}, bits} <- interior, {_name, bit, {dx, dy}} <- @dirs, band(bits, bit) != 0 do
          {nx, ny} = {x + dx, y + dy}

          assert nx in 0..9 and ny in 0..9,
                 "cell {#{x},#{y}} has an exit leading outside the 10x10 grid"

          assert band(Map.get(grid, {nx, ny}, 0), Map.fetch!(@opposite, bit)) != 0,
                 "cell {#{x},#{y}} opens toward {#{nx},#{ny}} but the reverse link is missing"
        end
      end
    end

    test "TWO_VALID_LEAVES: no cell gets four exits" do
      for _ <- 1..30 do
        assert {:ok, enter, leave, grid} = VirtualMaze.generate(10, "south")

        # 入口/出口格在 `create_maze` 收尾时被额外 `|=` 了一个朝外的 bit，
        # 这个 bit 不在 `random_out` 的三出口裁剪范围内（LPC 同样如此），
        # 所以只有它们可能到 4。其余格最多 3。
        for {coords, bits} <- grid, coords not in [enter, leave] do
          count = Enum.count(@dirs, fn {_name, bit, _delta} -> band(bits, bit) != 0 end)
          assert count <= 3, "cell #{inspect(coords)} has #{count} exits"
        end
      end
    end

    test "rejects sizes outside LPC set_maze_long bounds" do
      assert {:error, :invalid_size} = VirtualMaze.generate(4, "south")
      assert {:error, :invalid_size} = VirtualMaze.generate(101, "south")
    end

    test "a 5x5 maze still connects entry to the far edge" do
      assert {:ok, {2, 0}, leave, grid} = VirtualMaze.generate(5, "south")
      assert elem(leave, 1) == 4
      assert MapSet.size(reachable(grid, {2, 0})) == map_size(grid)
    end
  end

  # ---- 房间 id ----

  describe "room ids" do
    test "room_id/2 builds the maze: prefix form" do
      assert VirtualMaze.room_id("death:heisenlin", :entry) == "maze:death:heisenlin:entry"
      assert VirtualMaze.room_id("death:heisenlin", :exit) == "maze:death:heisenlin:exit"
      assert VirtualMaze.room_id("death:heisenlin", {3, 7}) == "maze:death:heisenlin:3-7"
    end

    test "parse_room_id/1 round-trips" do
      assert {:ok, "death:heisenlin", :entry} =
               VirtualMaze.parse_room_id("maze:death:heisenlin:entry")

      assert {:ok, "death:heisenlin", :exit} =
               VirtualMaze.parse_room_id("maze:death:heisenlin:exit")

      assert {:ok, "death:heisenlin", {3, 7}} =
               VirtualMaze.parse_room_id("maze:death:heisenlin:3-7")
    end

    test "parse_room_id/1 tolerates maze ids that contain a colon" do
      assert {:ok, "city:world:heisenlin", {0, 0}} =
               VirtualMaze.parse_room_id("maze:city:world:heisenlin:0-0")
    end

    test "parse_room_id/1 rejects malformed ids" do
      assert :error = VirtualMaze.parse_room_id("death:heisenlin")
      assert :error = VirtualMaze.parse_room_id("maze:death:heisenlin")
      assert :error = VirtualMaze.parse_room_id("maze:death:heisenlin:3-x")
      assert :error = VirtualMaze.parse_room_id("maze:death:heisenlin:3-4-5")
      assert :error = VirtualMaze.parse_room_id(nil)
    end

    test "room_id?/1 only accepts maze ids" do
      assert VirtualMaze.room_id?("maze:death:heisenlin:entry")
      assert VirtualMaze.room_id?("maze:death:heisenlin:5-0")
      refute VirtualMaze.room_id?("death:jimiesi")
      refute VirtualMaze.room_id?("area:city:world:1:2")
      refute VirtualMaze.room_id?(nil)
    end
  end

  # ---- 房间构造（LPC query_maze_room） ----

  describe "virtual_room/2" do
    test "entry room links out to the zone room and in to the entry cell" do
      room = VirtualMaze.virtual_room(@maze, :entry)

      assert room.id == "maze:death:heisenlin:entry"
      assert room.zone_id == "death"
      assert room.name == "黑森林"
      assert room.description == "入口描述"
      assert room.x == nil and room.y == nil and room.z == nil

      assert exits_of(room) == %{
               "south" => "death:jimiesi",
               "north" => "maze:death:heisenlin:5-0"
             }
    end

    test "exit room links out to the zone room and in to the leave cell" do
      room = VirtualMaze.virtual_room(@maze, :exit)

      assert exits_of(room) == %{
               "north" => "death:baihuxue",
               "south" => "maze:death:heisenlin:5-9"
             }
    end

    test "interior room exits follow the bitmask" do
      room = VirtualMaze.virtual_room(@maze, {5, 1})

      # grid[{5,1}] = 10 = N(8) | W(2)
      assert exits_of(room) == %{
               "north" => "maze:death:heisenlin:5-2",
               "west" => "maze:death:heisenlin:4-1"
             }
    end

    test "the entry cell replaces its outward exit with the entry room" do
      room = VirtualMaze.virtual_room(@maze, {5, 0})

      # grid[{5,0}] = 12 = N(8) | S(4)；south 原本指向界外，被覆盖成 entry 房
      assert exits_of(room) == %{
               "north" => "maze:death:heisenlin:5-1",
               "south" => "maze:death:heisenlin:entry"
             }
    end

    test "the leave cell replaces its outward exit with the exit room" do
      room = VirtualMaze.virtual_room(@maze, {5, 9})

      assert exits_of(room) == %{"north" => "maze:death:heisenlin:exit"}
    end

    test "interior rooms carry maze_room plus their grid coordinates" do
      room = VirtualMaze.virtual_room(@maze, {4, 1})

      assert room.state["maze_room"] == 1
      assert room.state["zone"] == %{"x" => 4, "y" => 1}
      assert room.description == "迷宫描述"
      assert room.flags == []
    end

    test "outdoors flag propagates from the maze definition" do
      assert VirtualMaze.virtual_room(%{@maze | outdoors: true}, :entry).flags == ["outdoors"]
    end
  end

  # ---- 地图（LPC paint_vrm_map） ----

  test "map_text/1 draws one block per row, north on top" do
    text = VirtualMaze.map_text(@maze)
    lines = String.split(text, "\n")

    assert length(lines) >= 20
    assert hd(lines) |> String.starts_with?("       ")
    assert String.contains?(text, "x")
    assert String.contains?(text, "#")
    assert String.contains?(text, "--")
  end

  # ---- 世界数据接线 ----

  # ExUnit 1.13 不允许在 describe 内调 setup_all —— 放模块级，整个文件只装载一次世界。
  setup_all do
    {:ok, world: Kantele.World.TestWorld.load()}
  end

  describe "world data wiring" do
    @describetag :world_data

    test "the heisenlin maze is declared and generated at load time", %{world: world} do
      death = Enum.find(world.zones, &(&1.id == "death"))
      assert death != nil, "death zone missing"

      maze = Enum.find(death.virtual_mazes, &(&1.id == "death:heisenlin"))
      assert maze != nil, "death zone lost its heisenlin virtual maze"
      assert maze.size == 10
      assert maze.entry_dir == "south"
      assert maze.link_entry_room == "death:jimiesi"
      assert maze.link_exit_room == "death:baihuxue"
      assert maze.outdoors == false
      assert maze.draw_map == false
      assert maze.npcs == []
      assert map_size(maze.grid) > 0
    end

    test "jimiesi north now reaches the maze entry", %{world: world} do
      room = Enum.find(world.rooms, &(&1.id == "death:jimiesi"))
      assert room != nil
      north = Enum.find(room.exits, &(&1.exit_name == "north"))

      assert north != nil, "jimiesi lost its north exit"
      assert north.end_room_id == "maze:death:heisenlin:entry"
    end

    test "baihuxue south now reaches the maze exit", %{world: world} do
      room = Enum.find(world.rooms, &(&1.id == "death:baihuxue"))
      assert room != nil
      south = Enum.find(room.exits, &(&1.exit_name == "south"))

      assert south != nil, "baihuxue lost its south exit"
      assert south.end_room_id == "maze:death:heisenlin:exit"
    end

    test "maze rooms stay out of zone.rooms but build on demand", %{world: world} do
      death = Enum.find(world.zones, &(&1.id == "death"))
      [maze] = death.virtual_mazes

      # LPC 里迷宫房间是虚拟对象，不进区域地图
      refute Enum.any?(death.rooms, &String.starts_with?(&1.id, "maze:"))

      for coords <- [:entry, :exit, maze.enter, maze.leave] do
        room = VirtualMaze.virtual_room(maze, coords)
        assert String.starts_with?(room.id, "maze:death:heisenlin:")
        assert room.exits != []
      end
    end

    test "all 12 LPC set(\"maze\", 1) gaochang rooms carry the flag", %{world: world} do
      keys =
        ~w(dadian eroom1 eroom2 eroom3 mishi mishi2 wroom1 wroom2 wroom3 zoulang2 zoulange zoulangw)

      for key <- keys do
        room = Enum.find(world.rooms, &(&1.id == "gaochang:#{key}"))
        assert room != nil, "gaochang:#{key} missing"
        assert "maze" in room.flags, "gaochang:#{key} lost its maze flag"
      end
    end
  end

  # ---- 按需启动的降级行为 ----

  test "ensure_room_started/1 never raises when the zone supervisor is absent" do
    # 测试环境 kickoff: false，death 区的 RoomSupervisor 没起 —— 必须返回 error
    # 而不是把 movement_request 崩掉。
    assert {:error, _reason} = VirtualMaze.ensure_room_started("maze:death:heisenlin:5-0")
    assert {:error, :not_found} = VirtualMaze.ensure_room_started("maze:death:nosuch:1-1")
    # 非 maze: 前缀的 id 直接落到 :not_found（不是迷宫房间）
    assert {:error, :not_found} = VirtualMaze.ensure_room_started("death:jimiesi")
    assert {:error, :invalid_room_id} = VirtualMaze.ensure_room_started(nil)
  end

  # ---- 按需启动的真实链路（起一个 zone 监督树） ----

  describe "ensure_room_started/1 against a live zone" do
    setup do
      zone_id = "vmtest#{System.unique_integer([:positive])}"

      # 迷宫房间本身不在 zone.rooms 里；这里只需要一条真实房间让监督树起得来。
      anchor = %Kantele.World.Room{
        id: "#{zone_id}:anchor",
        key: "anchor",
        zone_id: zone_id,
        name: "锚点",
        description: "",
        x: 0,
        y: 0,
        z: 0
      }

      zone = %Kantele.World.Zone{
        id: zone_id,
        name: zone_id,
        rooms: [anchor],
        virtual_mazes: [%{@maze | id: "#{zone_id}:heisenlin", zone_id: zone_id}]
      }

      Kantele.World.ZoneCache.cache(zone)

      config = %{supervisor_name: Kantele.World, callback_module: Kantele.World.Zone}
      {:ok, zone_sup} = Kalevala.World.start_zone(zone, config)

      on_exit(fn ->
        # ZoneSupervisor 是整棵树的根（RoomSupervisor / CharacterSupervisor / Zone），
        # 停掉它即可回收，避免污染后续测试的 :global 名字。
        try do
          Supervisor.stop(zone_sup)
        catch
          _, _ -> :ok
        end

        Kantele.World.ZoneCache.delete(zone_id)
      end)

      {:ok, zone_id: zone_id}
    end

    test "movement_request starts the maze room before the zone votes", %{zone_id: zone_id} do
      room = %Kantele.World.Room{
        id: "#{zone_id}:anchor",
        key: "anchor",
        zone_id: zone_id,
        name: "锚点",
        description: "",
        x: 0,
        y: 0,
        z: 0
      }

      target = "maze:#{zone_id}:heisenlin:5-0"

      room_exit = %Kalevala.World.Exit{
        id: "#{room.id}:north",
        exit_name: "north",
        start_room_id: room.id,
        end_room_id: target
      }

      mover = %{pid: self(), name: "测试玩家", meta: %{}}

      event = %Kalevala.Event{
        topic: Kalevala.Event.Movement.Request,
        from_pid: self(),
        data: %Kalevala.Event.Movement.Request{character: mover, exit_name: "north"}
      }

      context = %Kalevala.World.Room.Context{
        data: room,
        characters: [],
        item_instances: [],
        assigns: %{},
        events: [],
        output: []
      }

      # 前提：目标房间还没起
      assert :global.whereis_name({Kalevala.World.Room, target}) == :undefined

      Kalevala.World.Room.Callbacks.Kantele.World.Room.movement_request(
        room,
        context,
        event,
        room_exit
      )

      # Zone.Movement.handle_voting/1 会 Room.confirm_movement(event.data.to)，
      # 目标房间必须先活着，否则那一步会 call 到 :undefined。
      assert is_pid(:global.whereis_name({Kalevala.World.Room, target}))
    end

    test "starts the room, registers it globally, and is idempotent", %{zone_id: zone_id} do
      room_id = "maze:#{zone_id}:heisenlin:5-0"

      assert {:ok, pid} = VirtualMaze.ensure_room_started(room_id)
      assert is_pid(pid)
      assert :global.whereis_name({Kalevala.World.Room, room_id}) == pid

      # 第二次调用复用同一个进程，不会重复起房
      assert {:ok, ^pid} = VirtualMaze.ensure_room_started(room_id)

      snapshot = Kantele.World.Room.snapshot(room_id)
      assert snapshot.data.zone_id == zone_id
      assert snapshot.attrs["exits"]["north"] == "maze:#{zone_id}:heisenlin:5-1"
      assert snapshot.attrs["exits"]["south"] == "maze:#{zone_id}:heisenlin:entry"
      assert snapshot.data.state["maze_room"] == 1
    end

    test "entry and exit rooms start with their outward links intact", %{zone_id: zone_id} do
      entry_id = "maze:#{zone_id}:heisenlin:entry"
      exit_id = "maze:#{zone_id}:heisenlin:exit"

      assert {:ok, _} = VirtualMaze.ensure_room_started(entry_id)
      assert {:ok, _} = VirtualMaze.ensure_room_started(exit_id)

      assert Kantele.World.Room.snapshot(entry_id).attrs["exits"]["south"] == "death:jimiesi"
      assert Kantele.World.Room.snapshot(exit_id).attrs["exits"]["north"] == "death:baihuxue"
    end

    test "an unknown maze key under a live zone still fails softly", %{zone_id: zone_id} do
      assert {:error, :not_found} = VirtualMaze.ensure_room_started("maze:#{zone_id}:nosuch:0-0")
    end
  end

  # ---- helpers ----

  defp exits_of(room) do
    Map.new(room.exits, fn exit -> {exit.exit_name, exit.end_room_id} end)
  end

  defp reachable(grid, start) do
    walk_reachable([start], MapSet.new([start]), grid)
  end

  defp walk_reachable([], seen, _grid), do: seen

  defp walk_reachable([{x, y} = coords | rest], seen, grid) do
    bits = Map.get(grid, coords, 0)

    {next_coords, seen} =
      Enum.reduce(@dirs, {[], seen}, fn {_name, bit, {dx, dy}}, {acc, seen} ->
        neighbor = {x + dx, y + dy}

        if band(bits, bit) != 0 and Map.has_key?(grid, neighbor) and
             not MapSet.member?(seen, neighbor) do
          {[neighbor | acc], MapSet.put(seen, neighbor)}
        else
          {acc, seen}
        end
      end)

    walk_reachable(next_coords ++ rest, seen, grid)
  end
end
