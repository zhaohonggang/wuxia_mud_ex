defmodule Kantele.World.TianlongsiJiumozhiSpawnTest do
  @moduledoc """
  #915 枯荣战中动态生成鸠摩智的定向测试。
  
  LPC `kungfu/class/tianlongsi/kurong.c:233`：
  `new(CLASS_D("tianlongsi") + "/jiumozhi.c")` 无静态房间放置，50% 随机生成，
  生成后 `move(environment())` / `kill_ob(me)` / `force_me("say ...")`。
  
  本测试锁定：
  - 世界数据里不存在静态鸠摩智，定义唯一地在 clone_lib；
  - LPC 风格路径 `tianlongsi:jiumozhi` 能解析到该定义；
  - 命中 50% 骰子时真的启动 NPC 进程、入房、并向玩家发 combat/start；
  - 未命中时不启动任何进程。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kalevala.Event
  alias Kalevala.World.CharacterSupervisor
  alias Kalevala.World.Room.Context
  alias Kantele.MiniMap
  alias Kantele.World
  alias Kantele.World.Loader
  alias Kantele.World.Room
  alias Kantele.World.Zone
  alias Kantele.World.ZoneCache

  setup_all do
    world = Kantele.World.TestWorld.load()
    clone_zone = Enum.find(world.zones, &(&1.id == "clone_lib"))
    ZoneCache.cache(clone_zone)

    kurong =
      Enum.find(world.characters, &(&1.name == "枯荣大师")) ||
        raise "缺少枯荣大师原型"

    %{world: world, kurong: kurong}
  end

  setup do
    zone_id = "tianlongsi915-#{System.unique_integer([:positive])}"
    room_id = "#{zone_id}:munitang"
    room_key = "munitang"

    cell = %MiniMap.Cell{
      id: room_id,
      name: "牟尼堂",
      x: 0,
      y: 0,
      z: 0,
      map_color: "green",
      connections: %MiniMap.Connections{}
    }

    ZoneCache.cache(%Zone{
      id: zone_id,
      name: "天龙寺测试区",
      mini_map: %MiniMap{id: zone_id, cells: %{{0, 0} => cell}}
    })

    start_supervised!({CharacterSupervisor, [name: CharacterSupervisor.global_name(zone_id)]})

    room = %Room{
      id: room_id,
      key: room_key,
      zone_id: zone_id,
      name: "牟尼堂",
      description: "测试房间",
      x: 0,
      y: 0,
      z: 0,
      exits: [],
      features: [],
      flags: []
    }

    {:ok, _room_pid} =
      start_supervised(
        {Kalevala.World.Room,
         %{
           room: room,
           item_instances: [],
           config: %{
             supervisor_name: CharacterSupervisor.global_name(zone_id),
             callback_module: Kantele.World.Room
           },
           genserver_options: [name: Kalevala.World.Room.global_name(room_id)]
         }}
      )

    attacker_pid = spawn(fn -> Process.sleep(:infinity) end)

    on_exit(fn ->
      Process.exit(attacker_pid, :kill)

      case :global.whereis_name({CharacterSupervisor, zone_id}) do
        sup when is_pid(sup) ->
          sup
          |> DynamicSupervisor.which_children()
          |> Enum.each(fn {_id, pid, _type, _modules} ->
            if is_pid(pid), do: Process.exit(pid, :shutdown)
          end)

        _ ->
          :ok
      end
    end)

    %{zone_id: zone_id, room_id: room_id, attacker_pid: attacker_pid}
  end

  defp attacker(pid, room_id) do
    %Character{
      id: "player:tianlongsi915",
      name: "测试侠士",
      pid: pid,
      room_id: room_id,
      meta: %{
        env: %{gender: "男性", age: 30},
        family: %{class: nil},
        vitals: %{qi: 100, max_qi: 100, jing: 100, max_jing: 100}
      }
    }
  end

  defp kurong(prototype, room_id) do
    config = prototype.meta.combat_config

    %{
      prototype
      | pid: self(),
        room_id: room_id,
        meta: %{
          prototype.meta
          | combat_config: %{config | spawn_room_id: room_id}
        }
    }
  end

  defp context(room_id, attacker, kurong) do
    %Context{
      data: %Room{id: room_id, flags: []},
      characters: [attacker, kurong]
    }
  end

  defp attack_event(pid) do
    %Event{
      topic: "combat/attack",
      from_pid: pid,
      data: %{name: "枯荣大师", type: "kill"}
    }
  end

  defp observe_room(room_id) do
    # 房间 GenServer 的 {:continue, :initialized} 异步注册房间频道。
    Process.sleep(50)
    options = [character: %{room_id: room_id}]
    result = Kantele.Communication.subscribe("rooms:#{room_id}", options)
    on_exit(fn -> Kantele.Communication.unsubscribe("rooms:#{room_id}", options) end)
    result
  end

  defp subscribers(room_id) do
    Kantele.Communication.subscribers("rooms:#{room_id}")
    |> Enum.map(fn {_channel, pid, _opts} -> pid end)
    |> Enum.reject(&(&1 == self()))
  end

  defp wait_for_spawn(room_id, expected) do
    Enum.reduce_while(1..20, nil, fn _n, _acc ->
      pids = subscribers(room_id)

      if length(pids) >= expected do
        {:halt, pids}
      else
        Process.sleep(25)
        {:cont, nil}
      end
    end)
  end

  describe "原型与 LPC 路径解析" do
    test "鸠摩智无静态房间放置，唯一定义在 clone_lib", %{world: world} do
      refute Enum.any?(world.characters, &(&1.name == "鸠摩智")),
             "LPC 只有 kurong.c 动态 new(jiumozhi)，不应有静态实体"

      clone_zone = Enum.find(world.zones, &(&1.id == "clone_lib"))
      prototype = Enum.find(Map.values(clone_zone.characters), &(&1.name == "鸠摩智"))

      assert prototype
      assert prototype.id == "clone_lib:tianlongsi_jiumozhi"
      assert "tianlongsi_jiumozhi" in prototype.meta.aliases
    end

    test "tianlongsi:jiumozhi 解析到 clone_lib:tianlongsi_jiumozhi" do
      assert World.find_npc_definition("clone_lib:tianlongsi_jiumozhi").name == "鸠摩智"

      resolved = World.find_npc_definition("tianlongsi:jiumozhi")

      assert resolved
      assert resolved.id == "clone_lib:tianlongsi_jiumozhi"
      assert resolved.name == "鸠摩智"
    end
  end

  describe "枯荣 start_fight.spawn" do
    test "命中 50% 时启动鸠摩智进程、入房并攻击玩家", %{
      kurong: prototype,
      room_id: room_id,
      attacker_pid: attacker_pid
    } do
      # LPC chat 的 message id 先消耗 8 次 :rand.uniform；{2,2,2} 的第 9 次为 1。
      :rand.seed(:exsss, {2, 2, 2})
      assert :ok == observe_room(room_id)
      player = attacker(attacker_pid, room_id)
      ctx = context(room_id, player, kurong(prototype, room_id))

      result = Room.CombatEvent.call(ctx, attack_event(attacker_pid))

      pids = wait_for_spawn(room_id, 1)

      assert is_list(pids) and length(pids) >= 1,
             "start_fight.spawn 命中后应有 NPC 进程订阅房间频道"

      assert Enum.all?(pids, &Process.alive?/1)

      # 新刷出的 NPC 主动 kill_ob 玩家：事件下发到它的 pid。
      spawned_events =
        Enum.filter(result.events, fn {pid, event} ->
          pid in pids and event.topic == "combat/start" and event.data.type == "kill"
        end)

      assert spawned_events != [], "动态生成的鸠摩智未收到对玩家的 kill 开战事件"

      # LPC force_me("say 竟然敢坏法王的好事！")：房间收到对应 say 文案。
      assert_receive {:room_message, "鸠摩智说道：竟然敢坏法王的好事！\n"}, 500
    end

    test "未命中 50% 时不生成 NPC", %{
      kurong: prototype,
      room_id: room_id,
      attacker_pid: attacker_pid
    } do
      # 第 9 次为 2：命中 chat 的 8 次随机 id 后，spawn 骰子未命中。
      :rand.seed(:exsss, {4, 4, 4})
      player = attacker(attacker_pid, room_id)
      ctx = context(room_id, player, kurong(prototype, room_id))

      Room.CombatEvent.call(ctx, attack_event(attacker_pid))

      Process.sleep(200)
      assert subscribers(room_id) == []
    end
  end
end
