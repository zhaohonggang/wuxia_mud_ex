defmodule Kantele.World.DoorPhase2Test do
  @moduledoc """
  §63/§64 二期：门数据回填 + movement 门拦截 + look_door。
  
  覆盖：
  - loader 从真实 UCL 世界数据解析出 16 区 59 房 96 门（status 位值原样、
    ANSI 门名包色码、item_desc 方向键合成）；
  - `Room` 结构体 `doors` 字段存在（写回不毁 `__struct__`）；
  - movement_request 关门拦截（房内直读、fail-open、reason 带门名）；
  - MoveView `{:door_closed, name}` 渲染 LPC notify 文案（剥色）；
  - DoorLook handler 经 ItemDescHandlers 全局 kind 分发与 look_door 文案；
  - DoorState 位常量与 LPC 一致（closed? 只认位 1）。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Event
  alias Kalevala.Event.Movement
  alias Kalevala.World.Room.Context
  alias Kantele.World.DoorState
  alias Kantele.World.ItemDescHandlers
  alias Kantele.World.Loader

  @handler Kalevala.World.Room.Callbacks.Kantele.World.Room

  setup_all do
    world = Kantele.World.TestWorld.load()

    Enum.each(world.zones, fn
      %{id: _} = zone -> Kantele.World.ZoneCache.cache(zone)
      _ -> :skip
    end)

    rooms_by_id = Map.new(world.rooms, &{&1.id, &1})
    %{world: world, rooms_by_id: rooms_by_id}
  end

  defp movement_event(mover, dir) do
    %Event{
      topic: Movement.Request,
      from_pid: self(),
      data: %Movement.Request{character: mover, exit_name: dir}
    }
  end

  defp context_with(room, characters) do
    %Context{
      data: room,
      characters: characters,
      item_instances: [],
      assigns: %{},
      events: [],
      output: []
    }
  end

  defp mover, do: %{pid: self(), name: "测试玩家", meta: %{}}

  # Kalevala.Exit 结构体替身：movement 链的 weapon_gate/guarder 先读
  # exit_name/end_room_id，nil exit 会在门拦截之前先崩（既有链路要求）。
  defp fake_exit(dir) do
    %Kalevala.World.Exit{
      id: "test:#{dir}",
      exit_name: dir,
      start_room_id: "test:room",
      end_room_id: "test:room"
    }
  end

  # ---- loader 解析 ----------------------------------------------------------

  @tag :world_data
  test "loader 解析真实回填数据：59 房 96 门，mingjiao 石门族完整", %{rooms_by_id: rooms} do
    door_rooms = Enum.filter(Map.values(rooms), &(map_size(&1.doors || %{}) > 0))
    total_doors = Enum.reduce(door_rooms, 0, &(map_size(&1.doors) + &2))

    assert length(door_rooms) == 59
    assert total_doors == 96

    # 明教密道：midao1 四门，south 开（status 0）、其余三门关（status 1）
    midao1 = rooms["mingjiao:midao1"]
    assert map_size(midao1.doors) == 4
    assert midao1.doors["south"].status == 0
    assert midao1.doors["north"].status == 1
    assert DoorState.closed?(midao1.doors["north"])
    refute DoorState.closed?(midao1.doors["south"])

    # midao0 north 开（与 midao1 south 同一扇门双侧同态：都是开）
    assert rooms["mingjiao:midao0"].doors["north"].status == 0
    assert rooms["mingjiao:mishi"].doors["south"].status == 0
  end

  @tag :world_data
  test "ANSI 门名：loader 包 LPC 色码进展示名，plain_name 保裸名", %{rooms_by_id: rooms} do
    lunhuisi = rooms["death:lunhuisi"]
    door = lunhuisi.doors["out"]

    assert door.plain_name == "铜门"
    # LPC YEL = SGR("33")，NOR = SGR("0")
    assert door.name == "\e[33m铜门\e[0m"
    assert door.id == ["out", "铜门", "door"]

    diantang = rooms["shenfeng:diantang"]
    assert diantang.doors["west"].plain_name == "小石门"
    assert diantang.doors["west"].name == "\e[37m小石门\e[0m"
  end

  @tag :world_data
  test "item_desc 方向键合成：每个门方向都有 kind=door 条目", %{rooms_by_id: rooms} do
    midao1 = rooms["mingjiao:midao1"]

    for dir <- ["south", "north", "east", "west"] do
      assert midao1.item_desc[dir] == %{"kind" => "door", "dir" => dir}
    end

    # 无门房间不合成 door 条目
    refute rooms["mingjiao:dadian"].item_desc["north"]
  end

  @tag :world_data
  test "Handler lookup：kind=door 全局注册命中，per-room 优先不变", %{rooms_by_id: _rooms} do
    assert ItemDescHandlers.lookup("death:lunhuisi", "door") ==
             {:ok, {Kantele.World.ItemDescHandlers.DoorLook, :run}}

    assert ItemDescHandlers.lookup("anywhere:whatever", "door") ==
             {:ok, {Kantele.World.ItemDescHandlers.DoorLook, :run}}

    assert {:unimplemented, "no_such_kind"} =
             ItemDescHandlers.lookup("death:lunhuisi", "no_such_kind")
  end

  # ---- Room 结构体字段 -------------------------------------------------------

  test "Kantele.World.Room 结构体含 :doors 字段（默认 %{}）" do
    assert Map.has_key?(%Kantele.World.Room{}, :doors)
    assert %Kantele.World.Room{}.doors == %{}
  end

  # ---- movement 门拦截 -------------------------------------------------------

  @tag :world_data
  test "关门拦截：向关着的门方向移动被 abort，reason 带裸门名", %{rooms_by_id: rooms} do
    room = rooms["mingjiao:midao1"]
    event = movement_event(mover(), "north")

    assert {:abort, ^event, {:door_closed, "石门"}} =
             @handler.movement_request(
               room,
               context_with(room, []),
               event,
               fake_exit(event.data.exit_name)
             )
  end

  @tag :world_data
  test "开门放行：向开着的门方向移动不拦截（落到 BasicRoom）", %{rooms_by_id: rooms} do
    room = rooms["mingjiao:midao1"]
    event = movement_event(mover(), "south")

    result =
      @handler.movement_request(
        room,
        context_with(room, []),
        event,
        fake_exit(event.data.exit_name)
      )

    refute match?({:abort, _, {:door_closed, _}}, result)
  end

  @tag :world_data
  test "无门方向放行（doors 表里没有的键不拦截）", %{rooms_by_id: rooms} do
    room = rooms["mingjiao:midao1"]
    event = movement_event(mover(), "west")

    # west 是有关门（status 1）—— 换一个不存在的方向键验证 fail-open 键缺失路径
    orphan_event = movement_event(mover(), "up")
    assert orphan_event.data.exit_name == "up"

    result =
      @handler.movement_request(
        room,
        context_with(room, []),
        orphan_event,
        fake_exit(orphan_event.data.exit_name)
      )

    refute match?({:abort, _, {:door_closed, _}}, result)

    _ = event
  end

  @tag :world_data
  test "无门房间放行（doors 为 %{}）", %{rooms_by_id: rooms} do
    room = rooms["mingjiao:dadian"]
    event = movement_event(mover(), "north")

    result =
      @handler.movement_request(
        room,
        context_with(room, []),
        event,
        fake_exit(event.data.exit_name)
      )

    refute match?({:abort, _, {:door_closed, _}}, result)
  end

  test "fail-open：doors 字段损坏（非 map / 门条目非 map）时放行不崩" do
    room = %Kantele.World.Room{
      id: "test:broken",
      doors: %{"north" => "not-a-map"}
    }

    event = movement_event(mover(), "north")

    result =
      @handler.movement_request(
        room,
        context_with(room, []),
        event,
        fake_exit(event.data.exit_name)
      )

    refute match?({:abort, _, {:door_closed, _}}, result)

    room2 = %Kantele.World.Room{id: "test:broken2", doors: "broken"}
    event2 = movement_event(mover(), "north")

    result2 =
      @handler.movement_request(
        room2,
        context_with(room2, []),
        event2,
        fake_exit(event2.data.exit_name)
      )

    refute match?({:abort, _, {:door_closed, _}}, result2)
  end

  # ---- MoveView 渲染 --------------------------------------------------------

  test "MoveView door_closed 子句渲染 LPC notify 文案（门名剥色）" do
    assert Kantele.Character.MoveView.render("fail", %{reason: {:door_closed, "铜门"}}) ==
             "你必须先把铜门打开！\n"

    # 带色码的展示名也剥干净
    assert Kantele.Character.MoveView.render("fail", %{
             reason: {:door_closed, "\e[33m铜门\e[0m"}
           }) == "你必须先把铜门打开！\n"
  end

  test "MoveView door_closed 子句排在通用回查子句之前（不被 exit_veto 回查吞掉）" do
    # 若被通用子句 `%{reason:, from:, exit_name:}` 先匹配，会走
    # exit_veto_message 回查不到而渲染空串 —— 本断言钉死顺序。
    text =
      Kantele.Character.MoveView.render("fail", %{
        reason: {:door_closed, "石门"},
        from: "mingjiao:midao1",
        exit_name: "north"
      })

    assert text == "你必须先把石门打开！\n"
  end

  # ---- look_door ------------------------------------------------------------

  @tag :world_data
  test "DoorLook.look_door_text：关着/开着/无门三态文案与 LPC 逐字一致", %{
    rooms_by_id: rooms
  } do
    alias Kantele.World.ItemDescHandlers.DoorLook

    midao1 = rooms["mingjiao:midao1"]
    ctx = context_with(midao1, [])

    assert DoorLook.look_door_text(ctx, "north") == "这个石门是关着的。\n"
    assert DoorLook.look_door_text(ctx, "south") == "这个石门是开着的。\n"
    assert DoorLook.look_door_text(ctx, "up") == "你要看什么？\n"
    assert DoorLook.look_door_text(ctx, nil) == "你要看什么？\n"
  end

  @tag :world_data
  test "DoorLook 带 ANSI 门名时展示名带色码（与 LPC doors[name] 一致）", %{
    rooms_by_id: rooms
  } do
    alias Kantele.World.ItemDescHandlers.DoorLook

    lunhuisi = rooms["death:lunhuisi"]
    ctx = context_with(lunhuisi, [])

    assert DoorLook.look_door_text(ctx, "out") == "这个\e[33m铜门\e[0m是关着的。\n"
  end

  # ---- DoorState 位常量 ------------------------------------------------------

  test "closed? 只认 DOOR_CLOSED 位（1），LOCKED 位（2）不算关" do
    assert DoorState.closed?(%{status: 1})
    assert DoorState.closed?(%{status: 3})
    refute DoorState.closed?(%{status: 2})
    refute DoorState.closed?(%{status: 0})
    refute DoorState.closed?(%{status: nil})
    refute DoorState.closed?("not-a-map")
  end

  test "matches? 对带色码门名以裸名命中（玩家输「铜门」）" do
    door = %{
      name: "\e[33m铜门\e[0m",
      plain_name: "铜门",
      id: ["out", "铜门", "door"]
    }

    assert DoorState.matches?(door, "铜门")
    assert DoorState.matches?(door, "\e[33m铜门\e[0m")
    assert DoorState.matches?(door, "door")
    refute DoorState.matches?(door, "木门")
  end
end
