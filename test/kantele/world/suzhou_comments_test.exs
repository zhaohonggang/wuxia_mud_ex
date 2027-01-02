defmodule Kantele.World.SuzhouCommentsTest do
  @moduledoc """
  #34 `data/world/suzhou.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, ItemCommand, PlayerMeta, Stats, Vitals}
  alias Kantele.SectMaster

  alias Kantele.World.{
    ItemDescHandlers,
    Items,
    Loader,
    NpcGreeting,
    RoomItemInit,
    RoomLeaveHandlers
  }

  alias Kantele.World.Trap.SuzhouKedian

  defp player(opts \\ []) do
    %Character{
      id: "player:suzhou",
      name: "测试玩家",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "suzhou:kedian"),
      attributes: %{},
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        family: Keyword.get(opts, :family, nil),
        stats: Keyword.get(opts, :stats, Stats.new()),
        vitals: Keyword.get(opts, :vitals, %Vitals{}),
        combat: Keyword.get(opts, :combat, %Combat{}),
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

    Items.put("suzhou:test_silver", %Kalevala.World.Item{
      id: "suzhou:test_silver",
      name: "白银",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{
        "is_money" => true,
        "money_id" => "silver",
        "unit" => "两",
        "combined" => true,
        "amount" => 500
      }
    })

    Items.put("suzhou:test_box", %Kalevala.World.Item{
      id: "suzhou:test_box",
      name: "慈善箱",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{"unit" => "个", "is_container" => true, "amount" => 30}
    })

    %{world: world}
  end

  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "suzhou:#{key}"))
  defp item(world, key), do: Enum.find(world.items, &(&1.id == "suzhou:#{key}"))
  defp character_by_name(world, name), do: Enum.find(world.characters, &(&1.name == name))

  defp character_by_name_and_greeting(world, name) do
    Enum.find(world.characters, fn c ->
      c.name == name and is_list(c.meta.greetings) and
        String.starts_with?(
          to_string(Map.get(c.meta.combat_config || %{}, :spawn_room_id) || ""),
          "suzhou:"
        )
    end)
  end

  defp inst(id, item_id) do
    %Instance{id: id, item_id: item_id, created_at: ~U[2026-10-18 00:00:00Z]}
  end

  test "四门告示 handler 与沧浪亭楹联落地", %{world: world} do
    for id <- ~w(beimen dongmen nanmen ximen) do
      assert {:ok, {ItemDescHandlers.FingerDKiller, :run}} =
               ItemDescHandlers.lookup("suzhou:" <> id, "finger_d_killer")
    end

    canlangting = room(world, "canlangting")
    lian = canlangting.item_desc["lian"] || canlangting.item_desc[:lian]
    assert lian =~ "清"
    assert lian =~ "风"
    assert lian =~ "明"
    assert lian =~ "月"
    assert lian =~ "本"
    assert lian =~ "无"
    assert lian =~ "价"
    assert lian =~ "近"
    assert lian =~ "水"
    assert lian =~ "远"
    assert lian =~ "山"
    assert lian =~ "皆"
    assert lian =~ "情"
    refute lian =~ "舞"
  end

  test "客店 valid_leave：未付房租禁上楼、已付房租禁west离开", %{world: world} do
    kedian = room(world, "kedian")
    conditions = Enum.map(kedian.exit_vetoes, &Map.get(&1, :condition))
    assert Enum.any?(conditions, &String.contains?(&1, "suzhou_kedian(me, dir)"))

    assert {:block, "店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！\n", []} = SuzhouKedian.evaluate(player(), "up")

    assert {:block, "店小二跑到门边拦住：客官已经付了银子，怎麽不住店就走了呢！\n旁人还以为小店伺候不周呢！\n", []} =
             SuzhouKedian.evaluate(player(temp: %{"rent_paid" => 1}), "west")

    assert {:allow, []} = SuzhouKedian.evaluate(player(temp: %{"rent_paid" => 1}), "up")
    assert {:allow, []} = SuzhouKedian.evaluate(player(), "west")
    assert {:allow, []} = SuzhouKedian.evaluate(player(), "east")
  end

  test "客店二楼 kedian3 离开 out 删除 rent_paid" do
    assert "suzhou:kedian3" in RoomLeaveHandlers.rooms()

    c = conn(player(temp: %{"rent_paid" => 1}))
    result = RoomLeaveHandlers.run(c, "suzhou:kedian3", "out")
    refute Map.has_key?(current(result).meta.temp || %{}, "rent_paid")
  end

  test "公子哥问候仅对女性玩家随机播两句之一", %{world: world} do
    gongzi = character_by_name(world, "公子哥")
    assert gongzi != nil
    assert gongzi.meta.init.greet_delay == 1
    assert length(gongzi.meta.greetings) == 2

    male = player(env: %{gender: "男性"})
    assert :skip = NpcGreeting.greet(gongzi, male)

    female = player(env: %{gender: "女性"})
    results = for _ <- 1..12, do: NpcGreeting.greet(gongzi, female)

    assert Enum.all?(results, fn
             {:say, [line]} ->
               String.contains?(line, "公子哥") and String.contains?(line, "{name}") and
                 String.contains?(line, "{respect}") and
                 (String.contains?(line, "陪我玩玩可好？") or String.contains?(line, "乐乐去？"))

             _ ->
               false
           end)

    assert Enum.any?(results, fn {:say, [l]} -> String.contains?(l, "陪我玩玩可好？") end)
    assert Enum.any?(results, fn {:say, [l]} -> String.contains?(l, "乐乐去？") end)
  end

  test "老夫子 accept_object 收费授 mark/朱2 与 recognize_apprentice 消耗", %{world: world} do
    jiaoxi = character_by_name(world, "老夫子")
    assert jiaoxi != nil
    assert jiaoxi.meta.accept != nil
    assert jiaoxi.meta.teach.recognize.profile == "suzhou_jiaoxi"
    assert jiaoxi.meta.teach.recognize.mark == "mark/朱2"

    p = player()
    silver = inst("suzhou-silver-1", "suzhou:test_silver")
    c = conn(p)

    result =
      Kantele.World.SuzhouJiaoxiAccept.handle(
        c,
        jiaoxi,
        silver,
        %{npc_room_id: "suzhou:shuyuan", reply_to: self()},
        "测试玩家"
      )

    assert vision(result) =~ "老夫子同意指点{npc}一些读书写字的问题。"

    assert_received %Kalevala.Event{
      topic: "give_character_object/result",
      data: %{ok: true, temp_add: %{"mark/朱2" => 10}}
    }

    # mark/朱2 为 0 时拒绝授艺；有标记时放行并消耗 1 点。
    assert {:error, _} = SectMaster.teachable?(jiaoxi, p, "literate")
    paid = %{p | meta: %{p.meta | temp: %{"mark/朱2" => 3}}}

    assert {:unlock, _, _, [{:add_temp, "mark/朱2", -1}]} =
             SectMaster.teachable?(jiaoxi, paid, "literate")
  end

  test "慈善箱捐款与 init 闪光", %{world: world} do
    box_def = item(world, "box")
    assert box_def.meta.amount == 30
    assert box_def.meta.is_container == true

    silvers = for i <- 1..5, do: inst("suzhou-s-#{i}", "suzhou:test_silver")
    box = inst("suzhou-box", "suzhou:test_box")
    p = player(inventory: silvers ++ [box], family: %{beggarlvl: 5})
    c = conn(p)
    result = ItemCommand.put(c, %{"item" => "5 白银", "target" => "慈善箱"})
    assert vision(result) =~ "{npc}将一两白银放进慈善箱。"
    updated = current(result)
    refute Enum.any?(updated.inventory, &(&1.item_id == "suzhou:test_silver"))
    assert Map.get(updated.meta.family, :beggarlvl) == 4
    assert Enum.find(updated.inventory, &(&1.id == "suzhou-box")).meta.amount == 35

    # init() 闪光：combat_exp <= -500 且 amount >= 10 且掷骰命中
    box_inst = inst("suzhou-room-box", "suzhou:test_box")
    box_inst = %{box_inst | meta: %{"amount" => 30}}
    poor = player(stats: %Stats{combat_exp: -600}, env: %{gender: "男性"})
    c2 = conn(poor, %{charity_box_roll: 1})
    sparkle = RoomItemInit.charity_box_sparkle(c2, "suzhou:zijinan", box_inst, poor)
    assert text(sparkle) =~ "你忽然看到慈善箱里有什麽东西在闪闪发光！"
    assert current(sparkle).meta.stats.combat_exp == -599

    c3 = conn(poor, %{charity_box_roll: 2})
    assert text(RoomItemInit.charity_box_sparkle(c3, "suzhou:zijinan", box_inst, poor)) == ""
  end

  test "静态食物余量、汤液、NPC 问候与 obj 落地", %{world: world} do
    assert item(world, "doufu").meta.food_remaining == 10
    assert item(world, "huotui").meta.food_remaining == 10
    assert item(world, "potato").meta.food_remaining == 20
    assert item(world, "xianggu").meta.food_remaining == 10
    assert item(world, "xiaren").meta.food_remaining == 8

    soup = item(world, "soup")
    assert soup.meta.max_liquid == 4
    assert soup.meta.liquid.remaining == 12
    assert soup.meta.liquid.drunk_supply == 20

    yayifu = item(world, "yayifu")
    assert yayifu.meta.armor == 5

    for name <- ~w(丫环 尼姑 小贩) do
      npc = character_by_name_and_greeting(world, name)
      assert npc != nil, "missing suzhou greeting NPC #{name}"
      assert length(npc.meta.greetings) >= 1
    end

    assert character_by_name(world, "药铺伙计").meta.goods != nil
    assert character_by_name(world, "甄有庆").meta.title == "知府师爷"
    wang = character_by_name(world, "王合计")
    assert wang.meta.title == "当铺老板"
    assert wang.meta.death_msg == "\\n{npc}死了。\\n"
    assert Kantele.Character.CombatEvent.death_broadcast(wang) == "\n王合计死了。\n"
  end
end
