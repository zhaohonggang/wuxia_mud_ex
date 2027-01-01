defmodule Kantele.World.RoomActions.Tianlongsi.Munitang.QuitTest do
  @moduledoc """
  P2-B F17 `d/tianlongsi/munitang.c::do_quit`（verb `quit`）定向测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Tianlongsi.Munitang.Quit

  @room_id "tianlongsi:munitang"
  @msg_no_exit "现在没有出路，你无法离开。\n"

  describe "注册与分派" do
    test "do_quit 已注册到 Quit" do
      assert RoomActionHandlers.lookup(@room_id, "do_quit") == {:ok, {Quit, :run}}
    end

    test "其它房间 → :not_handled" do
      assert :not_handled = Quit.run(conn(%{}), params("city:kedian"))
    end

    test "出口仍在 → :not_handled（放行全局 quit）" do
      assert :not_handled = Quit.run(conn(%{north: "tianlongsi:banruotai"}), params(@room_id))
    end

    test "枯荣封门清空 exits → 拒绝「现在没有出路，你无法离开。」" do
      result = Quit.run(conn(%{}), params(@room_id))
      assert Enum.map_join(result.output, & &1.data) == @msg_no_exit
    end

    test "exits_open?/1 支持 atom/string key 与 list 形态" do
      assert Quit.exits_open?(%{private: %{room: %Room{exits: %{north: "x"}}}})
      assert Quit.exits_open?(%{private: %{room: %{"exits" => [{"north", "x"}]}}})
      refute Quit.exits_open?(%{private: %{room: %Room{exits: %{}}}})
    end
  end

  defp conn(exits) do
    character = %Kalevala.Character{
      id: "player:munitang_quit_test",
      name: "测试者",
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{},
      inventory: []
    }

    %Conn{
      character: character,
      private: %Private{channel_changes: [], room: %Room{id: @room_id, exits: exits}},
      output: []
    }
  end

  defp params(room_id), do: %{verb: "quit", trailing: "", room_id: room_id}
end
