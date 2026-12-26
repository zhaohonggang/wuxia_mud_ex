defmodule Kantele.World.RoomCommentsTest do
  @moduledoc """
  #29 `data/world/room.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kantele.Character.{InteractionFixtures, PlayerMeta, Stats, Vitals}
  alias Kantele.World.{InquiryHandlers, ItemActionHandlers, Loader, RoomActionHandlers, RoomLeaveHandlers}
  alias Kantele.World.ItemActions.Paper
  alias Kantele.World.RoomActions.Room.Sit
  alias Kantele.World.RoomActions.Room.Shufang.Sign

  @unknown "unknow"

  defp player(opts) do
    %Character{
      id: "player:room",
      name: "测试玩家",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "room:houyuan"),
      attributes: %{},
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: %Vitals{qi: 500, max_qi: 500, jing: 500, max_jing: 500},
        stats: %{Stats.new() | skills: %{"drawing" => Keyword.get(opts, :drawing, 100)}},
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp conn(character, private \\ %{}) do
    base = build_conn(character)
    private = Enum.reduce(private, base.private, fn {k, v}, acc -> Map.put(acc, k, v) end)
    %{base | private: private}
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

  test "后院/后花园藤椅 sit 与离开清 has_sit" do
    for room_id <- ["room:houyuan", "room:huayuan"] do
      assert {:ok, {Sit, :run}} = RoomActionHandlers.lookup(room_id, "do_sit")
      assert room_id in RoomLeaveHandlers.rooms()
    end

    c = conn(player(room_id: "room:houyuan"))
    first = Sit.run(c, %{room_id: "room:houyuan"})
    assert vision(first) =~ "找了的地方作了下来"
    assert current(first).meta.temp["has_sit"] == 1

    second = Sit.run(first, %{room_id: "room:houyuan"})
    assert vision(second) =~ "坐在那里摇啊摇，好不惬意"

    left = RoomLeaveHandlers.run(second, "room:houyuan", "south")
    assert vision(left) =~ "掸掸尘土，站了起来"
    refute Map.has_key?(current(left).meta.temp, "has_sit")
  end

  test "画纸 draw/clear：技能分档与实例 meta 持久化" do
    assert {:ok, {Paper, :run}} = ItemActionHandlers.lookup("do_draw")
    assert {:ok, {Paper, :run}} = ItemActionHandlers.lookup("do_clear")

    paper = InteractionFixtures.item(
      id: "room:paper",
      name: "纸张",
      aliases: ["paper", "paper of drawing"]
    )
    inst = InteractionFixtures.instance(id: "paper-1", item: paper)

    base = InteractionFixtures.player(id: "player:room", inventory: [inst])
    player_char = %{
      base
      | meta: %{base.meta | stats: %{base.meta.stats | skills: %{"drawing" => 100}}}
    }

    params = %{
      handler: "do_draw",
      verb: "draw",
      trailing: "here",
      room_id: "room:houyuan",
      item: paper,
      instance: inst
    }

    c = conn(player_char)
    assert text(Paper.run(c, %{params | trailing: ""})) =~ "你想画什么？"

    low = Paper.run(conn(%{player_char | meta: %{player_char.meta | stats: %{player_char.meta.stats | skills: %{"drawing" => 20}}}}), params)
    assert text(low) =~ "画画技巧实在是太差了"
    drawn = current(low).inventory |> hd() |> Map.get(:meta)
    assert drawn["draw/type"] == "风景"
    assert drawn["draw/info"] == @unknown
    assert drawn["no_sell"] == 1

    # 生产派发路径每次都会从当前角色背包取最新实例；测试也需传更新后的实例。
    drawn_inst = current(low).inventory |> hd()
    again = Paper.run(conn(current(low)), %{params | instance: drawn_inst})
    assert text(again) == "这张纸已经画了东西，如果想再画需要先抹去(clear)。\n"

    cleared = Paper.run(conn(current(again)), %{
      params
      | handler: "do_clear",
        verb: "clear",
        trailing: "paper",
        instance: current(again).inventory |> hd()
    })

    assert vision(cleared) =~ "轻轻的将纸插抹干净"
    refute Map.has_key?(current(cleared).inventory |> hd() |> Map.get(:meta), "draw/type")

    empty_clear = Paper.run(conn(current(cleared)), %{
      params
      | handler: "do_clear",
        verb: "clear",
        trailing: "paper",
        instance: current(cleared).inventory |> hd()
    })

    assert text(empty_clear) == "上面干干净净的什么也没有，不用再擦了。\n"
  end

  test "画纸 draw 人物与物品分支" do
    paper = InteractionFixtures.item(
      id: "room:paper",
      name: "纸张",
      aliases: ["paper", "paper of drawing"]
    )
    inst = InteractionFixtures.instance(id: "paper-1", item: paper)

    target = %Character{
      id: "npc:guest",
      name: "客人",
      pid: self(),
      room_id: "room:houyuan",
      attributes: %{},
      inventory: [],
      meta: %PlayerMeta{}
    }

    vase = InteractionFixtures.item(id: "room:vase", name: "花瓶")
    vase_inst = InteractionFixtures.instance(id: "vase-1", item: vase)

    base = InteractionFixtures.player(id: "player:room", inventory: [inst])

    character = %{
      base
      | meta: %{base.meta | stats: %{Stats.new() | skills: %{"drawing" => 90}}}
    }

    params = %{
      handler: "do_draw",
      verb: "draw",
      trailing: "客人",
      room_id: "room:houyuan",
      item: paper,
      instance: inst
    }

    c = conn(character, paper_targets: [target, vase_inst])
    portrait = Paper.run(c, params)
    assert text(portrait) =~ "仔细的临摹客人"
    assert text(portrait) =~ "你随意挥洒，客人登时飘然跃在纸上。"
    portrait_meta = current(portrait).inventory |> hd() |> Map.get(:meta)
    assert portrait_meta["draw/type"] == "人物"
    assert portrait_meta["draw/content"] =~ "果然传神之至，庶几破纸而出。"

    item_paper = InteractionFixtures.instance(id: "paper-2", item: paper)
    c2 = conn(%{character | inventory: [item_paper]}, paper_targets: [target, vase_inst])
    object = Paper.run(c2, %{params | trailing: "花瓶", instance: item_paper})
    assert text(object) =~ "仔细的临摹花瓶"
    object_meta = current(object).inventory |> hd() |> Map.get(:meta)
    assert object_meta["draw/type"] == "物品"
    assert object_meta["draw/content"] == "上面画的是花瓶，逼真之极。\n"
  end

  test "书房 sign 签发手谕与忙碌门" do
    assert {:ok, {Sign, :run}} = RoomActionHandlers.lookup("room:shufang", "do_sign")

    c = conn(player(room_id: "room:shufang"))
    signed = Sign.run(c, %{room_id: "room:shufang", verb: "sign", trailing: ""})
    assert text(signed) == "你写好一份手谕。\n"
    assert vision(signed) =~ "抽过一张纸，拿起笔来"
    [instance | _] = current(signed).inventory
    assert instance.item_id == "room:pass"
    assert instance.meta["name"] == "测试玩家手谕"
    assert "pass" in instance.meta["aliases"]

    busy = %{current(signed).meta.combat | busy: 10}
    busy_char = %{current(signed) | meta: %{current(signed).meta | combat: busy}}
    assert text(Sign.run(conn(busy_char), %{room_id: "room:shufang"})) == "你现在还忙着呢。\n"
  end

  test "金临 accept_ask 与免费卡/食物数据落地" do
    assert Kantele.World.InquiryHandlers.JinlinAsk = InquiryHandlers.lookup("jinlin_ask")

    world = Loader.load()
    jinlin = Enum.find(world.characters, &(&1.name == "金临"))
    assert get_in(jinlin.meta.inquiries, ["", "kind"]) == "jinlin_ask"

    for {id, fee_free} <- [
          {"room:advance", 10_000_000},
          {"room:card", 25_000_000},
          {"room:super", 200_000_000},
          {"room:ultracard", 2_000_000_000}
        ] do
      item = Enum.find(world.items, &(&1.id == id))
      assert item.meta.fee_free == fee_free
      assert item.description != ""
    end

    for id <- ["room:mantou", "room:rice"] do
      item = Enum.find(world.items, &(&1.id == id))
      assert item.meta.food_remaining == 4
    end

    paper_item = Enum.find(world.items, &(&1.id == "room:paper"))
    assert Enum.map(paper_item.meta.actions, & &1.verb) == ["draw", "clear"]
  end

  test "盘龙居大门推关动作已注册" do
    assert {:ok, {Kantele.World.RoomActions.Room.Panlong.Qianting.Push, :run}} =
             RoomActionHandlers.lookup("room:qianting", "do_push")

    assert {:ok, {Kantele.World.RoomActions.Room.Panlong.Qianting.Close, :run}} =
             RoomActionHandlers.lookup("room:qianting", "do_close")

    assert {:ok, {Kantele.World.RoomActions.Room.Panlong.Zoudao.Push, :run}} =
             RoomActionHandlers.lookup("room:zoudao", "do_push")

    assert {:ok, {Kantele.World.RoomActions.Room.Panlong.Zoudao.Close, :run}} =
             RoomActionHandlers.lookup("room:zoudao", "do_close")
  end
end
