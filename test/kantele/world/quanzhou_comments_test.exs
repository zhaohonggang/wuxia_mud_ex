defmodule Kantele.World.QuanzhouCommentsTest do
  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kantele.World.NpcGreeting
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.Trap
  alias Kantele.World.Trap.QuanzhouXijieGuard

  @block_msg "你个大老爷们儿去那干嘛！！\n"

  defp mover(gender, wiz_level \\ 0) do
    %Character{
      id: "player:1",
      name: "测试玩家",
      meta: %Kantele.Character.PlayerMeta{env: %{"gender" => gender}},
      attributes: %{"wiz_level" => wiz_level}
    }
  end

  test "西街守卫：男玩家非巫师 west 被拦，女性/巫师/其它方向放行" do
    assert {:block, @block_msg, []} = QuanzhouXijieGuard.evaluate(mover("男性"), "west")
    assert {:allow, []} = QuanzhouXijieGuard.evaluate(mover("女性"), "west")
    assert {:allow, []} = QuanzhouXijieGuard.evaluate(mover("男性", 1), "west")
    assert {:allow, []} = QuanzhouXijieGuard.evaluate(mover("男性"), "east")
  end

  test "trap.ex 按 UCL condition 识别并派发 quanzhou_xijie_guard" do
    room = %{
      id: "quanzhou:xijie",
      exit_vetoes: [
        %{condition: "quanzhou_xijie_guard(me, dir)", direction: "west", message: @block_msg}
      ]
    }

    assert {:block, @block_msg, []} = Trap.dispatch(room, mover("男性"), "west")
    assert {:allow, []} = Trap.dispatch(room, mover("女性"), "west")
  end

  test "红毛鬼问候：默认瞪视，startroom 命中则开枪致 qi 伤 90" do
    npc = %{
      id: "quanzhou:hongmao",
      name: "红毛鬼",
      room_id: "quanzhou:chiqian",
      meta: %{startroom: nil}
    }

    assert {:say, ["红毛鬼瞪着你，看了半天。"]} = NpcGreeting.greet(npc, mover("男性"))

    armed = %{npc | meta: %{startroom: "quanzhou:chiqian"}}

    assert {:say, ["红毛鬼抬手就是一枪，“砰”的一团火焰从枪口窜出。"],
            {:trap_effects, [{:text, "你躲避不及，只觉得伤口一痛。\n"}, {:wound, :qi, 90}]}} =
             NpcGreeting.greet(armed, mover("男性"))
  end

  test "三处登船 do_enter 均已注册" do
    for room_id <- ["quanzhou:chiqian", "quanzhou:haigang", "quanzhou:penghu"] do
      assert {:ok, {Kantele.World.RoomActions.Quanzhou.Enter, :run}} =
               RoomActionHandlers.lookup(room_id, "do_enter")
    end
  end
end
