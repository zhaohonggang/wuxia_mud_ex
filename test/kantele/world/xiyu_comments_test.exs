defmodule Kantele.World.XiyuCommentsTest.FakeRoom do
  use GenServer

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl true
  def init({room_id, opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{
         id: room_id,
         name: Keyword.get(opts, :name, room_id),
         flags: Keyword.get(opts, :flags, []),
         exits: Keyword.get(opts, :exits, [])
       },
       private: %{
         characters: Keyword.get(opts, :characters, []),
         item_instances: Keyword.get(opts, :item_instances, [])
       }
     }}
  end
end

defmodule Kantele.World.XiyuCommentsTest do
  @moduledoc """
  #54 `data/world/xiyu.comments.txt`（904 行 / 57 块）清理回归测试。
  
  覆盖：南疆/沙漠/天山脚 valid_leave 迷阵、客店房租清除、日月后洞石桌移动与取鼎、
  丝路爬沙山、天山跳深涧、阿凡提/采花子/维吾尔少女收受、官兵 killer 开战与采花子
  marks/花 清零、冬不拉/伊犁马/火折/毒蛇胆私有动词、三笑逍遥散与清心散 do_effect。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.World
  alias Kantele.World.{ItemActionHandlers, Items, Loader, Room, RoomActionHandlers}
  alias Kantele.World.ItemActions
  alias Kantele.World.ItemEats
  alias Kantele.World.NpcInit.Xiyu, as: XiyuNpcInit
  alias Kantele.World.RoomActions.Xiyu.Houdong, as: HoudongActions
  alias Kantele.World.RoomActions.Xiyu.Silk3.Climb, as: Silk3Climb
  alias Kantele.World.RoomActions.Xiyu.Tianroad.Jump, as: TianroadJump
  alias Kantele.World.RoomLeaveHandlers
  alias Kantele.World.SingletonItems
  alias Kantele.World.Trap
  alias Kantele.World.Trap.{XiyuNanjiang, XiyuShamo, XiyuShanjiao}

  @zone "xiyu"
  @houdong "xiyu:houdong"
  @silk3 "xiyu:silk3"
  @tianroad3 "xiyu:tianroad3"
  @tianroad4 "xiyu:tianroad4"
  @nanjiang "xiyu:nanjiang"
  @shamo1 "xiyu:shamo1"
  @shamo10 "xiyu:shamo10"
  @shanjiao "xiyu:shanjiao"

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    SingletonItems.reset()
    Items.put("clone_lib:swmuding", item("clone_lib:swmuding", "神木王鼎"))
    Items.put("xiyu:fire", item("xiyu:fire", "火折", %{fire_count: 10, fire_source: true}))
    Items.put("xiyu:shoutao", item("xiyu:shoutao", "金丝手套", %{armor_type: "hands"}))
    Items.put("xiyu:dongbula", item("xiyu:dongbula", "冬不拉"))
    Items.put("xiyu:horse", item("xiyu:horse", "伊犁马"))
    Items.put("xiyu:shedan", item("xiyu:shedan", "毒蛇胆"))
    Items.put("xiyu:sanxiaosan", item("xiyu:sanxiaosan", "三笑逍遥散"))
    Items.put("xiyu:xxqingxin_san", item("xiyu:xxqingxin_san", "清心散"))
    Items.put("xiyu:wood", item("xiyu:wood", "干柴", %{fire_to: "xiyu:huodui"}))
    Items.put("xiyu:shachongke", item("xiyu:shachongke", "沙虫壳"))
    Items.put("clone_lib:items.money", currency("clone_lib:items.money", 6000))

    for room_id <- [
          @houdong,
          @silk3,
          @tianroad3,
          @tianroad4,
          @nanjiang,
          @shamo1,
          @shamo10,
          @shanjiao
        ] do
      start_supervised!(
        Supervisor.child_spec(
          {Kantele.World.XiyuCommentsTest.FakeRoom, {room_id, name: room_id}},
          id: String.to_atom("xiyu_fake_#{room_id}")
        )
      )
    end

    :ok
  end

  # ---- 工具 ------------------------------------------------------------

  defp item(id, name, meta \\ %{}) do
    key = id |> String.split(":") |> List.last()
    meta = Map.put_new(meta, :aliases, [key])
    %Kalevala.World.Item{id: id, name: name, meta: meta, callback_module: Kantele.World.Item}
  end

  defp currency(id, amount) do
    item(id, "白银", %{"is_money" => true, "amount" => amount, "money_id" => "silver"})
  end

  defp inst(id, item_id, meta \\ %{}) do
    item_def =
      case Items.get(item_id) do
        {:ok, found} -> found
        _ -> item(item_id, item_id |> String.split(":") |> List.last())
      end

    %Instance{id: id, item_id: item_id, item: item_def, meta: meta}
  end

  defp conn(opts \\ []) do
    room_id = Keyword.get(opts, :room_id, @houdong)

    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:test-xiyu"),
      name: Keyword.get(opts, :name, "测试玩家"),
      pid: Keyword.get(opts, :pid),
      room_id: room_id,
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals:
          Keyword.get(opts, :vitals, %Vitals{
            qi: 500,
            max_qi: 500,
            jing: 500,
            max_jing: 500,
            water: 100,
            food: 100,
            neili: 100
          }),
        stats: Keyword.get(opts, :stats, %Stats{str: 30}),
        combat: Keyword.get(opts, :combat, %Combat{}),
        temp: Keyword.get(opts, :temp, %{}),
        family: Keyword.get(opts, :family, %{})
      }
    }

    %Conn{
      character: character,
      private: %Conn.Private{room: %Room{id: room_id}, channel_changes: []},
      session: Keyword.get(opts, :session, %{}),
      output: []
    }
  end

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %{data: text} when is_binary(text) -> [text]
      _ -> []
    end)
    |> Enum.join()
  end

  defp channel_text(conn) do
    (conn.private.channel_changes || [])
    |> Enum.flat_map(fn
      {:publish, _channel, %Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp loaded_char(world, key) do
    characters = Enum.find(world.zones, &(&1.id == @zone)) |> Map.get(:characters)
    Map.get(characters, key) || Map.get(characters, to_string(key))
  end

  defp loaded_item(world, key) do
    Enum.find(world.items, &(&1.id == "#{@zone}:#{key}"))
  end

  defp loaded_room(world, key) do
    Enum.find(world.rooms, &(&1.id == "#{@zone}:#{key}"))
  end

  defp gloves_combat do
    %Combat{
      equipped: %{
        hands: %{name: "金丝手套", item_id: "xiyu:shoutao"}
      }
    }
  end

  # ---- UCL / loader 数据 ----

  test "UCL 收受规则、陷阱标记、物品动作与 only_do_effect 正确加载", %{world: world} do
    assert [%{kind: "xiyu_maolv"}] = loaded_char(world, :afanti).meta.accept
    assert [%{kind: "xiyu_caihua"}] = loaded_char(world, :caihua).meta.accept
    assert [%{kind: "xiyu_shaonv_rent", min: 5000}] = loaded_char(world, :shaonv).meta.accept
    assert loaded_char(world, :shachong).meta.death_msg == "{npc}冒出一股绿水，死了。\\n"

    assert loaded_item(world, :sanxiaosan).name == "三笑逍遥散"
    assert loaded_item(world, :sanxiaosan).meta.only_do_effect == true
    assert loaded_item(world, :sanxiaosan).meta.poison_type == "sanxiao_poison"
    assert loaded_item(world, :xxqingxin_san).meta.only_do_effect == true
    assert loaded_item(world, :fire).meta.no_light =~ "点火折"

    assert [%{verb: "play", handler: "do_play_dongbula"}] =
             loaded_item(world, :dongbula).meta.actions

    assert [%{verb: "ride", handler: "do_ride_horse"}] = loaded_item(world, :horse).meta.actions
    assert [%{verb: "eat", handler: "do_eat_shedan"}] = loaded_item(world, :shedan).meta.actions

    fire_actions = loaded_item(world, :fire).meta.actions
    assert Enum.any?(fire_actions, &(&1.verb == "dian" and &1.handler == "do_light_fire"))
    assert Enum.any?(fire_actions, &(&1.verb == "light" and &1.handler == "do_light_fire"))

    assert loaded_room(world, :houdong).item_desc["desk"] == %{"kind" => "look_desk"}
  end

  test "handler 注册齐全" do
    assert {:ok, {HoudongActions, :run_move}} = RoomActionHandlers.lookup(@houdong, "do_move")
    assert {:ok, {HoudongActions, :run_pick}} = RoomActionHandlers.lookup(@houdong, "do_pick")
    assert {:ok, {Silk3Climb, :run}} = RoomActionHandlers.lookup(@silk3, "do_climb")
    assert {:ok, {TianroadJump, :run}} = RoomActionHandlers.lookup(@tianroad3, "do_jump")
    assert {:ok, {TianroadJump, :run}} = RoomActionHandlers.lookup(@tianroad4, "do_jump")

    assert {:ok, {ItemActions.XiyuDongbula, :run}} = ItemActionHandlers.lookup("do_play_dongbula")
    assert {:ok, {ItemActions.XiyuHorse, :run}} = ItemActionHandlers.lookup("do_ride_horse")
    assert {:ok, {ItemActions.XiyuFire, :run}} = ItemActionHandlers.lookup("do_light_fire")
    assert {:ok, {ItemActions.XiyuShedan, :run}} = ItemActionHandlers.lookup("do_eat_shedan")
  end

  # ---- 沙漠迷阵 ----

  test "南疆 water == 0 → 昏迷送天山脚下" do
    c = conn(vitals: %Vitals{water: 0})
    assert {:block, "", effects} = XiyuNanjiang.evaluate(c.character, "north")

    assert effects == [
             {:text, "你已经感到不行了，冥冥中你觉得有人把你抬到天山脚下。\n"},
             {:force_move, @shanjiao},
             {:faint}
           ]
  end

  test "南疆 water <= 20 → 眼冒金星且 water 归零" do
    c = conn(vitals: %Vitals{water: 15})

    case XiyuNanjiang.evaluate(c.character, "north") do
      {:block, "", effects} ->
        assert [{:text, "你过于缺水，眼冒金星。\n"}, {:set_vitals, %{water: 0}} | _] = effects

      {:allow, effects} ->
        assert [{:text, "你过于缺水，眼冒金星。\n"}, {:set_vitals, %{water: 0}} | _] = effects
    end
  end

  test "南疆非玩家跳过迷阵" do
    npc = %{id: "xiyu:shachong", meta: %{}}
    assert {:allow, []} = XiyuNanjiang.evaluate(npc, "north")
  end

  test "shamo1 east 走满三次 → 出沙漠到 silk4；shamo10 west 走满三次 → gebi" do
    c2 = conn(temp: %{"out_shamo" => 2})
    assert {:block, "", effects} = XiyuShamo.evaluate(c2.character, "east", %Room{id: @shamo1})

    assert effects == [
             {:set_temp, "out_shamo", 3},
             {:force_move, "xiyu:silk4"},
             {:text, "你累得半死，终於走出了沙漠。\n"}
           ]

    c3 = conn(temp: %{"out_shamo" => -2})
    assert {:block, "", effects} = XiyuShamo.evaluate(c3.character, "west", %Room{id: @shamo10})

    assert effects == [
             {:set_temp, "out_shamo", -3},
             {:force_move, "baituo:gebi"},
             {:text, "你累得半死，终於走出了沙漠。\n"}
           ]
  end

  test "shamo1 east 未达阈值 → out_shamo 递增且继续沙漠迷阵" do
    c =
      conn(
        temp: %{"out_shamo" => 0},
        vitals: %Vitals{qi: 500, max_qi: 500, jing: 500, max_jing: 500, water: 100, food: 100}
      )

    assert {:block, "", effects} = XiyuShamo.evaluate(c.character, "east", %Room{id: @shamo1})
    assert [{:set_temp, "out_shamo", 1}, {:set_vitals, %{water: w, food: f}} | _] = effects
    assert w < 100 and w >= 0
    assert f < 100 and f >= 0

    assert Enum.any?(effects, fn
             {:force_move, "xiyu:shamo" <> _} -> true
             _ -> false
           end)
  end

  test "shamo qi/jing 不足 → 昏迷送天山脚下" do
    c = conn(vitals: %Vitals{qi: 1, max_qi: 500, jing: 500, max_jing: 500, water: 100, food: 100})

    assert {:block, "", effects} =
             XiyuShamo.evaluate(c.character, "east", %Room{id: "xiyu:shamo5"})

    assert {:text, "你已经感到不行了，冥冥中你觉得有人把你抬到天山脚下。\n"} in effects
    assert {:force_move, @shanjiao} in effects
    assert {:faint} in effects
  end

  test "shanjiao 仅禁止非玩家往 southwest" do
    assert {:block, "", []} =
             XiyuShanjiao.evaluate(%{id: "xiyu:shachong", meta: %{}}, "southwest")

    assert {:allow, []} = XiyuShanjiao.evaluate(conn().character, "southwest")
    assert {:allow, []} = XiyuShanjiao.evaluate(%{id: "xiyu:shachong", meta: %{}}, "up")
  end

  test "Trap.dispatch 识别 UCL 中的三个 xiyu_* 标记", %{world: world} do
    nanjiang_room = loaded_room(world, :nanjiang)

    assert {:block, "", effects} =
             Trap.dispatch(nanjiang_room, conn(vitals: %Vitals{water: 0}).character, "north")

    assert {:force_move, @shanjiao} in effects

    shamo_room = loaded_room(world, :shamo1)

    assert {:block, "", effects} =
             Trap.dispatch(shamo_room, conn(temp: %{"out_shamo" => 2}).character, "east")

    assert {:force_move, "xiyu:silk4"} in effects

    shanjiao_room = loaded_room(world, :shanjiao)

    assert {:block, "", []} =
             Trap.dispatch(shanjiao_room, %{id: "xiyu:shachong", meta: %{}}, "southwest")
  end

  test "kedian3 出房清除 rent_paid" do
    assert "xiyu:kedian3" in RoomLeaveHandlers.rooms()
    c = conn(temp: %{"rent_paid" => 1})

    assert RoomLeaveHandlers.run(c, "xiyu:kedian3", "out").private.update_character.meta.temp ==
             %{}
  end

  # ---- houdong / silk3 / tianroad ----

  test "houdong move desk：参数错误、已移开、无金丝手套致死、戴手套成功" do
    c = conn()

    assert out_text(HoudongActions.run_move(c, %{trailing: "chair", room_id: @houdong})) ==
             "你想移动什么？\n"

    moved = conn(temp: %{"move" => 1})

    assert out_text(HoudongActions.run_move(moved, %{trailing: "desk", room_id: @houdong})) ==
             "你已经将石桌移开了！\n"

    death = HoudongActions.run_move(c, %{trailing: "desk", room_id: @houdong})
    assert channel_text(death) =~ "试图将石桌移开"

    ok =
      HoudongActions.run_move(conn(combat: gloves_combat()), %{
        trailing: "desk",
        room_id: @houdong
      })

    assert HoudongActions.moved?(ok.private.update_character) == true
    assert channel_text(ok) == "{npc}轻轻地将石桌移开！\n"
  end

  test "houdong pick：未移桌、已取走、无手套致死、戴手套取鼎" do
    c = conn()

    assert out_text(
             HoudongActions.run_pick(c, %{trailing: "mu ding from desk", room_id: @houdong})
           ) ==
             "你要拿什么？桌子上没什么好拿的！\n"

    moved = conn(temp: %{"move" => 1})
    death = HoudongActions.run_pick(moved, %{trailing: "mu ding from desk", room_id: @houdong})
    assert channel_text(death) =~ "一只赤蝎跳了出来"

    SingletonItems.register("clone_lib:swmuding", %{id: "player:other", name: "别人"})

    taken =
      HoudongActions.run_pick(
        conn(temp: %{"move" => 1}, combat: gloves_combat()),
        %{trailing: "mu ding from desk", room_id: @houdong}
      )

    assert out_text(taken) == "神木王鼎已经被人拿走了！看来你来晚了！\n"

    SingletonItems.reset()

    ok =
      HoudongActions.run_pick(
        conn(temp: %{"move" => 1}, combat: gloves_combat()),
        %{trailing: "mu ding from desk", room_id: @houdong}
      )

    assert SingletonItems.taken?("clone_lib:swmuding") == true
    assert channel_text(ok) =~ "丝毫无伤地将神木王鼎取了出来！"
    assert Enum.any?(ok.private.update_character.inventory, &(&1.item_id == "clone_lib:swmuding"))
  end

  test "silk3 climb mount → 爬上沙山并两条广播" do
    assert Silk3Climb.run(conn(room_id: @silk3), %{trailing: "other", room_id: @silk3}) ==
             :not_handled

    result = Silk3Climb.run(conn(room_id: @silk3), %{trailing: "mount", room_id: @silk3})
    assert result.private.update_character.room_id == "xiyu:shashan"
    assert channel_text(result) =~ "测试玩家吭吃吭吃向沙山上爬去。\n"
    assert channel_text(result) =~ "测试玩家从沙山下爬了上来，粘了一身沙子。\n"
  end

  test "tianroad3/4 jump valley：dodge < 150 坠崖，>= 150 跳到对岸" do
    c = conn(room_id: @tianroad3, stats: %Stats{con: 20, skills: %{"dodge" => 100}})

    assert out_text(TianroadJump.run(c, %{trailing: "tree", room_id: @tianroad3})) ==
             "你要往哪跳？\n"

    fail = TianroadJump.run(c, %{trailing: "valley", room_id: @tianroad3})
    assert fail.private.update_character.room_id == @shanjiao
    assert channel_text(fail) =~ "朝着对面的山崖跳了过去"
    assert channel_text(fail) =~ "突然听得「砰」的一声"

    ok =
      TianroadJump.run(
        conn(room_id: @tianroad3, stats: %Stats{con: 20, skills: %{"dodge" => 150}}),
        %{trailing: "valley", room_id: @tianroad3}
      )

    assert ok.private.update_character.room_id == @tianroad4
    assert channel_text(ok) =~ "测试玩家从对面的山崖上跳了过来。\n"

    back =
      TianroadJump.run(
        conn(room_id: @tianroad4, stats: %Stats{con: 20, skills: %{"dodge" => 160}}),
        %{trailing: "valley", room_id: @tianroad4}
      )

    assert back.private.update_character.room_id == @tianroad3
  end

  # ---- NPC accept / init ----

  test "阿凡提 score < 100 收毛驴加阅历，score >= 100 只致谢" do
    parent = self()
    data = %{reply_to: parent, from_score: 50, from_gender: "男性"}

    assert :ok =
             World.XiyuAfantiAccept.handle(
               conn(),
               %Kalevala.Character{},
               inst("i1", "mao lv"),
               data,
               "测试玩家"
             )

    assert_receive %Event{
      topic: "give_character_object/result",
      data: %{ok: true, stats_delta: %{score: bonus}}
    }

    assert bonus in 15..29

    data2 = %{reply_to: parent, from_score: 150}

    assert :ok =
             World.XiyuAfantiAccept.handle(
               conn(),
               %Kalevala.Character{},
               inst("i2", "mao lv"),
               data2,
               "测试玩家"
             )

    assert_receive %Event{topic: "give_character_object/result", data: %{ok: true, message: msg}}
    refute msg =~ "你的江湖阅历提高了"
  end

  test "采花子：非星宿派拒绝，星宿派送非钱币置 marks/花，送钱币不置位" do
    parent = self()
    npc = %Kalevala.Character{name: "采花子", room_id: @houdong}

    assert %Conn{} =
             World.XiyuCaihuaAccept.handle(
               conn(),
               npc,
               inst("i1", "xiyu:hamigua"),
               %{reply_to: parent, from_family_name: {}, from_gender: "男性"},
               "测试玩家"
             )

    assert_receive %Event{topic: "give_character_object/result", data: %{ok: true}}
    refute_receive %Event{topic: "give_character_object/result", data: %{temp_set: _}}

    assert %Conn{} =
             World.XiyuCaihuaAccept.handle(
               conn(),
               npc,
               inst("i2", "xiyu:hamigua"),
               %{reply_to: parent, from_family_name: "星宿派", from_gender: "女性"},
               "测试玩家"
             )

    assert_receive %Event{
      topic: "give_character_object/result",
      data: %{ok: true, temp_set: %{"marks/花" => 1}}
    }

    assert %Conn{} =
             World.XiyuCaihuaAccept.handle(
               conn(),
               npc,
               inst("i3", "clone_lib:items.money"),
               %{reply_to: parent, from_family_name: "星宿派", from_gender: "男性"},
               "测试玩家"
             )

    assert_receive %Event{topic: "give_character_object/result", data: %{ok: true}}
    refute_receive %Event{topic: "give_character_object/result", data: %{temp_set: _}}
  end

  test "维吾尔少女 >= 5000 房租置 rent_paid，低于则拒收" do
    parent = self()

    assert :ok =
             World.XiyuShaonvAccept.handle(
               conn(),
               %Kalevala.Character{},
               inst("i1", "clone_lib:items.money"),
               %{reply_to: parent},
               "测试玩家"
             )

    assert_receive %Event{
      topic: "give_character_object/result",
      data: %{ok: true, temp_set: %{"rent_paid" => 1}}
    }

    Items.put("clone_lib:items.money", currency("clone_lib:items.money", 4999))

    assert :ok =
             World.XiyuShaonvAccept.handle(
               conn(),
               %Kalevala.Character{},
               inst("i2", "clone_lib:items.money"),
               %{reply_to: parent},
               "测试玩家"
             )

    assert_receive %Event{topic: "give_character_object/result", data: %{ok: false}}
  end

  test "NpcInit.Xiyu：采花子 reset marks/花 = 0，官兵遇 killer 不崩" do
    assert XiyuNpcInit.init(
             %Kalevala.Character{id: "xiyu:caihua", name: "采花子"},
             conn(pid: self()).character,
             conn()
           ) == :skip

    assert_receive %Event{topic: "trap/effect", data: %{effects: [{:set_temp, "marks/花", 0}]}}

    assert XiyuNpcInit.init(
             %Kalevala.Character{id: "xiyu:bing", name: "官兵"},
             conn(pid: self()).character,
             conn()
           ) == :skip
  end

  # ---- 物品私有动词与 only_do_effect ----

  test "冬不拉：id 不符 :not_handled，未手持提示，手持后开忙并播歌词" do
    dongbula = item("xiyu:dongbula", "冬不拉")
    inst = inst("i-db", "xiyu:dongbula")

    assert ItemActions.XiyuDongbula.run(conn(), %{
             trailing: "guitar",
             item: dongbula,
             room_id: @houdong
           }) ==
             :not_handled

    c =
      ItemActions.XiyuDongbula.run(conn(), %{
        trailing: "dongbula",
        item: dongbula,
        room_id: @houdong
      })

    assert out_text(c) == "你必须把冬不拉拿在手中。\n"

    handed = conn(combat: %Combat{equipped: %{handing: %{name: "冬不拉"}}})

    ok =
      ItemActions.XiyuDongbula.run(handed, %{
        trailing: "dongbula",
        item: dongbula,
        instance: inst,
        room_id: @houdong
      })

    assert channel_text(ok) =~ "弹起冬不拉"
    assert Combat.busy?(ok.private.update_character.meta.combat)
  end

  test "伊犁马：首次骑乘播报置位，再骑提示已在马上" do
    horse = item("xiyu:horse", "伊犁马")
    c = ItemActions.XiyuHorse.run(conn(), %{trailing: "horse", item: horse, room_id: @houdong})
    assert out_text(c) == "你战战兢兢爬上马背。还好，别人没看出来。\n"
    assert channel_text(c) =~ "翻身上马。\n"
    assert c.private.update_character.meta.temp["marks/骑"] == 1

    again =
      ItemActions.XiyuHorse.run(
        conn(temp: %{"marks/骑" => 1}),
        %{trailing: "horse", item: horse, room_id: @houdong}
      )

    assert out_text(again) == "你已经骑在马上了。\n"
  end

  test "火折：无参/找不到目标/不可点/点燃消耗 fire_count 并用尽销毁" do
    fire = item("xiyu:fire", "火折")
    inst_f = inst("i-fire", "xiyu:fire", %{"fire_count" => 2})

    assert out_text(
             ItemActions.XiyuFire.run(conn(), %{
               trailing: "",
               item: fire,
               instance: inst_f,
               room_id: @houdong
             })
           ) ==
             "你要点什么东西？\n"

    assert out_text(
             ItemActions.XiyuFire.run(conn(), %{
               trailing: "nothing",
               item: fire,
               instance: inst_f,
               room_id: @houdong
             })
           ) ==
             "你身上和附近没有这样东西啊。\n"

    Items.put("xiyu:hamigua", item("xiyu:hamigua", "哈密瓜"))
    melon_inst = inst("i-melon", "xiyu:hamigua")
    c_melon = conn(inventory: [inst_f, melon_inst])

    assert out_text(
             ItemActions.XiyuFire.run(c_melon, %{
               trailing: "哈密瓜",
               item: fire,
               instance: inst_f,
               room_id: @houdong
             })
           ) ==
             "这东西看上去没什么好点的。\n"

    wood_inst = inst("i-wood", "xiyu:wood")
    c_wood = conn(inventory: [inst_f, wood_inst])

    lit =
      ItemActions.XiyuFire.run(c_wood, %{
        trailing: "干柴",
        item: fire,
        instance: inst_f,
        room_id: @houdong
      })

    assert out_text(lit) =~ "你用干柴点燃了一堆篝火"

    assert Enum.find(lit.private.update_character.inventory, &(&1.id == "i-fire")).meta[
             "fire_count"
           ] == 1

    last_inst = inst("i-fire", "xiyu:fire", %{"fire_count" => 1})
    c_last = conn(inventory: [last_inst, wood_inst])

    exhausted =
      ItemActions.XiyuFire.run(c_last, %{
        trailing: "干柴",
        item: fire,
        instance: last_inst,
        room_id: @houdong
      })

    assert out_text(exhausted) =~ "你把火折用完，随手扔到了一边。"
    refute Enum.any?(exhausted.private.update_character.inventory, &(&1.id == "i-fire"))
  end

  test "毒蛇胆 eat → 你找死啊；id 不符 :not_handled" do
    shedan = item("xiyu:shedan", "毒蛇胆")

    assert out_text(ItemActions.XiyuShedan.run(conn(), %{trailing: "shedan", item: shedan})) ==
             "你找死啊。\n"

    assert ItemActions.XiyuShedan.run(conn(), %{trailing: "hamigua", item: shedan}) ==
             :not_handled
  end

  test "清心散 do_effect：清 xx_poison 并销毁实例" do
    c =
      conn(
        inventory: [inst("i-qx", "xiyu:xxqingxin_san")],
        session: %{"conditions" => %{"xx_poison" => 10}}
      )

    assert {:done, result} =
             ItemEats.XiyuQingxinSan.eat(
               c,
               inst("i-qx", "xiyu:xxqingxin_san"),
               item("xiyu:xxqingxin_san", "清心散"),
               c.character
             )

    assert result.session["conditions"]["xx_poison"] == nil
    assert channel_text(result) == "{npc}吃下一包清心散。\n"
    assert result.private.update_character.inventory == []
  end
end
