defmodule Kantele.World.KunmingCommentsTest do
  @moduledoc """
  #36 `data/world/kunming.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, CombatEvent, EatCommand, PlayerMeta, Vitals}

  alias Kantele.World.{
    ItemActionHandlers,
    ItemActionDispatcher,
    Items,
    Loader,
    NpcGreeting,
    RoomLeaveHandlers,
    Trap
  }

  alias Kantele.World.ItemActions.{KunmingBook, KunmingYantong}
  alias Kantele.World.Trap.{KunmingKedian, KunmingQinbingGuard}

  defp player(opts \\ []) do
    %Character{
      id: "player:kunming",
      name: "测试玩家",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "kunming:kedian"),
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        stats: Keyword.get(opts, :stats, Kantele.Character.Stats.new()),
        vitals: Keyword.get(opts, :vitals, Vitals.new()),
        combat: Keyword.get(opts, :combat, %Combat{}),
        marks: Keyword.get(opts, :marks, %{}),
        env: Keyword.get(opts, :env, %{}),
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

  setup_all do
    world = Kantele.World.TestWorld.load()

    for id <- ~w(kunming:yan kunming:yantong kunming:jitui kunming:jitui_bone kunming:book14_1) do
      case Enum.find(world.items, &(&1.id == id)) do
        nil -> :ok
        item -> Items.put(id, item)
      end
    end

    Items.put("test:silver", %Kalevala.World.Item{
      id: "test:silver",
      name: "银两",
      meta: %{"is_money" => true, "amount" => 5000}
    })

    %{world: world}
  end

  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "kunming:#{key}"))
  defp item(world, key), do: Enum.find(world.items, &(&1.id == "kunming:#{key}"))

  defp npc(world, name) do
    Enum.find(world.characters, fn c ->
      c.name == name and
        String.starts_with?(
          to_string(Map.get(c.meta.combat_config || %{}, :spawn_room_id) || ""),
          "kunming:"
        )
    end)
  end

  defp inst(id, item_id, meta \\ %{}) do
    %Instance{id: id, item_id: item_id, meta: meta, created_at: ~U[2026-10-18 00:00:00Z]}
  end

  test "客栈 westup 房租门禁、元财收钱与二楼下楼清除", %{world: world} do
    kedian = room(world, "kedian")

    assert Enum.any?(
             kedian.exit_vetoes,
             &String.contains?(Map.get(&1, :condition) || "", "kunming_kedian(")
           )

    assert "kunming:kedian1" in RoomLeaveHandlers.rooms()

    no_pay = player(temp: %{})
    assert {:block, "元财对你赔笑道：这位客官，请先这里付了钱再上楼住店。\n", []} = KunmingKedian.evaluate(no_pay, "westup")

    assert {:allow, []} = KunmingKedian.evaluate(no_pay, "east")
    paid = player(temp: %{"rent_paid" => 1})
    assert {:allow, []} = KunmingKedian.evaluate(paid, "westup")
    assert {:block, _, []} = Trap.dispatch(kedian, no_pay, "westup")
    assert {:allow, []} = Trap.dispatch(kedian, paid, "westup")

    # 元财 accept_object：>= 5000 收下并 set_temp("rent_paid", 1)
    laoban = npc(world, "元财")
    assert [%{kind: "kunming_laoban"} | _] = laoban.meta.accept

    silver = inst("silver-1", "test:silver", %{"amount" => 5000})
    parent = self()

    Kantele.World.KunmingLaobanAccept.handle(
      conn(player()),
      laoban,
      silver,
      %{reply_to: parent, npc_room_id: "kunming:kedian"},
      "测试玩家"
    )

    assert_received %Kalevala.Event{topic: "give_character_object/result", data: data}
    assert data.ok == true
    assert data.temp_set == %{"rent_paid" => 1}
    assert data.message == "元财一哈腰，说道：多谢客官，楼上请。\n"
    assert data.instance_id == "silver-1"
  end

  test "王府大门与西走廊亲兵 valid_leave 按方向拦阻", %{world: world} do
    wangfu = room(world, "wangfu")
    xizoulang1 = room(world, "xizoulang1")

    assert Enum.any?(
             wangfu.exit_vetoes,
             &String.contains?(Map.get(&1, :condition) || "", "kunming_qinbing_guard(")
           )

    assert Enum.any?(
             xizoulang1.exit_vetoes,
             &String.contains?(Map.get(&1, :condition) || "", "kunming_qinbing_guard(")
           )

    guard = npc(world, "王府亲兵")

    present = %{
      id: "kunming:wangfu",
      characters: %{"guard" => %{name: guard.name, aliases: guard.meta.aliases}}
    }

    p = player()

    assert {:block, "亲兵拦住你说道：王府大院，闲杂人等一律回避。\n", []} =
             KunmingQinbingGuard.evaluate(p, "north", present)

    assert {:allow, []} = KunmingQinbingGuard.evaluate(p, "south", present)
    assert {:allow, []} = KunmingQinbingGuard.evaluate(p, "north", %{present | characters: %{}})

    shufan_guard = %{id: "kunming:xizoulang1", characters: present.characters}

    assert {:block, "亲兵拦住你说道：王爷吩咐了，没有他的允许，任何人不得进入打扰。\n", []} =
             KunmingQinbingGuard.evaluate(p, "west", shufan_guard)

    assert {:allow, []} = KunmingQinbingGuard.evaluate(p, "east", shufan_guard)

    assert {:block, _, []} =
             Trap.dispatch(Map.put(wangfu, :characters, present.characters), p, "north")

    assert {:block, _, []} =
             Trap.dispatch(Map.put(xizoulang1, :characters, present.characters), p, "west")
  end

  test "吴三桂问候、刘通死亡文案与茶小二/店小二称谓池", %{world: world} do
    wusangui = npc(world, "吴三桂")
    liu = npc(world, "刘通")
    chaxiaoer = npc(world, "茶小二")
    xiaoer = npc(world, "店小二")

    assert wusangui.meta.unconcious == "die"
    assert liu.meta.unconcious == "die"
    assert CombatEvent.death_broadcast(liu) == "\n刘通死了。\n"

    assert {:say, ["吴三桂瞪着你，磨了磨牙。"]} = NpcGreeting.greet(wusangui, player())

    armed = %{
      wusangui
      | room_id: "kunming:shufan",
        meta: %{wusangui.meta | startroom: "kunming:shufan"}
    }

    assert {:say, lines, {:trap_effects, effects}} = NpcGreeting.greet(armed, player())
    assert lines == ["吴三桂喝道：“什么人！居然敢擅闯本王府！”\n\n", "只见吴三桂举手一抬，听得“轰”的一声，一团火焰从枪口窜出。"]

    assert effects == [
             {:text, "你躲避不及，只觉胸口一阵剧疼，鲜血狂涌而出！\n"},
             {:wound, :qi, 90}
           ]

    assert Enum.any?(chaxiaoer.meta.greetings, &(&1 =~ "这位{respect}，马上给你上茶。"))
    assert Enum.any?(chaxiaoer.meta.greetings, &(&1 =~ "这位{respect}要不要来两口水烟提提神。"))
    assert Enum.any?(xiaoer.meta.greetings, &(&1 =~ "这位{respect}，进来喝杯茶，歇歇腿吧。"))
    assert Enum.any?(xiaoer.meta.greetings, &(&1 =~ "这位{respect}，请进请进。"))
  end

  test "水烟筒 fire yan：门序、加精封顶、busy 与销毁水烟", %{world: world} do
    yantong = item(world, "yantong")
    assert [%{verb: "fire", handler: "do_fire_yantong"}] = yantong.meta.actions
    assert {:ok, {KunmingYantong, :run}} = ItemActionHandlers.lookup("do_fire_yantong")

    assert {:handled, {KunmingYantong, :run}, _} =
             ItemActionDispatcher.resolve(
               conn(player(inventory: [inst("yt", "kunming:yantong")])),
               "fire yan"
             )

    c =
      conn(
        player(
          inventory: [inst("yt", "kunming:yantong"), inst("sy", "kunming:yan")],
          vitals: %{Vitals.new() | jing: 100, max_jing: 120}
        )
      )

    assert text(KunmingYantong.run(c, %{verb: "fire", trailing: "", room_id: "kunming:kedian"})) =~
             "你要干什么？"

    busy =
      player(
        inventory: [inst("yt", "kunming:yantong"), inst("sy", "kunming:yan")],
        combat: %Combat{busy: 1}
      )

    assert text(
             KunmingYantong.run(conn(busy), %{
               verb: "fire",
               trailing: "yan",
               room_id: "kunming:kedian"
             })
           ) =~
             "慢慢吸，小心别呛着了。"

    no_smoke = conn(player(inventory: [inst("yt", "kunming:yantong")]))

    assert text(
             KunmingYantong.run(no_smoke, %{
               verb: "fire",
               trailing: "yan",
               room_id: "kunming:kedian"
             })
           ) =~
             "你已经没有烟了。"

    result = KunmingYantong.run(c, %{verb: "fire", trailing: "yan", room_id: "kunming:kedian"})
    updated = current(result)
    assert [left] = updated.inventory
    assert left.id == "yt"
    assert updated.meta.vitals.jing == 150
    assert updated.meta.combat.busy == 2
    assert vision(result) =~ "{npc}拿起水烟筒咕咕的吸了几口，缓缓的吐出烟雾，只觉的精神好多了。"

    # max_jing * 2 封顶
    capped =
      conn(
        player(
          inventory: [inst("yt", "kunming:yantong"), inst("sy", "kunming:yan")],
          vitals: %{Vitals.new() | jing: 200, max_jing: 100}
        )
      )

    assert current(
             KunmingYantong.run(capped, %{
               verb: "fire",
               trailing: "yan",
               room_id: "kunming:kedian"
             })
           ).meta.vitals.jing == 200
  end

  test "四十二章经一 tear：撕毁与封皮羊皮图分支", %{world: world} do
    book = item(world, "book14_1")
    assert [%{verb: "tear", handler: "do_tear_book14_1"}] = book.meta.actions
    assert {:ok, {KunmingBook, :run}} = ItemActionHandlers.lookup("do_tear_book14_1")

    b = inst("b1", "kunming:book14_1")
    empty = conn(player(inventory: [b]))

    assert :not_handled =
             KunmingBook.run(empty, %{
               verb: "tear",
               trailing: "",
               room_id: "kunming:shufan",
               item: book,
               instance: b
             })

    assert :not_handled =
             KunmingBook.run(empty, %{
               verb: "tear",
               trailing: "other",
               room_id: "kunming:shufan",
               item: book,
               instance: b
             })

    shred =
      KunmingBook.run(empty, %{
        verb: "tear",
        trailing: "book1",
        room_id: "kunming:shufan",
        item: book,
        instance: b
      })

    assert current(shred).inventory == []
    assert vision(shred) =~ "{npc}一下把经书撕得粉碎。"

    first =
      KunmingBook.run(empty, %{
        verb: "tear",
        trailing: "book1 binding",
        room_id: "kunming:shufan",
        item: book,
        instance: b
      })

    assert current(first).meta.marks["huanggong/haspi1"] == 1
    assert current(first).inventory == [%Instance{b | meta: %{"hasgot" => 1}}]
    assert vision(first) =~ "{npc}将封皮撕开，几块羊皮掉了下来。"
    assert vision(first) =~ "{npc}先将羊皮上的地图记了下来，然后把它们烧掉了。"

    second =
      KunmingBook.run(first, %{
        verb: "tear",
        trailing: "book1 binding",
        room_id: "kunming:shufan",
        item: book,
        instance: %Instance{b | meta: %{"hasgot" => 1}}
      })

    assert vision(second) =~ "{npc}将封皮撕开,发现羊皮已经被取走了。"

    other =
      KunmingBook.run(empty, %{
        verb: "tear",
        trailing: "book1 pages",
        room_id: "kunming:shufan",
        item: book,
        instance: b
      })

    assert current(other).inventory == []
    assert vision(other) =~ "{npc}一下把经书撕得粉碎。"
  end

  test "静态食物、酒袋/茶碗液体与鸡腿骨头变身", %{world: world} do
    assert item(world, "baozi").meta.food_remaining == 3
    assert item(world, "huasheng").meta.food_remaining == 1
    assert item(world, "niurou").meta.food_remaining == 3

    jitui = item(world, "jitui")
    assert jitui.meta.food_remaining == 4
    assert jitui.meta.finish_eat_to == "kunming:jitui_bone"
    bone = item(world, "jitui_bone")
    assert bone.name == "啃得精光的鸡腿骨头"
    assert bone.meta.weight == 150

    jiudai = item(world, "jiudai").meta
    assert jiudai.max_liquid == 15
    assert jiudai.liquid.type == "alcohol"
    assert jiudai.liquid.remaining == 15
    assert jiudai.liquid.drunk_apply == 3

    wan = item(world, "wan").meta
    assert wan.max_liquid == 4
    assert wan.liquid.type == "tea"
    assert wan.liquid.name == "茶水"
    assert wan.liquid.remaining == 4
    assert wan.liquid.drunk_supply == 0

    last_bite = inst("jitui-1", "kunming:jitui", %{"food_remaining" => 1})
    p = player(inventory: [last_bite], vitals: %{Vitals.new() | food: 0})
    result = EatCommand.run(conn(p), %{"item_name" => "烤鸡腿"})
    assert [left] = current(result).inventory
    assert left.id == "jitui-1"
    assert left.item_id == "kunming:jitui_bone"
  end
end
