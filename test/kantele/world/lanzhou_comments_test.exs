defmodule Kantele.World.LanzhouCommentsTest do
  @moduledoc """
  #28 `data/world/lanzhou.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.World.{RoomActionHandlers, RoomLeaveHandlers}
  alias Kantele.World.RoomActions.Lanzhou.Guangchang.Zuan

  defp player(opts) do
    %Character{
      id: "player:lanzhou",
      name: "测试玩家",
      pid: self(),
      room_id: "lanzhou:guangchang",
      attributes: %{},
      inventory: [],
      meta: %PlayerMeta{
        vitals: %Vitals{qi: 500, max_qi: 500, jing: 500, max_jing: 500},
        stats: %Stats{int: 20},
        combat: Keyword.get(opts, :combat, Combat.new()),
        family: Keyword.get(opts, :family),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp conn(character), do: build_conn(character)

  defp text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  test "中央广场 zuan：明教弟子钻入地道，其余被拒" do
    assert {:ok, {Zuan, :run}} = RoomActionHandlers.lookup("lanzhou:guangchang", "do_zuan")

    outsider = conn(player(family: %{name: "丐帮"}))
    assert text(Zuan.run(outsider, %{})) == "什么？\n"
    assert current(outsider).room_id == "lanzhou:guangchang"

    busy = conn(player(family: %{name: "明教"}, combat: Combat.start_busy(Combat.new(), 2)))
    assert text(Zuan.run(busy, %{})) == "等你忙完了再说吧！\n"

    member = conn(player(family: %{name: "明教"}))
    result = Zuan.run(member, %{})
    assert text(result) == "你趁人不注意，悄悄地钻进地道。\n"
    assert current(result).room_id == "mingjiao:didao2"
    assert Combat.busy?(current(result).meta.combat)
  end

  test "客店二楼 kedian3 离开 out 删除 rent_paid" do
    assert "lanzhou:kedian3" in RoomLeaveHandlers.rooms()

    c = conn(player(temp: %{"rent_paid" => 1}))
    result = RoomLeaveHandlers.run(c, "lanzhou:kedian3", "out")
    refute Map.has_key?(current(result).meta.temp || %{}, "rent_paid")
  end

  test "兰州四门通缉告示与客店 valid_leave 均已配置" do
    for id <- ["beimen", "dongmen", "nanmen", "ximen"] do
      assert {:ok, {Kantele.World.ItemDescHandlers.FingerDKiller, :run}} =
               Kantele.World.ItemDescHandlers.lookup("lanzhou:" <> id, "finger_d_killer")
    end

    world = Kantele.World.TestWorld.load()
    kedian = Enum.find(world.rooms, &(&1.id == "lanzhou:kedian"))
    conditions = Enum.map(kedian.exit_vetoes, &Map.get(&1, :condition))

    assert Enum.any?(conditions, &String.contains?(&1, "query_temp('rent_paid')"))
    assert Enum.any?(conditions, &String.contains?(&1, "dir == 'west'"))
  end
end
