defmodule Kantele.World.LingxiaoTeachingTest_part7 do
  @moduledoc """
  拆自 lingxiao_teaching_test.exs 的第 7 个 describe，避免单文件过大导致容器 OOM。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Stats
  alias Kantele.SectMaster
  alias Kantele.World.Loader

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp npc(world, alias_key) do
    Enum.find(world.characters, fn c ->
      Enum.any?(c.meta.aliases || [], &(&1 == alias_key))
    end)
  end

  defp inquiry(ob, key), do: ob.meta.inquiries[key]

  # ---------- 1. 收徒门控（lingxiao.h permit_recruit 恒拒）----------

  describe "lingxiao:dadian 守卫方向（LPC dadian.c::valid_leave）" do
    alias Kalevala.Event
    alias Kalevala.Event.Movement
    alias Kalevala.World.Room.Context

    @handler Kalevala.World.Room.Callbacks.Kantele.World.Room

    setup do
      world = Kantele.World.TestWorld.load()

      Enum.each(world.zones, fn
        %{id: _} = zone -> Kantele.World.ZoneCache.cache(zone)
        _ -> :skip
      end)

      room = Enum.find(world.rooms, &(&1.id == "lingxiao:dadian"))
      occupants = Enum.filter(world.characters, &(&1.room_id == "lingxiao:dadian"))

      %{room: room, occupants: occupants}
    end

    defp room_exit(room, dir) do
      Enum.find(room.exits, &(&1.exit_name == dir))
    end

    defp mover(family_name) do
      family = if family_name, do: %{name: family_name}, else: nil
      %{pid: self(), name: "测试玩家", meta: %{family: family}}
    end

    defp move(room, characters, player, dir) do
      exit = room_exit(room, dir)
      assert exit, "dadian 没有方向 #{dir}"

      event = %Event{
        topic: Movement.Request,
        from_pid: self(),
        data: %Movement.Request{character: player, exit_name: dir}
      }

      context = %Context{
        data: room,
        characters: characters,
        item_instances: [],
        assigns: %{},
        events: [],
        output: []
      }

      @handler.movement_request(room, context, event, exit)
    end

    test "behavior_config 只守 east/west/north", %{room: room} do
      assert room.behavior == "guarded_exit"
      assert room.behavior_config.guard_directions == ["east", "west", "north"]
    end

    test "无门派玩家 east/west/north 被陆万通拦下（占位由 MoveView 渲染）", %{
      room: room,
      occupants: occupants
    } do
      for dir <- ["east", "west", "north"] do
        assert {:abort, _event, {:guarder_denied, msg}} = move(room, occupants, mover(nil), dir)

        # 房间侧原样带回 LPC 文案（含 {npc}/{name}），玩家侧 MoveView 才替换
        assert msg =~ "我们凌宵宫岂是由得外人随便走动地方？",
               "#{dir} 的拒绝语应出自陆万通的 refuse_other，实际：#{msg}"

        rendered = Kantele.Character.MoveView.render("fail", %{reason: {:guarder_denied, msg}})
        refute rendered =~ "{npc}"
        refute rendered =~ "{name}"
      end
    end

    test "up（通 bar）与 south（通 meiroad1）放行", %{room: room, occupants: occupants} do
      for dir <- ["up", "south"] do
        assert {:proceed, _event, _exit} = move(room, occupants, mover(nil), dir),
               "#{dir} 不设卡，应放行"
      end
    end

    test "凌霄城弟子三向放行", %{room: room, occupants: occupants} do
      for dir <- ["east", "west", "north"] do
        assert {:proceed, _event, _exit} = move(room, occupants, mover("凌霄城"), dir),
               "#{dir} 对本门弟子应放行"
      end
    end

    test "守卫不在场（up/down 房间无陆万通）时放行", %{room: room} do
      # LPC dadian.c：present("lu wantong") 为假 → ::valid_leave 放行
      assert {:proceed, _event, _exit} = move(room, [], mover(nil), "east")
    end
  end

  # ---------- 8. message_vision 渲染保真（GAP #1029）----------
end
