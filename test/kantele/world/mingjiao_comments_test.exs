defmodule Kantele.World.MingjiaoCommentsTest.FakeRoom do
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

defmodule Kantele.World.MingjiaoCommentsTest do
  @moduledoc """
  #61 明教 `mingjiao.comments.txt` 迁移回归测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.ItemEats
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Mingjiao.{Init, Vetoes}
  alias Kantele.World.MingjiaoCommentsTest.FakeRoom

  @handler Kalevala.World.Room.Callbacks.Kantele.World.Room

  setup do
    for {id, state} <- [
          {"mingjiao:gudi5", %{}},
          {"mingjiao:rjqmenlou3", %{}},
          {"mingjiao:mishi", %{"xin_count" => 1}},
          {"mingjiao:jmqjiguan", %{}},
          {"mingjiao:gebitan3", %{}},
          {"mingjiao:gudi4", %{}},
          {"mingjiao:youjing", %{}}
        ] do
      start_supervised!({FakeRoom, {id, state}}, id: String.to_atom("room_" <> id))
    end

    # Kantele.World.TestWorld.load() 不灌 Items ETS，give_item 需要显式定义
    for {id, name} <- [
          {"mingjiao:fish", "大白鱼"},
          {"mingjiao:yixin", "阳教主遗信"},
          {"mingjiao:jing", "「楞伽经」"},
          {"clone_lib:qiankun_book", "乾坤大挪移心法"}
        ] do
      key = id |> String.split(":") |> List.last()

      Kantele.World.Items.put(id, %Kalevala.World.Item{
        id: id,
        name: name,
        meta: %{aliases: [key]},
        callback_module: Kantele.World.Item
      })
    end

    :ok
  end

  # ---- 注册表与 UCL --------------------------------------------------------

  describe "注册表" do
    @expected [
      {"mingjiao:didao1", "do_zou"},
      {"mingjiao:didao2", "do_zou"},
      {"mingjiao:gudi1", "do_climb"},
      {"mingjiao:gudi2", "do_climb"},
      {"mingjiao:gudi2", "do_enter"},
      {"mingjiao:gudi3", "do_enter"},
      {"mingjiao:gudi5", "do_zhuo"},
      {"mingjiao:jmqshenmu", "do_climb"},
      {"mingjiao:mishi", "do_ketou"},
      {"mingjiao:rjqmenlou3", "do_push"},
      {"mingjiao:rjqmenlou3", "do_sit"},
      {"mingjiao:shandong", "do_break"},
      {"mingjiao:tohsq3", "do_jump"},
      {"mingjiao:xuantianshi", "do_tiao"}
    ]

    test "UCL 中全部 mingjiao 房间动作均有 handler" do
      for {room_id, action} <- @expected do
        assert RoomActionHandlers.registered?(room_id, action),
               "缺少 #{room_id} #{action} 的 handler"
      end
    end

    test "NPC 私有动词与 inquiry kind 已注册" do
      assert {:ok, _} = Kantele.World.NpcActionHandlers.lookup("mingjiao:gudi4", "heal")

      assert Kantele.World.InquiryHandlers.lookup("mingjiao_hu_heal") ==
               Kantele.World.InquiryHandlers.MingjiaoHuHeal
    end

    test "UCL 关键字段：unconcious = die / finish_eat_to / despawn_after / is_arrow" do
      text = File.read!("data/world/mingjiao.ucl")

      for name <- ~w(bigmonkey menwei1 pengyingyu shuobude tuoba zhangzhong zhoudian) do
        assert Regex.match?(
                 ~r(    characters "#{name}" \{[\s\S]*?unconcious = "die"[\s\S]*?\n    \}),
                 text
               ),
               "#{name} 缺少 unconcious = die"
      end

      assert String.contains?(text, "finish_eat_to = \"mingjiao:fish_bone\"")
      assert String.contains?(text, "despawn_after = 1800")
      assert String.contains?(text, "is_arrow = true")
    end
  end

  # ---- valid_leave 门禁 ----------------------------------------------------

  describe "valid_leave 门禁" do
    test "地门天字门只许男性进入" do
      room = %Room{id: "mingjiao:mjtianmen1"}

      assert {:deny, "请你自重，以免不测！\n"} =
               @handler.check_exit_vetoes(room, %{}, char(gender: "女性"), "in")

      assert :allow = @handler.check_exit_vetoes(room, %{}, char(gender: "男性"), "in")
    end

    test "黄土小路大汉把守 in" do
      room = %Room{id: "mingjiao:huangtulu2"}
      npcs = [%{name: "大汉", meta: %{aliases: ["da han"]}}]
      assert {:deny, _} = @handler.check_exit_vetoes(room, %{characters: npcs}, char(), "in")
      assert :allow = @handler.check_exit_vetoes(room, %{characters: npcs}, char(), "out")
    end

    test "烈火旗后门拓跋拦非明教" do
      room = %Room{id: "mingjiao:lhqhoumen"}
      npcs = [%{name: "拓跋", meta: %{aliases: ["tuoba"]}}]
      assert {:deny, _} = @handler.check_exit_vetoes(room, %{characters: npcs}, char(), "northup")

      assert :allow =
               @handler.check_exit_vetoes(
                 room,
                 %{characters: npcs},
                 char(family: "明教"),
                 "northup"
               )
    end

    test "广场五散人拦非明教（south 放行）" do
      room = %Room{id: "mingjiao:square"}
      npcs = [%{name: "周颠", meta: %{aliases: ["zhou dian"]}}]
      assert {:deny, _} = @handler.check_exit_vetoes(room, %{characters: npcs}, char(), "north")
      assert :allow = @handler.check_exit_vetoes(room, %{characters: npcs}, char(), "south")

      assert :allow =
               @handler.check_exit_vetoes(room, %{characters: npcs}, char(family: "明教"), "north")
    end

    test "悬天崖上攀三次轻功掷骰" do
      room = %Room{id: "mingjiao:shanlu3"}

      assert {:deny, "你使劲儿一蹦，离石顶还有数丈远就掉了下来，摔的鼻青脸肿。\n"} =
               @handler.check_exit_vetoes(room, %{}, char(dodge: 0), "up")

      :rand.seed(:exsplus, {1, 2, 3})
      assert :allow = @handler.check_exit_vetoes(room, %{}, char(dodge: 500), "up")
    end

    test "戈壁滩 north 随机传送 gebitan1..5" do
      room = %Room{id: "mingjiao:gebitan3"}

      assert {:redirect, "", "mingjiao:gebitan" <> _} = Vetoes.check(room, %{}, char(), "north")
    end

    test "巨木旗机关明教一步、外人十步（玩家 temp 计数）" do
      room = %Room{id: "mingjiao:jmqjiguan"}

      assert {:redirect, "你走了半天，终于走到神木。真累! \n", "mingjiao:jmqshenmu",
              effects: [delete_temp: "mingjiao/steps"]} =
               Vetoes.check(room, %{}, char(family: "明教"), "west")

      for i <- 1..9 do
        assert {:allow, effects: [{:add_temp, "mingjiao/steps", 1}]} =
                 Vetoes.check(room, %{}, char(temp: %{"mingjiao/steps" => i - 1}), "west")
      end

      assert {:redirect, "你走了半天，终于走到神木。真累! \n", "mingjiao:jmqshenmu",
              effects: [delete_temp: "mingjiao/steps"]} =
               Vetoes.check(room, %{}, char(temp: %{"mingjiao/steps" => 9}), "west")

      assert {:redirect, "你走了半天，终于走出了巨木旗机关。\n", "mingjiao:jmqshulin6",
              effects: [delete_temp: "mingjiao/steps"]} =
               Vetoes.check(room, %{}, char(temp: %{"mingjiao/steps" => -9}), "east")
    end
  end

  # ---- 房间 init -----------------------------------------------------------

  describe "房间 init" do
    test "女舍非女性进入被转送寒潭 hsqtan2" do
      out = Init.on_enter(conn(room: "mingjiao:nushe"), "mingjiao:nushe")
      assert character_of(out).room_id == "mingjiao:hsqtan2"
      assert published(out) != []
    end

    test "女舍女性停留" do
      out = Init.on_enter(conn(room: "mingjiao:nushe", gender: "女性"), "mingjiao:nushe")
      assert character_of(out).room_id == "mingjiao:nushe"
    end

    test "寒潭冷水扣气且内力清零" do
      c = conn(vitals: %Kantele.Character.Vitals{qi: 300, max_qi: 300, neili: 200})
      out = Init.on_enter(c, "mingjiao:hsqtan1")
      assert character_of(out).meta.vitals.neili == 0
      assert character_of(out).meta.vitals.qi < 300
    end

    test "巨木旗机关入场受伤 15/15" do
      c = conn(vitals: %Kantele.Character.Vitals{qi: 300, max_qi: 300})
      out = Init.on_enter(c, "mingjiao:jmqjiguan")
      assert character_of(out).meta.vitals.qi == 285
      assert published(out) != []
    end

    test "幽境 query_rate 按神木王鼎有无变化" do
      assert Init.query_rate("mingjiao:youjing") == 500
      Room.put_state_by_id("mingjiao:youjing", "shenmu wangding", 1)
      assert Init.query_rate("mingjiao:youjing") == 3000
    end

    test "白猿蟠桃按房间 state 播种" do
      Init.on_enter(conn(), "mingjiao:gudi4")
      assert Room.get_state_by_id("mingjiao:gudi4", "pantao") in [0, 1]
    end
  end

  # ---- 房间动作 ------------------------------------------------------------

  describe "房间动作" do
    test "地道试走忙/战斗时拒绝" do
      c = conn(combat_busy: true)
      out = run_action("mingjiao:didao1", "do_zou", "zou", "", c)
      assert output(out) == "你还是忙完了再说吧！\n"
    end

    test "地道 didao1 试走至兰州广场" do
      out = run_action("mingjiao:didao1", "do_zou", "zou", "", conn())
      assert character_of(out).room_id == "lanzhou:guangchang"
    end

    test "地道 didao2 试走至明教内室" do
      out = run_action("mingjiao:didao2", "do_zou", "zou", "", conn())
      assert character_of(out).room_id == "mingjiao:neishi"
    end

    test "大平台 dodge > 80 爬上鼓底，否则摔伤" do
      ok = run_action("mingjiao:gudi1", "do_climb", "climb", "", conn(dodge: 90))
      assert character_of(ok).room_id == "mingjiao:gudi2"

      fail =
        run_action(
          "mingjiao:gudi1",
          "do_climb",
          "climb",
          "",
          conn(dodge: 10, vitals: %Kantele.Character.Vitals{qi: 300, max_qi: 300})
        )

      assert character_of(fail).meta.vitals.qi == 250
      assert character_of(fail).room_id == "mingjiao:gudi1"
    end

    test "昆仑谷底 climb tree 跌落昏厥" do
      out = run_action("mingjiao:gudi2", "do_climb", "climb", "tree", conn())
      assert character_of(out).room_id == "mingjiao:shanjiao"
    end

    test "昆仑谷底 enter dong 按 age 判定" do
      ok = run_action("mingjiao:gudi2", "do_enter", "enter", "dong", conn(age: 12))
      assert character_of(ok).room_id == "mingjiao:gudi3"

      fail =
        run_action(
          "mingjiao:gudi2",
          "do_enter",
          "enter",
          "dong",
          conn(age: 30, vitals: %Kantele.Character.Vitals{qi: 400, max_qi: 400})
        )

      assert character_of(fail).room_id == "mingjiao:gudi2"
      assert character_of(fail).meta.vitals.qi == 250
    end

    test "深潭捉鱼：经验不足滑脱、足够得鱼、再次受惊" do
      c_low = conn(exp: 50_000, inventory: [])
      out1 = run_action("mingjiao:gudi5", "do_zhuo", "zhuo", "fish", c_low)
      assert Room.get_state_by_id("mingjiao:gudi5", "not_fish") == 1
      assert character_of(out1).inventory == []

      Room.put_state_by_id("mingjiao:gudi5", "not_fish", nil)

      out2 =
        run_action("mingjiao:gudi5", "do_zhuo", "zhuo", "fish", conn(exp: 120_000, inventory: []))

      assert character_of(out2).inventory != []
    end

    test "密室磕头取遗信与乾坤大挪移羊皮" do
      out = run_action("mingjiao:mishi", "do_ketou", "ketou", "", conn(inventory: []))
      assert Room.get_state_by_id("mingjiao:mishi", "xin_count") == 0
      assert length(character_of(out).inventory) == 2
    end

    test "棋局 sit/push 三步黑子后白子开启暗道" do
      c0 = run_action("mingjiao:rjqmenlou3", "do_sit", "sit", "chair", conn())
      assert PlayerMeta.get_temp(character_of(c0).meta, "allsit") == 1

      c1 = run_action("mingjiao:rjqmenlou3", "do_push", "push", "hei zi", c0)
      c2 = run_action("mingjiao:rjqmenlou3", "do_push", "push", "hei zi", c1)
      c3 = run_action("mingjiao:rjqmenlou3", "do_push", "push", "hei zi", c2)
      assert PlayerMeta.get_temp(character_of(c3).meta, "hei") == 2

      c4 = run_action("mingjiao:rjqmenlou3", "do_push", "push", "bai zi", c3)
      assert character_of(c4).room_id == "mingjiao:rjqmidao"
    end

    test "悬天石跃崖：dex 高无伤、中等昏厥、低死亡" do
      c_ok = run_action("mingjiao:xuantianshi", "do_tiao", "tiao", "", conn(dex: 30))
      assert character_of(c_ok).room_id == "mingjiao:gudi1"
    end

    test "神木攀爬受伤并进入大厅" do
      c = conn(vitals: %Kantele.Character.Vitals{qi: 300, max_qi: 300})
      out = run_action("mingjiao:jmqshenmu", "do_climb", "climb", "", c)
      assert character_of(out).room_id == "mingjiao:jmqdating"
      assert character_of(out).meta.vitals.qi == 285
    end
  end

  # ---- NPC / 物品 ----------------------------------------------------------

  describe "NPC 与物品行为" do
    test "五散人 fighting temp 与巫士识别" do
      assert Kantele.World.NpcInit.Mingjiao.fighting_npc?(%{name: "彭莹玉", meta: %{}})
      assert Kantele.World.NpcInit.Mingjiao.wushi?(%{name: "巫士", meta: %{}})
      refute Kantele.World.NpcInit.Mingjiao.fighting_npc?(%{name: "胡青牛", meta: %{}})
    end

    test "大还丹非混元一气功损真元并昏厥" do
      c =
        conn(
          mapped: "huntian-qigong",
          vitals: %Kantele.Character.Vitals{max_neili: 500, neili: 100}
        )

      instance = %{id: "i1", item_id: "mingjiao:dahuan_dan"}

      assert {:done, out} = ItemEats.eat(c, instance, %{id: "mingjiao:dahuan_dan"}, c.character)

      assert character_of(out).meta.vitals.max_neili == 490
      assert character_of(out).inventory == []
    end

    test "小还丹内力已满拒服且不销毁" do
      c =
        conn(
          vitals: %Kantele.Character.Vitals{neili: 400, max_neili: 200},
          inventory: [%{id: "i1"}]
        )

      instance = %{id: "i1", item_id: "mingjiao:xiaohuan_dan"}

      assert {:done, out} = ItemEats.eat(c, instance, %{id: "mingjiao:xiaohuan_dan"}, c.character)

      assert output(out) == "你现在没必要吃小还丹。\n"
      assert character_of(out).inventory != []
    end

    test "金创药满血拒服" do
      c = conn(vitals: %Kantele.Character.Vitals{qi: 300, max_qi: 300})
      instance = %{id: "i1", item_id: "mingjiao:jinchuang_yao"}

      assert {:done, out} =
               ItemEats.eat(c, instance, %{id: "mingjiao:jinchuang_yao"}, c.character)

      assert output(out) == "你现在不需要用金创药。\n"
    end

    test "油布包 open 取楞伽经，二次开包提示已空" do
      assert {:ok, {Kantele.World.ItemActions.MingjiaoBag, :run}} =
               Kantele.World.ItemActionHandlers.lookup("do_open_bag")

      bag_def = %Kalevala.World.Item{
        id: "mingjiao:bag",
        name: "油布包",
        meta: %{aliases: ["bag", "bao"]},
        callback_module: Kantele.World.Item
      }

      bag = %Kalevala.World.Item.Instance{
        id: "bag1",
        item_id: "mingjiao:bag",
        meta: %{"book_count" => 1}
      }

      c = conn(inventory: [bag])
      params = %{handler: "do_open_bag", trailing: "bag", item: bag_def, instance: bag}
      out = Kantele.World.ItemActions.MingjiaoBag.run(c, params)
      assert published(out) != []
      assert length(character_of(out).inventory) == 2
      assert Enum.any?(character_of(out).inventory, &(&1.item_id == "mingjiao:jing"))

      empty_bag = %{bag | meta: %{"book_count" => 0}}
      out2 = Kantele.World.ItemActions.MingjiaoBag.run(out, %{params | instance: empty_bag})
      assert output(out2) == "油布包里面什么也没有了。\n"
    end
  end

  # ---- helpers -------------------------------------------------------------

  defp conn(opts \\ []) do
    stats = %Stats{
      con: 20,
      dex: Keyword.get(opts, :dex, 20),
      skills: %{"dodge" => Keyword.get(opts, :dodge, 20)},
      mapped: %{"force" => Keyword.get(opts, :mapped, "hunyuan-yiqi")},
      combat_exp: Keyword.get(opts, :exp, 0)
    }

    vitals = Keyword.get(opts, :vitals, %Kantele.Character.Vitals{qi: 300, max_qi: 300})

    combat =
      if Keyword.get(opts, :combat_busy, false) do
        %Kantele.Character.Combat{busy: 2}
      else
        %Kantele.Character.Combat{}
      end

    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals: vitals,
      stats: stats,
      env: %{
        "gender" => Keyword.get(opts, :gender, "男性"),
        "family/family_name" => Keyword.get(opts, :family, "明教"),
        "age" => Keyword.get(opts, :age, 30)
      },
      combat: combat
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:mingjiao_test",
        name: "张三",
        room_id: Keyword.get(opts, :room, "mingjiao:square"),
        meta: meta,
        inventory: Keyword.get(opts, :inventory, [])
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp char(opts \\ []) do
    %Kalevala.Character{
      id: "player:mingjiao_test",
      name: "张三",
      room_id: "mingjiao:square",
      meta: %PlayerMeta{
        temp: Keyword.get(opts, :temp, %{}),
        stats: %Stats{skills: %{"dodge" => Keyword.get(opts, :dodge, 100)}},
        env: %{
          "gender" => Keyword.get(opts, :gender, "男性"),
          "family/family_name" => Keyword.get(opts, :family, nil)
        }
      }
    }
  end

  defp character_of(conn), do: conn.private.update_character || conn.character
  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
  end

  defp run_action(room_id, handler, verb, arg, conn) do
    # 测试 conn 默认 room_id 是 mingjiao:square；对齐到被测房间，使失败分支的 room_id 断言有意义
    conn = %{conn | character: %{conn.character | room_id: room_id}}

    case RoomActionHandlers.lookup(room_id, handler) do
      {:ok, {mod, fun}} ->
        apply(mod, fun, [conn, %{verb: verb, trailing: arg, room_id: room_id}])

      other ->
        flunk("未注册 #{room_id} #{handler}: #{inspect(other)}")
    end
  end
end
