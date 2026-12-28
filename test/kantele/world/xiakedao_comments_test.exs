defmodule Kantele.World.XiakedaoCommentsTest.FakeRoom do
  @moduledoc "房间 state 最小替身（room_id → `:global` 进程名）。"
  use GenServer

  def start_link({room_id, state}) do
    GenServer.start_link(__MODULE__, {room_id, state},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl true
  def init({room_id, state}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: state},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.XiakedaoCommentsTest do
  @moduledoc """
  #62 侠客岛 `xiakedao.comments.txt` 迁移回归测试。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.{Combat, MoveEvent, MoveView, PlayerMeta, Stats, Vitals}
  alias Kantele.World.ItemDrinks
  alias Kantele.World.ItemEats
  alias Kantele.World.NpcGreeting
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Xiakedao.{Init, Vetoes}
  alias Kantele.World.XiakedaoCommentsTest.FakeRoom

  @handler Kalevala.World.Room.Callbacks.Kantele.World.Room

  setup do
    for {id, state} <- [
          {"xiakedao:wangyun", %{}},
          {"xiakedao:midao8", %{}},
          {"xiakedao:road8", %{}},
          {"xiakedao:gudi", %{}},
          {"xiakedao:pubu", %{}},
          {"xiakedao:yadi", %{}},
          {"xiakedao:chashi", %{}},
          {"xiakedao:haigang", %{}},
          {"xiakedao:haitan", %{}}
        ] do
      start_supervised!({FakeRoom, {id, state}}, id: String.to_atom("room_" <> id))
    end

    for {id, name, aliases} <- [
          {"xiakedao:cao", "腐心草", ["cao"]},
          {"clone_lib:wudang_xiangcha", "香茶", ["xiang cha", "cha", "tea"]},
          {"clone_lib:wudang_mitao", "水蜜桃", ["shuimi tao", "tao"]},
          {"xiakedao:qingcha", "清茶", ["qing cha", "cha"]},
          {"xiakedao:jiu", "玄冰碧火酒", ["jiu"]},
          {"clone_lib:shangfaling", "赏善罚恶令", ["shangfa ling", "ling"]}
        ] do
      Kantele.World.Items.put(id, %Kalevala.World.Item{
        id: id,
        name: name,
        meta: %{aliases: aliases},
        callback_module: Kantele.World.Item
      })
    end

    :ok
  end

  # ---- 注册表与 UCL --------------------------------------------------------

  describe "注册表与 UCL" do
    @expected [
      {"xiakedao:chashi", "do_sit"},
      {"xiakedao:gudi", "do_climb"},
      {"xiakedao:gudi", "do_swim"},
      {"xiakedao:gudi", "do_mai"},
      {"xiakedao:pubu", "do_jump"},
      {"xiakedao:pubu", "do_plump"},
      {"xiakedao:wangyun", "do_take"},
      {"xiakedao:yadi", "do_push"},
      {"xiakedao:yadi", "do_climb"},
      {"xiakedao:yadi", "do_swim"},
      {"xiakedao:haigang", "do_enter"},
      {"xiakedao:haitan", "do_enter"},
      {"xiakedao:shidong2", "do_think"},
      {"xiakedao:shidong4", "do_think"},
      {"xiakedao:shidong7", "do_think"},
      {"xiakedao:shidong7", "do_canwu"},
      {"xiakedao:shidong10", "do_canwu"}
    ]

    test "UCL 中全部 xiakedao 房间动作均有 handler" do
      for {room_id, action} <- @expected do
        assert RoomActionHandlers.registered?(room_id, action),
               "缺少 #{room_id} #{action} 的 handler"
      end
    end

    test "xiakedao.ucl 关键字段：随机书池 / 食物骨头 / 清茶 / 蜡烛 / 酒名" do
      text = File.read!("data/world/xiakedao.ucl")

      assert String.contains?(text, "finish_eat_to = \"xiakedao:jitui_bone\"")
      assert String.contains?(text, "finish_eat_to = \"xiakedao:backleg_bone\"")
      assert String.contains?(text, "finish_eat_to = \"xiakedao:forleg_bone\"")
      assert String.contains?(text, "finish_eat_to = \"xiakedao:zhutou_bone\"")
      assert String.contains?(text, "despawn_after = 1800")
      assert String.contains?(text, "drink_supply = 25")
      assert String.contains?(text, "only_do_effect = 1")
      assert Regex.match?(~r/name = "玄冰碧火酒"/, text)

      # chashi 蜜桃 4 份 + 香茶 1 份；shufang / midao6 随机书池
      [_full, chashi_items] = Regex.run(~r/room_items "chashi" \{([\s\S]*?)\n  \}/, text)
      assert String.split(chashi_items, "clone_lib.items.wudang_mitao.id") |> length() == 5
      assert String.contains?(chashi_items, "clone_lib.items.wudang_xiangcha.id")

      assert Regex.match?(~r(room_items "shufang" \{[\s\S]*?id = \[), text)
      assert Regex.match?(~r(room_items "midao6" \{[\s\S]*?id = \[), text)
    end

    test "clone_lib.ucl 赏善罚恶令 id 与 haigang 校验一致" do
      text = File.read!("data/world/clone_lib.ucl")

      assert Regex.match?(
               ~r(items "shangfaling" \{[\s\S]*?aliases = \["shangfa ling", "ling"\]),
               text
             )
    end
  end

  # ---- 房间动作 ------------------------------------------------------------

  describe "房间动作" do
    test "chashi sit chair 占位并记住 marks/sit" do
      out = run_action("xiakedao:chashi", "do_sit", "sit", "chair", conn(room: "xiakedao:chashi"))
      assert output(out) == "你找了个空位座下，等着上茶。\n"
      assert PlayerMeta.get_temp(character_of(out).meta, "marks/sit") == 1

      out2 = run_action("xiakedao:chashi", "do_sit", "sit", "chair", %{out | output: []})
      assert output(out2) == "你已经有了个座位了。\n"
    end

    test "chashi sit 非 chair 提示" do
      out = run_action("xiakedao:chashi", "do_sit", "sit", "table", conn(room: "xiakedao:chashi"))
      assert output(out) == "你要坐什么上面？\n"
    end

    test "gudi climb shan：轻功 > 50 进 midao8，否则扣 qi" do
      c = conn(room: "xiakedao:gudi", dodge: 80)
      out = run_action("xiakedao:gudi", "do_climb", "climb", "shan", c)
      assert character_of(out).room_id == "xiakedao:midao8"

      c2 = conn(room: "xiakedao:gudi", dodge: 30)
      out2 = run_action("xiakedao:gudi", "do_climb", "climb", "shan", c2)
      assert character_of(out2).room_id == "xiakedao:gudi"
      assert character_of(out2).meta.vitals.qi < 300

      assert output(run_action("xiakedao:gudi", "do_climb", "climb", "tree", c)) ==
               "你要爬什么呀? \n"
    end

    test "gudi swim sea：参数错误提示" do
      out = run_action("xiakedao:gudi", "do_swim", "swim", "river", conn(room: "xiakedao:gudi"))
      assert output(out) == "你想干什么呀？在地上游泳？\n"
    end

    test "pubu jump pubu：按轻功分三档" do
      c80 = conn(room: "xiakedao:pubu", dodge: 80)
      out80 = run_action("xiakedao:pubu", "do_jump", "jump", "pubu", c80)
      assert character_of(out80).room_id == "xiakedao:yongdao1"

      c50 = conn(room: "xiakedao:pubu", dodge: 50)
      out50 = run_action("xiakedao:pubu", "do_jump", "jump", "pubu", c50)
      assert character_of(out50).room_id == "xiakedao:yongdao1"

      c20 = conn(room: "xiakedao:pubu", dodge: 20)
      out20 = run_action("xiakedao:pubu", "do_jump", "jump", "pubu", c20)
      assert character_of(out20).room_id == "xiakedao:pubu"
      assert vision_texts(out20) |> Enum.any?(&String.contains?(&1, "看来还差很远呢"))

      assert output(run_action("xiakedao:pubu", "do_jump", "jump", "", c20)) ==
               "不要在这里乱跳！\n"
    end

    test "pubu plump down：轻功 < 100 摔死，>= 100 落崖底" do
      c = conn(room: "xiakedao:pubu", dodge: 60)
      out = run_action("xiakedao:pubu", "do_plump", "plump", "down", c)
      assert output(out) == "你不加思索，纵身跳下了悬崖。\n"
      assert character_of(out).room_id != "xiakedao:pubu"
      assert character_of(out).meta.vitals.qi == 1

      c2 = conn(room: "xiakedao:pubu", dodge: 120)
      out2 = run_action("xiakedao:pubu", "do_plump", "plump", "xuanya", c2)
      assert character_of(out2).room_id == "xiakedao:yadi"

      assert output(run_action("xiakedao:pubu", "do_plump", "plump", "sea", c)) ==
               "你要跳什么呀? \n"
    end

    test "wangyun take cao：轻功 >= 150 摘草并扣房间 caocount" do
      Room.put_state_by_id("xiakedao:wangyun", "caocount", 1)
      c = conn(room: "xiakedao:wangyun", dodge: 180)
      out = run_action("xiakedao:wangyun", "do_take", "take", "cao", c)
      assert Room.get_state_by_id("xiakedao:wangyun", "caocount") == 0
      assert Enum.any?(character_of(out).inventory, &(&1.item_id == "xiakedao:cao"))

      out2 = run_action("xiakedao:wangyun", "do_take", "take", "cao", out)
      assert vision_texts(out2) |> Enum.any?(&String.contains?(&1, "只剩一点草根了"))
      assert length(character_of(out2).inventory) == length(character_of(out).inventory)
    end

    test "wangyun take cao：轻功不足摔落 gudi" do
      Room.put_state_by_id("xiakedao:wangyun", "caocount", 1)
      c = conn(room: "xiakedao:wangyun", dodge: 100)
      out = run_action("xiakedao:wangyun", "do_take", "take", "cao", c)
      assert character_of(out).room_id == "xiakedao:gudi"
      assert output(out) == "你从悬崖上摔了下来，浑身疼痛，受了好几处伤。\n"
      assert character_of(out).meta.vitals.qi < 300
    end

    test "yadi climb suo：轻功 >= 120 爬上 pubu；swim water 置 yadi_swim" do
      c = conn(room: "xiakedao:yadi", dodge: 130)

      assert character_of(run_action("xiakedao:yadi", "do_climb", "climb", "suo", c)).room_id ==
               "xiakedao:pubu"

      out = run_action("xiakedao:yadi", "do_swim", "swim", "water", c)
      assert PlayerMeta.get_temp(character_of(out).meta, "yadi_swim") == 1
      assert character_of(out).meta.vitals.qi < 300
    end

    test "haigang enter boat：需赏善罚恶令，消耗令牌并上船" do
      token = %Kalevala.World.Item.Instance{
        id: "token1",
        item_id: "clone_lib:shangfaling"
      }

      c = conn(room: "xiakedao:haigang")
      out = run_action("xiakedao:haigang", "do_enter", "enter", "boat", c)
      assert output(out) == "船夫说道：“你没有赏善罚恶令，不能到侠客岛去！\n"

      c2 = conn(room: "xiakedao:haigang", inventory: [token])
      out2 = run_action("xiakedao:haigang", "do_enter", "enter", "boat", c2)
      assert character_of(out2).room_id == "xiakedao:duchuan"
      assert character_of(out2).inventory == []
      assert output(out2) == "你在海上航行了一整天.......\n"
    end

    test "haitan enter boat：入大海并设置 10 秒回航" do
      out =
        run_action("xiakedao:haitan", "do_enter", "enter", "boat", conn(room: "xiakedao:haitan"))

      assert character_of(out).room_id == "xiakedao:dahai"
      assert output(out) == "你在海上航行了一天一夜.......\n"
    end

    test "shidong2 think bi：识字或内功不足被门控，合格扣精并领悟太玄功" do
      c =
        conn(
          room: "xiakedao:shidong2",
          int: 40,
          dex: 40,
          vitals: %Vitals{jing: 100, max_jing: 100, max_neili: 6000},
          skills: %{"force" => 250, "taixuan-gong" => 10},
          mapped: %{"force" => "taixuan-gong"}
        )

      assert output(run_action("xiakedao:shidong2", "do_think", "think", "wall", c)) ==
               "你要参悟什么？\n"

      out = run_action("xiakedao:shidong2", "do_think", "think", "bi", c)
      assert character_of(out).meta.vitals.jing < 100
      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "似有所悟"))

      literate = %{
        c
        | character: %{
            c.character
            | meta: %{
                c.character.meta
                | stats: %{c.character.meta.stats | skills: %{"literate" => 10}}
              }
          }
      }

      assert output(run_action("xiakedao:shidong2", "do_think", "think", "bi", literate)) ==
               "你发现石壁上的武功深奥之极，一时难以体会！\n"
    end

    test "shidong10 canwu：忙/战斗优先于绝学名与 where 判定" do
      busy = conn(room: "xiakedao:shidong10", combat_busy: true)

      assert output(run_action("xiakedao:shidong10", "do_canwu", "canwu", "胡说 from bi", busy)) ==
               "你现在正忙着呢。\n"

      c = conn(room: "xiakedao:shidong10")

      assert output(run_action("xiakedao:shidong10", "do_canwu", "canwu", "胡说 from bi", c)) ==
               "你想参悟什么？\n"

      assert output(run_action("xiakedao:shidong10", "do_canwu", "canwu", "太玄激劲 from wall", c)) ==
               "这里没什么给你参悟的啊！\n"
    end

    test "shidong10 canwu：合格扣精 95 并进入随机领悟" do
      c =
        conn(
          room: "xiakedao:shidong10",
          vitals: %Vitals{jing: 200, max_jing: 200, max_neili: 6000},
          skills: %{"force" => 250, "taixuan-gong" => 210}
        )

      out = run_action("xiakedao:shidong10", "do_canwu", "canwu", "太玄激劲 from bi", c)
      assert character_of(out).meta.vitals.jing == 105
      assert character_of(out).meta.combat.busy > 0
    end

    test "shidong7 canwu：未学太玄功被门控" do
      c =
        conn(
          room: "xiakedao:shidong7",
          vitals: %Vitals{jing: 200, max_jing: 200, max_neili: 6000},
          skills: %{"force" => 250, "taixuan-gong" => 100}
        )

      assert output(run_action("xiakedao:shidong7", "do_canwu", "canwu", "weapon from bi", c)) ==
               "你对太玄功所知实在有限，无法领悟如何利用太玄功来驾御兵器！\n"
    end
  end

  # ---- valid_leave 门禁 ----------------------------------------------------

  describe "valid_leave 门禁" do
    test "chashi east 携茶/桃且童子在场随机拦下" do
      room = %Room{id: "xiakedao:chashi"}
      npcs = [%{name: "童子", meta: %{aliases: ["tong zi"]}}]
      item = %Kalevala.World.Item.Instance{id: "i1", item_id: "clone_lib:wudang_xiangcha"}

      results =
        for _ <- 1..20 do
          Vetoes.check(room, %{characters: npcs}, char(inventory: [item]), "east")
        end

      assert Enum.all?(results, &(elem(&1, 0) == :deny))

      assert Enum.any?(results, fn
               {:deny, msg, effects: []} -> msg != ""
               _ -> false
             end)

      assert Enum.any?(results, fn
               {:deny, "", [effects: effects]} ->
                 effects == [{:vision, "童子对$N鞠了个躬：岛主吩咐，饮食不得带出茶房。"}]

               _ ->
                 false
             end)

      assert {:allow, effects: [{:delete_temp, "marks/sit"}, {:delete_temp, "tea_cup"}]} =
               Vetoes.check(room, %{characters: []}, char(), "east")
    end

    test "midao5 / midao7 / shidong10 out 放行并附私有提示" do
      assert {:allow, effects: [{:text, "\n你走出了秘密通道，神秘地出现在内厅之中。\n\n"}]} =
               @handler.check_exit_vetoes(%Room{id: "xiakedao:midao5"}, %{}, char(), "out")

      assert {:allow, effects: [{:text, "你走出了秘密通道，神秘地出现在大厅之中。\n"}]} =
               @handler.check_exit_vetoes(%Room{id: "xiakedao:midao7"}, %{}, char(), "out")

      assert {:allow, effects: [{:text, "你走出了石洞，神秘地出现在大厅之中。\n"}]} =
               @handler.check_exit_vetoes(%Room{id: "xiakedao:shidong10"}, %{}, char(), "out")
    end

    test "MoveEvent.abort 处理 veto_text：空串也照原样渲染，不下发 force_move" do
      out = MoveEvent.abort(conn(), %Kalevala.Event{data: %{reason: {:veto_text, "", []}}})
      assert output(out) == ""

      out2 =
        MoveEvent.abort(conn(), %Kalevala.Event{
          data: %{reason: {:veto_text, "童子把嘴一撇！\n", [{:vision, "x"}]}}
        })

      assert output(out2) =~ "童子把嘴一撇！"
      assert_received %Kalevala.Event{topic: "trap/effect", data: %{effects: [{:vision, "x"}]}}

      assert MoveView.render("fail", %{reason: {:veto_text_only, ""}}) == ""
    end
  end

  # ---- 入口 init 与动态描述 ------------------------------------------------

  describe "入口 init 与动态描述" do
    test "midao8 轻功 <= 80 踩暗纽滚落 road3" do
      c = conn(room: "xiakedao:midao8", dodge: 60)
      out = Init.on_enter(c, "xiakedao:midao8")
      assert character_of(out).room_id == "xiakedao:road3"
      assert output(out) == "你从山上滚了下来，只觉得浑身无处不疼，还受了几处伤。\n"
      assert character_of(out).meta.vitals.qi < 300
    end

    test "road8 低轻功踏空滚落 road5；wangyun 播种 caocount" do
      c = conn(room: "xiakedao:road8", dodge: 20)
      out = Init.on_enter(c, "xiakedao:road8")
      assert character_of(out).room_id == "xiakedao:road5"

      Init.on_enter(conn(), "xiakedao:wangyun")
      assert Room.get_state_by_id("xiakedao:wangyun", "caocount") == 1
    end

    test "zhuwu2 南海神尼在场时动态追加描述" do
      room = %Room{id: "xiakedao:zhuwu2", description: "一间竹屋。"}

      base = Kantele.World.Room.LookEvent.dynamic_long("一间竹屋。", room, [])
      assert base == "一间竹屋。"

      with_npc =
        Kantele.World.Room.LookEvent.dynamic_long("一间竹屋。", room, [
          %{name: "南海神尼", meta: %{aliases: ["nan hai shen ni"]}}
        ])

      assert with_npc != "一间竹屋。"
      assert String.contains?(with_npc, "一青衫老尼")
    end

    test "pigdie 动态描述追加 Cutable.extra_desc" do
      pig = %Kalevala.World.Item.Instance{
        id: "pig1",
        item_id: "xiakedao:pigdie",
        item: %Kalevala.World.Item{
          id: "xiakedao:pigdie",
          name: "死猪",
          description: "这是一只死去的野猪。",
          callback_module: Kantele.World.Item,
          meta: %{
            parts: %{
              "leg" => [0, "只", "猪腿", "猪腿", "leg", "zhutou", "cut", "xiakedao:backleg"]
            },
            been_cut: ["leg"]
          }
        },
        meta: %{}
      }

      look_conn = build_conn(%{conn().character | inventory: [pig]})

      look_conn = %{
        look_conn
        | private:
            Map.put(look_conn.private, :look2_room, %{
              data: %{item_desc: []},
              private: %{characters: [], item_instances: [pig]}
            })
      }

      text = output(Kantele.Character.Look2Command.run(look_conn, %{"rest" => "死猪"}))

      assert text =~ "这是一只死去的野猪。"
      assert text =~ "不过它的猪腿已经不见了。"
    end
  end

  # ---- 物品自定义效果 ------------------------------------------------------

  describe "物品自定义效果" do
    test "腐心草吃下后消耗并播报肚子疼" do
      c = conn(inventory: [item_inst("xiakedao:cao")])

      assert {:done, out} =
               ItemEats.eat(
                 c,
                 hd(c.character.inventory),
                 item_def("xiakedao:cao"),
                 character_of(c)
               )

      assert character_of(out).inventory == []
      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "肚子疼"))
    end

    test "zhou 吃下后按 max_neili 分叉" do
      c =
        conn(
          vitals: %Vitals{qi: 300, max_qi: 300, neili: 100, max_neili: 1000},
          inventory: [item_inst("xiakedao:zhou")]
        )

      assert {:done, out} =
               ItemEats.eat(
                 c,
                 hd(c.character.inventory),
                 item_def("xiakedao:zhou"),
                 character_of(c)
               )

      assert character_of(out).inventory == []
    end

    test "清茶可饮用两次后销毁，并置 value = 0" do
      inst = %Kalevala.World.Item.Instance{id: "tea1", item_id: "xiakedao:qingcha", meta: %{}}
      c = conn(inventory: [inst])

      assert {:done, out1} =
               ItemDrinks.drink(c, inst, item_def("xiakedao:qingcha"), character_of(c))

      assert [kept] = character_of(out1).inventory
      assert kept.meta["value"] == 0
      assert kept.meta["remaining"] == 1
      assert character_of(out1).meta.vitals.jing > 95

      assert {:done, out2} =
               ItemDrinks.drink(out1, kept, item_def("xiakedao:qingcha"), character_of(out1))

      assert character_of(out2).inventory == []
    end

    test "玄冰碧火酒首饮赋予 xuanbing-jiu 计时条件，次饮加内功" do
      inst = %Kalevala.World.Item.Instance{id: "jiu1", item_id: "xiakedao:jiu", meta: %{}}
      c = conn(inventory: [inst], skills: %{"force" => 30})

      assert {:done, out1} = ItemDrinks.drink(c, inst, item_def("xiakedao:jiu"), character_of(c))
      assert character_of(out1).inventory == []
      assert Map.get(character_of(out1).meta.env, "skybook/item/xuanbingjiu") == nil
      assert get_in(out1.session, ["conditions", "xuanbing-jiu"]) != nil

      # 第二饮起（LPC `query("skybook/item/xuanbingjiu")` 非空）升内功、累加计数并忙碌 6 轮
      inst2 = %Kalevala.World.Item.Instance{id: "jiu2", item_id: "xiakedao:jiu", meta: %{}}
      prev = character_of(out1)

      c2 = %{
        out1
        | character: %{
            prev
            | inventory: [inst2],
              meta: %{
                prev.meta
                | env: Map.put(prev.meta.env, "skybook/item/xuanbingjiu", 1),
                  stats: %{prev.meta.stats | combat_exp: 100_000, potential: 100}
              }
          },
          private: %{out1.private | update_character: nil}
      }

      assert {:done, out2} =
               ItemDrinks.drink(c2, inst2, item_def("xiakedao:jiu"), character_of(c2))

      assert Map.get(character_of(out2).meta.env, "skybook/item/xuanbingjiu") == 2
      assert character_of(out2).meta.stats.skills["force"] > 30
      assert character_of(out2).meta.combat.busy == 6
    end
  end

  # ---- NPC greeting --------------------------------------------------------

  describe "NPC greeting" do
    test "dizi1 / dizi2 需 startroom 匹配，dizi3 与 xiaoer2 问候" do
      npc = %{id: "xiakedao:dizi1", name: "弟子", room_id: "xiakedao:shimen"}
      assert NpcGreeting.greet(npc, character_of(conn())) == :skip

      npc_with_start = Map.put(npc, :meta, %{startroom: "xiakedao:shimen"})
      assert {:say, [_ | _]} = NpcGreeting.greet(npc_with_start, character_of(conn()))

      dizi3 = %{id: "xiakedao:dizi3", name: "弟子", room_id: "xiakedao:shimen"}
      assert {:say, [_]} = NpcGreeting.greet(dizi3, character_of(conn()))

      xiaoer2 = %{id: "xiakedao:xiaoer2", name: "小二", room_id: "xiakedao:jiudian"}
      assert {:say, [_ | _]} = NpcGreeting.greet(xiaoer2, character_of(conn()))
    end
  end

  # ---- helpers -------------------------------------------------------------

  defp conn(opts \\ []) do
    stats = %Stats{
      str: 20,
      con: 20,
      per: 20,
      dex: Keyword.get(opts, :dex, 20),
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{"dodge" => Keyword.get(opts, :dodge, 20)}),
      mapped: %{"force" => Keyword.get(opts, :mapped, "hunyuan-yiqi")},
      combat_exp: Keyword.get(opts, :exp, 0)
    }

    vitals =
      Keyword.get(opts, :vitals, %Vitals{qi: 300, max_qi: 300, jing: 100, max_jing: 100, water: 0})

    combat =
      cond do
        Keyword.get(opts, :combat_busy, false) -> %Combat{busy: 2}
        Keyword.get(opts, :combat_fighting, false) -> %Combat{enemies: [%{id: "npc:1"}]}
        true -> %Combat{}
      end

    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals: vitals,
      stats: stats,
      env: %{"gender" => "男性", "age" => 30},
      combat: combat
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:xiakedao_test",
        name: "张三",
        room_id: Keyword.get(opts, :room, "xiakedao:chashi"),
        meta: meta,
        inventory: Keyword.get(opts, :inventory, [])
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp char(opts \\ []) do
    %Kalevala.Character{
      id: "player:xiakedao_test",
      name: "张三",
      room_id: "xiakedao:chashi",
      meta: %PlayerMeta{
        temp: Keyword.get(opts, :temp, %{}),
        stats: %Stats{skills: %{"dodge" => Keyword.get(opts, :dodge, 100)}},
        env: %{"gender" => "男性"}
      },
      inventory: Keyword.get(opts, :inventory, [])
    }
  end

  defp item_def(id) do
    %Kalevala.World.Item{
      id: id,
      name: "物件",
      meta: %{aliases: []},
      callback_module: Kantele.World.Item
    }
  end

  defp item_inst(id) do
    %Kalevala.World.Item.Instance{id: "inst_" <> id, item_id: id, meta: %{}}
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp output(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
  end

  defp vision_texts(conn) do
    published(conn)
    |> Enum.map(fn
      {:publish, _chan, %Kalevala.Event{data: %Kalevala.Event.Message{text: text}}, _opts, _err} ->
        text

      {:publish, _chan, %{data: %{data: text}}, _opts, _err} ->
        text
    end)
  end

  defp run_action(room_id, handler, verb, arg, conn) do
    conn = %{conn | character: %{conn.character | room_id: room_id}}

    case RoomActionHandlers.lookup(room_id, handler) do
      {:ok, {mod, fun}} ->
        apply(mod, fun, [conn, %{verb: verb, trailing: arg, room_id: room_id}])

      other ->
        flunk("未注册 #{room_id} #{handler}: #{inspect(other)}")
    end
  end
end
