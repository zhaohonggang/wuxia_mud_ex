defmodule Kantele.World.RoomActions.Chengdu.Guangchang.GetTest do
  @moduledoc """
  P2-B F1 `d/chengdu/guangchang.c::do_get`（verb `get`）定向测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Chengdu.Guangchang.Get
  alias Kantele.World.RoomActions.Helpers

  @room_id "chengdu:guangchang"

  @msg_all "不要贪心，还是一样一样地拣吧！\n"
  @msg_busy "你还是忙完了再说吧！\n"
  @msg_cooldown "你刚拣过了，等等再拣吧！\n"

  describe "注册与分派" do
    test "do_get 已注册到 Get" do
      assert RoomActionHandlers.lookup(@room_id, "do_get") == {:ok, {Get, :run}}
    end

    test "其它房间 → :not_handled" do
      assert :not_handled = Get.run(conn(), params("city:kedian", "all"))
    end

    test "空参数 → :not_handled（LPC return 0）" do
      assert :not_handled = Get.run(conn(), params(@room_id, ""))
    end
  end

  describe "私有判定" do
    test "get all → 拒绝贪心，不置冷却" do
      result = Get.run(conn(), params(@room_id, "all"))

      assert output_text(result) == @msg_all
      refute Helpers.current(result).meta.temp["pick_gift"]
    end

    test "busy → 忙完了再说" do
      assert output_text(Get.run(conn(combat: %Combat{busy: 2}), params(@room_id, "silver"))) ==
               @msg_busy
    end

    test "fighting → 忙完了再说" do
      c = conn(combat: %Combat{enemies: [%{id: "npc:foe"}]})
      assert output_text(Get.run(c, params(@room_id, "silver"))) == @msg_busy
    end

    test "pick_gift 冷却中 → 刚拣过了" do
      c = conn(temp: %{"pick_gift" => 1})
      assert output_text(Get.run(c, params(@room_id, "silver"))) == @msg_cooldown
    end

    test "正常拣取 → 投递 set_temp 效果、放行全局 get、2 秒后发 delete_temp 效果" do
      assert :not_handled = Get.run(conn(), params(@room_id, "silver"))

      assert_receive %Event{topic: "trap/effect", data: %{effects: [{:set_temp, "pick_gift", 1}]}}
    end

    test "fire/1 发出 delete_temp 伪效果" do
      pid = self()
      assert :ok = Get.fire(pid)

      assert_receive %Event{topic: "trap/effect", data: %{effects: [{:delete_temp, "pick_gift"}]}}
    end
  end

  defp conn(opts \\ []) do
    combat = Keyword.get(opts, :combat, %Combat{})
    temp = Keyword.get(opts, :temp, %{})

    character = %Kalevala.Character{
      id: "player:guangchang_get_test",
      name: "测试者",
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{temp: temp, combat: combat},
      inventory: []
    }

    %Conn{character: character, private: %Private{channel_changes: []}, output: []}
  end

  defp params(room_id, arg), do: %{verb: "get", trailing: arg, room_id: room_id}

  defp output_text(conn), do: Enum.map_join(conn.output, & &1.data)
end
