defmodule Kantele.World.IntegrationWusheQuSpawnTest do
  @moduledoc """
  舞蛇曲 `wushe-qu` 召蛇的 Docker 集成测试。

  端到端验证 LPC `wushe-qu.c do_effect()` 的召蛇链：

      catch(snake = new("/clone/beast/" + st[i]));
      if (! objectp(snake) || ! snake->is_snake()) { ... }
      snake->add("snake_poison/level" + random(lvl / 5));
      snake->move(env);
      write(HIR "你弹了一曲，只听一阵嗤嗤做响，一条" + snake->name() + ...);

  ex 侧对应 `Kantele.World.find_npc_definition("clone_lib:<key>")` 取模板
  （`data/world/clone_lib.ucl` 的 11 个蛇类 characters）+ `start_character/2`
  在玩家房间起进程。需真实房间 GenServer + CharacterSupervisor，故不能放进纯单测。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Character
  alias Kalevala.World.CharacterSupervisor
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.WusheQu
  alias Kantele.World.Loader
  alias Kantele.World.Room
  alias Kantele.World.Zone
  alias Kantele.World.ZoneCache

  @skill_id "wushe-qu"

  # 从真实世界数据里取一个蛇类模板：`data/world/clone_lib.ucl` 的 `dushe`。
  # 不手搓结构，避免测试与数据脱节（模板改了测试照样覆盖）。
  defp real_snake_proto do
    data = "data/world/clone_lib.ucl" |> File.read!() |> Elias.parse()
    character_data = Map.fetch!(data.characters, :dushe)
    zone = %Zone{id: "clone_lib", name: "标准库"}
    {_key, proto} = Loader.parse_character(zone, :dushe, character_data, %{})

    proto
  end

  defp stats do
    %Stats{
      str: 25,
      dex: 25,
      con: 25,
      int: 25,
      combat_exp: 100_000,
      skills: %{"guzheng-jifa" => 200, @skill_id => 200},
      mapped: %{"guzheng-jifa" => "guzheng-jifa"},
      prepared: %{"guzheng-jifa" => "guzheng-jifa"},
      performs: MapSet.new([@skill_id])
    }
  end

  defp player(room_id) do
    %Character{
      id: "player-1",
      name: "欧阳克",
      pid: self(),
      room_id: room_id,
      meta: %PlayerMeta{
        stats: stats(),
        vitals: %Vitals{
          qi: 1500,
          max_qi: 1500,
          jing: 1500,
          max_jing: 1500,
          neili: 1500,
          max_neili: 3000
        },
        combat: %Combat{enemies: [], dead: false}
      }
    }
  end

  setup do
    zone_id = "twushe-#{System.unique_integer([:positive])}"
    room_id = "#{zone_id}:cao1"

    # clone_lib 是全局模板区；本测试临时覆盖，退出时还原，避免污染后续用例。
    previous = ZoneCache.get("clone_lib")

    proto = real_snake_proto()
    ZoneCache.cache(%Zone{id: "clone_lib", name: "标准库", characters: %{"dushe" => proto}})

    on_exit(fn ->
      case previous do
        {:ok, zone} -> ZoneCache.cache(zone)
        _ -> ZoneCache.delete("clone_lib")
      end
    end)

    start_supervised!({CharacterSupervisor, [name: CharacterSupervisor.global_name(zone_id)]})

    # 房间进程处理 `room/look`（新 NPC 入场触发）时要查本区 mini_map，
    # 缺了会 `ZoneCache.mini_map/2` MatchError 把房间进程打挂。
    cell = %Kantele.MiniMap.Cell{
      id: room_id,
      name: "草丛",
      x: 0,
      y: 0,
      z: 0,
      map_color: "green",
      connections: %Kantele.MiniMap.Connections{}
    }

    ZoneCache.cache(%Zone{
      id: zone_id,
      name: "测试区",
      mini_map: %Kantele.MiniMap{id: zone_id, cells: %{{0, 0} => cell}}
    })

    on_exit(fn -> ZoneCache.delete(zone_id) end)

    # LPC `set("quarrys", ([ "dushe" : 100000 ]))`：只放一条蛇，命中确定。
    room = %Room{
      id: room_id,
      key: "cao1",
      zone_id: zone_id,
      name: "草丛",
      description: "这里是乱草丛。",
      x: 0,
      y: 0,
      z: 0,
      exits: [],
      features: [],
      flags: [],
      state: %{"quarrys" => %{"dushe" => 100_000}}
    }

    options = %{
      room: room,
      item_instances: [],
      config: %{
        supervisor_name: CharacterSupervisor.global_name(zone_id),
        callback_module: Kantele.World.Room
      },
      genserver_options: [name: Kalevala.World.Room.global_name(room_id)]
    }

    {:ok, _room_pid} = start_supervised({Kalevala.World.Room, options})

    on_exit(fn ->
      case :global.whereis_name({CharacterSupervisor, zone_id}) do
        nil ->
          :ok

        :undefined ->
          :ok

        sup ->
          sup
          |> DynamicSupervisor.which_children()
          |> Enum.each(fn {_, pid, _, _} -> if is_pid(pid), do: Process.exit(pid, :shutdown) end)
      end
    end)

    %{room_id: room_id}
  end

  test "quarrys 命中蛇类模板 → 起真蛇进程 + 房间文案逐字对 LPC", %{room_id: room_id} do
    character = player(room_id)
    conn = build_conn(character)

    result = WusheQu.do_effect(conn, character)

    out = result.output |> Enum.map(& &1.data) |> Enum.join()

    assert String.contains?(
             out,
             "你弹了一曲，只听一阵嗤嗤做响，一条毒蛇从草丛中窜了出来。\n"
           )

    # 内力照扣（20 + random(10)）
    spent = 1500 - result.private.update_character.meta.vitals.neili
    assert spent >= 20 and spent <= 29

    # 等 SpawnController 异步入场并订阅房间频道
    Process.sleep(400)

    room_pids =
      Kantele.Communication.subscribers("rooms:#{room_id}")
      |> Enum.map(fn {_channel, pid, _options} -> pid end)

    assert length(room_pids) > 0
    assert Enum.any?(room_pids, &Process.alive?/1)
  end

  test "quarrys 命中的是非蛇类键（世界无模板）→ LPC 失败文案，且不起进程", %{
    room_id: room_id
  } do
    # 把房间的 quarrys 换成兔子（LPC `/clone/beast/tu.c` 不是 SNAKE 继承）
    :ok = Room.put_state_by_id(room_id, "quarrys", %{"tu" => 100_000})

    character = player(room_id)
    conn = build_conn(character)

    result = WusheQu.do_effect(conn, character)

    out = result.output |> Enum.map(& &1.data) |> Enum.join()

    assert String.contains?(out, "你弹了半天，但是似乎没有什么蛇出来。\n")
    refute String.contains?(out, "从草丛中窜了出来")
  end

  test "房间 state 里的 quarrys 走装载期归一化后的 map 形态", %{room_id: room_id} do
    # Loader.parse_state_value/1 把 UCL 对象数组还原成 %{"键" => 权重}；
    # 这里直接确认 do_effect 读到的就是 map（而非 list），否则会落到
    # 「但是没有一条蛇出来」。
    assert Room.get_state_by_id(room_id, "quarrys") == %{"dushe" => 100_000}
  end
end
