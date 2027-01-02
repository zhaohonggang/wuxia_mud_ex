defmodule Kantele.World.XueshanCommentsTest do
  @moduledoc """
  #33 `data/world/xueshan.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.Npc.Guarder
  alias Kantele.World.{ItemDrinks, Items, Loader, NpcInit, RoomActionHandlers}
  alias Kantele.World.RoomActions.Xueshan.Chanshi.Turn
  alias Kantele.World.Trap.{XueshanBieyuan, XueshanFamilyGuard, XueshanShenghu}

  defp player(opts \\ []) do
    %Character{
      id: "player:xueshan",
      name: "测试玩家",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "xueshan:shenghu"),
      attributes: %{},
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        family: Keyword.get(opts, :family, nil),
        stats: Stats.new(),
        vitals: Keyword.get(opts, :vitals, %Vitals{}),
        combat: Keyword.get(opts, :combat, %Combat{}),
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

  setup_all do
    world = Kantele.World.TestWorld.load()
    Items.put("xueshan:cha", item(world, "cha"))
    %{world: world}
  end

  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "xueshan:#{key}"))
  defp item(world, key), do: Enum.find(world.items, &(&1.id == "xueshan:#{key}"))
  defp character_by_name(world, name), do: Enum.find(world.characters, &(&1.name == name))

  defp spawn_room_id(c) do
    case Map.get(c.meta, :combat_config) do
      %{spawn_room_id: room_id} -> room_id
      _ -> Map.get(c.meta, :spawn_room_id)
    end
  end

  defp xueshan_seng_bing(world) do
    Enum.find(world.characters, fn c ->
      c.name == "守寺僧兵" and String.starts_with?(to_string(spawn_room_id(c) || ""), "xueshan:")
    end) || character_by_name(world, "守寺僧兵")
  end

  defp xueshan_xiaoer2(world) do
    Enum.find(world.characters, fn c ->
      c.name == "店小二" and spawn_room_id(c) == "xueshan:kedian"
    end) || character_by_name(world, "店小二")
  end

  test "chanshi do_turn 注册与参数校验" do
    assert {:ok, {Turn, :run}} = RoomActionHandlers.lookup("xueshan:chanshi", "do_turn")

    c = conn(player(room_id: "xueshan:chanshi"))

    assert Turn.run(c, %{verb: "turn", trailing: "other", room_id: "xueshan:chanshi"}) |> text() =~
             "你要转动什么？"

    assert Turn.run(c, %{verb: "turn", trailing: "", room_id: "xueshan:chanshi"}) |> text() =~
             "你要转动什么？"
  end

  test "shenghu 圣湖迷阵：本门派 1 步、外门派 5 步与扣精/创副作用" do
    insider = player(family: %{name: "大轮寺"})

    assert {:block, "\n雾气散开，你的眼前豁然开朗起来。\n\n",
            [{:delete_temp, "taohua/steps"}, {:force_move, "xueshan:hubian1"}]} =
             XueshanShenghu.evaluate(insider, "east")

    assert {:block, _, [{:delete_temp, "taohua/steps"}, {:force_move, "xueshan:tulu3"}]} =
             XueshanShenghu.evaluate(player(family: %{name: "血刀门"}), "south")

    outsider = player(family: %{name: "少林"})

    assert {:allow,
            [
              {:damage, "jing", 5},
              {:wound, "jing", 5},
              {:vision, _},
              {:set_temp, "taohua/steps", 1}
            ]} = XueshanShenghu.evaluate(outsider, "east")

    assert {:allow, [{:damage, "jing", 5}, {:wound, "jing", 5}, {:vision, _}]} =
             XueshanShenghu.evaluate(outsider, "north")

    near_exit = player(family: %{name: "少林"}, temp: %{"taohua/steps" => 4})

    assert {:block, "\n雾气散开，你的眼前豁然开朗起来。\n\n", effects} =
             XueshanShenghu.evaluate(near_exit, "east")

    assert {:vision, "\n突然间{npc}发现眼前的景象有些迷乱，不禁觉得头晕目眩。\n\n"} in effects
    assert {:force_move, "xueshan:hubian1"} in effects
  end

  test "cedian1 / cedian2 侧殿守卫与 bieyuan 僧兵不得东行" do
    outsider = player(family: %{name: "少林"})
    insider = player(family: %{name: "大轮寺"})

    room1 = %{
      id: "xueshan:cedian1",
      characters: %{"jiamu" => %{name: "嘉木活佛", meta: %{aliases: ["jiamu huofo"]}}}
    }

    assert {:block, "嘉木活佛说道：尔非大轮寺弟子，不能入内。\n", []} =
             XueshanFamilyGuard.evaluate(outsider, "northup", room1)

    assert {:allow, []} = XueshanFamilyGuard.evaluate(insider, "northup", room1)
    assert {:allow, []} = XueshanFamilyGuard.evaluate(outsider, "west", room1)

    assert {:allow, []} =
             XueshanFamilyGuard.evaluate(outsider, "northup", %{room1 | characters: %{}})

    room2 = %{
      id: "xueshan:cedian2",
      characters: %{"samu" => %{name: "萨木活佛", meta: %{aliases: ["samu huofo"]}}}
    }

    assert {:block, "萨木活佛说道：你非大轮寺弟子，不得入内。\n", []} =
             XueshanFamilyGuard.evaluate(outsider, "northup", room2)

    assert {:block, "", []} =
             XueshanBieyuan.evaluate(
               %{name: "守寺僧兵", meta: %{aliases: ["seng bing"]}},
               "east",
               %{}
             )

    assert {:allow, []} = XueshanBieyuan.evaluate(outsider, "east", %{})
  end

  test "shanmen guarded_exit 与葛伦布 guarder 文案落地", %{world: world} do
    shanmen = room(world, "shanmen")
    assert shanmen.behavior == "guarded_exit"
    assert shanmen.behavior_config.guard_npc == "ge lunbu"
    assert shanmen.behavior_config.guard_directions == ["north"]

    gelunbu = character_by_name(world, "葛伦布")
    assert gelunbu.meta.guarder.family == "大轮寺"
    assert gelunbu.meta.guarder.msgs.refuse_other =~ "我们大轮寺岂是由得外人随便走动地方？"
    assert gelunbu.meta.guarder.msgs.refuse_carry =~ "你背上背的是什么人？"

    assert {:deny, _} =
             Guarder.permit_pass(%{
               my_family: "大轮寺",
               guest_family: "少林",
               guest_born_family: nil,
               carried_families: [],
               msgs: gelunbu.meta.guarder.msgs
             })

    assert {:allow} =
             Guarder.permit_pass(%{
               my_family: "大轮寺",
               guest_family: "大轮寺",
               guest_born_family: "大轮寺",
               carried_families: [],
               msgs: gelunbu.meta.guarder.msgs
             })
  end

  test "seng-bing1 init 三级警告与第 31 次开战", %{world: world} do
    npc = xueshan_seng_bing(world)
    assert npc != nil
    outsider = player(family: %{name: "少林"})
    c = conn(outsider)

    assert {:vision, text} = NpcInit.init(npc, outsider, c)
    assert text =~ "你是谁？怎么闯入大轮寺来了！"
    assert text =~ "快给我速速离开，下次再看到你决不轻饶。"
    assert_received %Kalevala.Event{topic: "trap/effect"}

    warned = %{outsider | meta: %{outsider.meta | temp: %{"warned" => 1}}}
    assert {:vision, text2} = NpcInit.init(npc, warned, c)
    assert text2 =~ "喂，叫你离开，你怎么还呆在这里？"
    assert_received %Kalevala.Event{topic: "trap/effect"}

    persist = %{outsider | meta: %{outsider.meta | temp: %{"warned" => 1, "stay" => 30}}}
    assert {:vision, text3} = NpcInit.init(npc, persist, c)
    assert text3 =~ "天堂有路你不走，地狱无门你闯进来，死吧！"

    insider = %{outsider | meta: %{outsider.meta | family: %{name: "大轮寺"}}}
    assert :skip = NpcInit.init(npc, insider, c)
  end

  test "cha 奶茶 do_effect 五口饮尽与补水回气", %{world: world} do
    cha = item(world, "cha")
    assert cha.meta.remaining == 5
    assert cha.meta.drink_supply == 60

    inst = %Kalevala.World.Item.Instance{
      id: Kalevala.World.Item.Instance.generate_id(),
      item_id: "xueshan:cha",
      created_at: ~U[2026-10-18 00:00:00Z]
    }

    # 水满拒绝
    full = player(vitals: %Vitals{water: Kantele.Feature.Damage.max_water_capacity(player())})
    {:done, c} = ItemDrinks.drink(conn(full), inst, cha, full)
    assert text(c) =~ "你已经喝太多了"

    # 第一口
    c1 = player(inventory: [inst], vitals: %Vitals{qi: 100, max_qi: 500, water: 0})
    result = ItemDrinks.drink(conn(c1), inst, cha, c1)
    assert {:done, _} = result
    c2 = elem(result, 1)
    assert vision(c2) =~ "端起奶茶，“咕咚咕咚”喝了几口"
    assert c2.private.update_character.meta.vitals.water == 60
    assert c2.private.update_character.meta.vitals.qi == 150

    # 最后一口：实例销毁、播报一饮而尽
    last_inst = %{inst | meta: %{"remaining" => 1}}
    c3 = player(inventory: [last_inst], vitals: %Vitals{qi: 100, max_qi: 500, water: 0})
    c4 = elem(ItemDrinks.drink(conn(c3), last_inst, cha, c3), 1)
    assert vision(c4) =~ "将剩下的奶茶一饮而尽"
    assert c4.private.update_character.inventory == []
  end

  test "cangjingge 随机典籍、xuelian 满血拒服、xiaoer2 问候与 17 个静态 obj 落地", %{
    world: world
  } do
    cangjingge = room(world, "cangjingge")
    assert length(cangjingge.item_instances) == 3

    assert Enum.all?(cangjingge.item_instances, fn inst ->
             String.starts_with?(inst.item_id, "clone_lib:")
           end)

    turou = item(world, "turou")
    assert turou.meta.food == 50
    assert turou.meta.food_remaining == 4

    niupidai = item(world, "niupidai")
    assert niupidai.meta.liquid.remaining == 10
    assert niupidai.meta.liquid.drunk_supply == 20

    xuelian = item(world, "xuelian")
    assert xuelian.meta.only_do_effect == true
    assert xuelian.meta.effect.full_vital == "qi"
    assert xuelian.meta.effect.full_text == "你现在不用吃这宝贝！"

    xiaoer2 = xueshan_xiaoer2(world)
    assert spawn_room_id(xiaoer2) == "xueshan:kedian"
    assert length(xiaoer2.meta.greetings) == 2
    assert xiaoer2.meta.init.greet_delay == 1

    for key <- ~w(b_jiasha c_jiasha falun gangchu gushan jinlun mugun nailao niupidai
                  p_jiasha qingke_m r_jiasha senggun sengmao y_jiasha yinlun) do
      assert item(world, key) != nil, "missing xueshan:#{key}"
    end
  end
end
