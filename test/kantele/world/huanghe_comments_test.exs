defmodule Kantele.World.HuangheCommentsTest do
  use ExUnit.Case, async: false

  alias Kalevala.Event
  alias Kantele.World.NpcGreeting
  alias Kantele.World.RoomLeaveHandlers
  alias Kantele.World.Trap
  alias Kantele.World.Trap.HuangheShamo

  @exit_msg "你走了半天，终于走出了西夏沙漠。\n"

  defp mover(steps) do
    %{meta: %{temp: %{"shamo/steps" => steps}}}
  end

  test "shamo north/south 累计步数，其它方向不计数" do
    assert {:allow, [{:set_temp, "shamo/steps", 1}]} = HuangheShamo.evaluate(mover(0), "north")
    assert {:allow, [{:set_temp, "shamo/steps", 3}]} = HuangheShamo.evaluate(mover(4), "south")
    assert {:allow, []} = HuangheShamo.evaluate(mover(3), "east")
    assert {:allow, []} = HuangheShamo.evaluate(mover(3), "in")
  end

  test "shamo 满 ±10 步出阵，清计数并强制传送" do
    assert {:block, @exit_msg,
            [{:delete_temp, "shamo/steps"}, {:force_move, "huanghe:jingyuan"}]} =
             HuangheShamo.evaluate(mover(9), "north")

    assert {:block, @exit_msg,
            [{:delete_temp, "shamo/steps"}, {:force_move, "huanghe:qingcheng"}]} =
             HuangheShamo.evaluate(mover(-9), "south")
  end

  test "trap.ex 按 UCL condition 识别并派发 huanghe_shamo" do
    room = %{
      id: "huanghe:shamo",
      exit_vetoes: [%{condition: "huanghe_shamo(me, dir)", direction: "~", message: @exit_msg}]
    }

    assert {:allow, [{:set_temp, "shamo/steps", 1}]} = Trap.dispatch(room, mover(0), "north")
    assert {:block, @exit_msg, _} = Trap.dispatch(room, mover(9), "north")
  end

  test "mazei 未交钱问候两句并落 mazei 标记，已标记则大吼开战" do
    npc = %{id: "huanghe:mazei", name: "马贼", pid: self(), room_id: "huanghe:shamo1"}
    player = %{
      id: "player:1",
      name: "测试玩家",
      pid: self(),
      room_id: "huanghe:shamo1",
      meta: %{temp: %{}}
    }

    assert {:say, [first, second], {:trap_effects, [{:set_temp, "mazei", 1}]}} =
             NpcGreeting.greet(npc, player)

    assert String.contains?(first, "留下买路财")
    assert String.contains?(second, "宝贝儿留下来")

    marked = %{player | meta: %{temp: %{"mazei" => 1}}}
    assert {:say, ["马贼对着你大吼：你竟敢不交！老子宰了你！"]} = NpcGreeting.greet(npc, marked)
    assert_received %Event{topic: "combat/start"}
  end

  test "kedian3 出客房清除 rent_paid" do
    temp = %{"rent_paid" => 1}
    character = %{
      id: "player:1",
      name: "测试玩家",
      meta: %Kantele.Character.PlayerMeta{temp: temp}
    }

    conn = %Kalevala.Character.Conn{character: character, private: %{}}
    assert "huanghe:kedian3" in RoomLeaveHandlers.rooms()

    conn = RoomLeaveHandlers.run(conn, "huanghe:kedian3", "out")
    updated = conn.private.update_character
    refute Map.has_key?(updated.meta.temp, "rent_paid")
  end
end
