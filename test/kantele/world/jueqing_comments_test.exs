defmodule Kantele.World.JueqingCommentsTest do
  @moduledoc """
  #32 `data/world/jueqing.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.PlayerMeta
  alias Kantele.Npc.Guarder
  alias Kantele.World.{Items, Loader, RoomActionHandlers}
  alias Kantele.World.RoomActions.Jueqing.Chufang

  defp player(opts \\ []) do
    %Character{
      id: "player:jueqing",
      name: "测试玩家",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "jueqing:chufang"),
      attributes: %{},
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        family: Keyword.get(opts, :family, nil)
      }
    }
  end

  defp conn(character, private \\ %{}) do
    base = build_conn(character)
    private = Enum.reduce(private, base.private, fn {k, v}, acc -> Map.put(acc, k, v) end)
    %{base | private: private}
  end

  defp inst(item_id) do
    %Instance{
      id: Instance.generate_id(),
      item_id: item_id,
      created_at: ~U[2026-10-18 00:00:00Z]
    }
  end

  defp text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp vision(conn) do
    conn.private.channel_changes
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  setup_all do
    world = Kantele.World.TestWorld.load()

    for key <- ~w(mantou water) do
      Items.put("jueqing:#{key}", item(world, key))
    end

    %{world: world}
  end

  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "jueqing:#{key}"))
  defp character_by_name(world, name), do: Enum.find(world.characters, &(&1.name == name))
  defp item(world, key), do: Enum.find(world.items, &(&1.id == "jueqing:#{key}"))

  test "chufang do_serve 注册与门派/馒头/清水三重守卫" do
    assert {:ok, {Chufang, :run}} = RoomActionHandlers.lookup("jueqing:chufang", "do_serve")

    c = conn(player())

    assert Chufang.run(c, %{verb: "serve", trailing: "", room_id: "jueqing:chufang"}) |> text() =~
             "你又不是绝情谷的，吃白食啊？"

    c2 = conn(player(family: %{name: "绝情谷"}, inventory: [inst("jueqing:mantou")]))

    assert Chufang.run(c2, %{verb: "serve", trailing: "", room_id: "jueqing:chufang"}) |> text() =~
             "吃完了再拿，别浪费食物。"

    assert vision(c2) == ""

    # 房间地上已有 water 时拒绝（LPC present("water", this_object())）
    c4 = conn(player(family: %{name: "绝情谷"}), chufang_room_water: true)

    assert Chufang.run(c4, %{verb: "serve", trailing: "", room_id: "jueqing:chufang"}) |> text() =~
             "吃完了再拿，别浪费食物。"
  end

  test "chufang do_serve 发馒头+清水并扣 ricewater，耗尽后歉声" do
    c = conn(player(family: %{name: "绝情谷"}), chufang_ricewater: 5)

    served = Chufang.run(c, %{verb: "serve", trailing: "", room_id: "jueqing:chufang"})
    assert vision(served) =~ "厨师将一个馒头和一碗清水递到{npc}手中，笑道：你慢用。"

    inv = Enum.map(current(served).inventory, & &1.item_id)
    assert "jueqing:mantou" in inv
    assert "jueqing:water" in inv

    # ricewater 归零后走「没了」分支
    c2 =
      conn(player(family: %{name: "绝情谷"}, inventory: [inst("jueqing:water")]),
        chufang_ricewater: 0
      )

    sold_out = Chufang.run(c2, %{verb: "serve", trailing: "", room_id: "jueqing:chufang"})
    assert vision(sold_out) =~ "厨师对{npc}歉声道：嗨，吃的喝的都没了。"
  end

  test "shanyao / shanzhuang guarded_exit 与 dizi2 / jueqing_fan guarder 元数据落地", %{
    world: world
  } do
    shanyao = room(world, "shanyao")
    assert shanyao.behavior == "guarded_exit"
    assert shanyao.behavior_config.guard_npc == "lvshan shaonv"
    assert shanyao.behavior_config.guard_directions == ["eastup"]
    assert shanyao.behavior_config.permit_module == "Kantele.Npc.Guarder"

    shanzhuang = room(world, "shanzhuang")
    assert shanzhuang.behavior == "guarded_exit"
    assert shanzhuang.behavior_config.guard_npc == "fan yiweng"
    assert shanzhuang.behavior_config.guard_directions == ["in"]

    dizi2 = character_by_name(world, "绿衫少女")
    assert dizi2.meta.guarder.family == "绝情谷"

    fan = character_by_name(world, "樊一翁")
    assert fan.meta.guarder.family == "绝情谷"
  end

  test "绝情谷守卫按 feature/guarder.c 默认文案拒绝外门派、放行本门派" do
    opts = %{
      my_family: "绝情谷",
      guest_family: "少林",
      guest_born_family: nil,
      carried_families: [],
      msgs: %{}
    }

    assert {:deny, "对不起，不是我们绝情谷的人不得入内！"} = Guarder.permit_pass(opts)

    assert {:allow} = Guarder.permit_pass(%{opts | guest_family: "绝情谷", guest_born_family: "绝情谷"})
  end

  test "house / zizhuxuan / npc/obj 静态块由 UCL 数据承载", %{world: world} do
    house = room(world, "house")
    assert house.name == "小屋"
    assert Enum.any?(house.exits, &(&1.exit_name == "out"))

    zizhuxuan = room(world, "zizhuxuan")
    assert String.contains?(zizhuxuan.item_desc["ting_ge"], "紫  ")
    assert zizhuxuan.item_desc["ting"] == zizhuxuan.item_desc["ting_ge"]
    assert zizhuxuan.item_desc["ge"] == zizhuxuan.item_desc["ting_ge"]

    assert item(world, "mantou").meta.food == 15
    assert item(world, "water").meta.liquid.remaining == 6
    assert item(world, "lvshan").meta.armor == 1
  end
end
