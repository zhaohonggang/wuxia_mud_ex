defmodule Kantele.World.QuanzhenCommentsTest.FakeRoom do
  @moduledoc "最小房间进程：`{:global, {Kalevala.World.Room, room_id}}`。"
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
         exits: Keyword.get(opts, :exits, []),
         state: Keyword.get(opts, :state, %{})
       },
       private: %{
         characters: Keyword.get(opts, :characters, []),
         item_instances: Keyword.get(opts, :item_instances, [])
       }
     }}
  end
end

defmodule Kantele.World.QuanzhenCommentsTest do
  @moduledoc """
  #57 `data/world/quanzhen.comments.txt`（1002 行 / 46 块）清理回归测试。
  
  覆盖：
  - `baishulin4 do_kan`、`chanfang3 do_jingxiu/jingxiu/halt_jingxiu`、
    `liangong do_strike/do_finger`、`shantang do_serve`；
  - `jingxiushi` 门派守卫、`kedian2` 离房清理、`laojundian` 丘处机守卫；
  - `bing` / `wujiang` killer init、`bing.accept_fight`；
  - `seller` / `zhangyao` accept_object 四分支与双材料状态机；
  - `gao` / `shanshen` / `shouwu` / `fuling` 的 `only_do_effect`，
    `jitui finish_eat`、`tie_ling dest` 静态数据落地。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, GiveEvent, JingliLimit, PlayerMeta, Stats, Vitals}
  alias Kantele.Npc.EngageRule
  alias Kantele.NPC.QuanzhenBing
  alias Kantele.World
  alias Kantele.World.{InquiryHandlers, ItemEats, Items, Loader, Room}
  alias Kantele.World.{QuanzhenSellerAccept, QuanzhenZhangyaoAccept}
  alias Kantele.World.{RoomActionHandlers, RoomLeaveHandlers}
  alias Kantele.World.NpcInit.Quanzhen, as: QuanzhenNpcInit
  alias Kantele.World.RoomActions.Quanzhen.{Baishulin4, Chanfang3, Liangong, Shantang}

  @handler Kalevala.World.Room.Callbacks.Kantele.World.Room
  @zone "quanzhen"
  @baishulin4 "quanzhen:baishulin4"
  @chanfang3 "quanzhen:chanfang3"
  @liangong "quanzhen:liangong"
  @shantang "quanzhen:shantang"
  @jingxiushi "quanzhen:jingxiushi"
  @kedian2 "quanzhen:kedian2"
  @laojundian "quanzhen:laojundian"
  @zhangyao_room "quanzhen:zhangyao_room"
  @seller_room "quanzhen:seller_room"

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    for {room_id, opts} <- [
          {@baishulin4, state: %{"count" => 1}},
          {@chanfang3, name: "禅房"},
          {@liangong, name: "练功房"},
          {@shantang, state: %{"ricewater" => 5}},
          {@jingxiushi, name: "静修室"},
          {@kedian2, name: "客店二楼"},
          {@laojundian, name: "老君殿"},
          {@zhangyao_room, name: "药房"},
          {@seller_room, name: "小贩摊"}
        ] do
      start_supervised!(
        Supervisor.child_spec(
          {Kantele.World.QuanzhenCommentsTest.FakeRoom, {room_id, opts}},
          id: {:qz_fake, room_id}
        )
      )
    end

    for {id, name, meta} <- [
          {"quanzhen:fuling", "茯苓", %{unit: "块"}},
          {"quanzhen:rice", "米饭", %{unit: "碗"}},
          {"quanzhen:bowl", "水碗", %{unit: "个"}},
          {"quanzhen:shouwu", "何首乌", %{unit: "支"}},
          {"quanzhen:gao", "龟苓膏", %{unit: "块"}},
          {"quanzhen:jitui", "烤鸡腿", %{food_remaining: 4}},
          {"quanzhen:jitui_bone", "啃得精光的鸡腿骨头", %{}},
          {"clone_lib:guijia", "龟甲", %{}},
          {"clone_lib:coin", "铜钱", %{"is_money" => true, "amount" => 1}},
          {"clone_lib:gold", "黄金", %{"is_money" => true, "amount" => 10_000}}
        ] do
      Items.put(id, item(id, name, meta))
    end

    :ok
  end

  # ---- 工具 ------------------------------------------------------------

  defp item(id, name, meta \\ %{}) do
    key = id |> String.split(":") |> List.last()
    meta = Map.put_new(meta, :aliases, [key])
    %Kalevala.World.Item{id: id, name: name, meta: meta, callback_module: Kantele.World.Item}
  end

  defp inst(id, item_id, meta \\ %{}) do
    item_def =
      case Items.get(item_id) do
        {:ok, found} -> found
        _ -> item(item_id, item_id)
      end

    %Instance{id: id, item_id: item_id, item: item_def, meta: meta}
  end

  defp conn(opts \\ []) do
    room_id = Keyword.get(opts, :room_id, @baishulin4)

    stats =
      Keyword.get(opts, :stats, %Stats{
        combat_exp: 50_000,
        potential: 0,
        str: 20,
        dex: 20,
        con: 20,
        int: 20
      })

    stats = %{stats | skills: stats.skills || %{}}

    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:quanzhen"),
      name: Keyword.get(opts, :name, "测试玩家"),
      room_id: room_id,
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals:
          Keyword.get(opts, :vitals, %Vitals{
            qi: 500,
            max_qi: 500,
            jing: 500,
            max_jing: 500,
            jingli: 100,
            max_jingli: 500,
            neili: 100,
            food: 100,
            water: 100
          }),
        stats: stats,
        combat: Keyword.get(opts, :combat, %Combat{}),
        temp: Keyword.get(opts, :temp, %{}),
        marks: Keyword.get(opts, :marks, %{}),
        family: Keyword.get(opts, :family, nil),
        env: Keyword.get(opts, :env, %{}),
        coins: Keyword.get(opts, :coins, 0)
      }
    }

    %Conn{
      character: character,
      private: %Conn.Private{
        room: %Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %{data: text} when is_binary(text) -> [text]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp channel_text(conn) do
    conn.private.channel_changes
    |> Enum.flat_map(fn
      {:publish, _channel, %{data: %{text: text}}, _opts, _error_fun} when is_binary(text) ->
        [text]

      _ ->
        []
    end)
    |> Enum.join("")
  end

  defp final_char(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp final_char(%{character: character}), do: character

  defp loaded_char(world, key) do
    zone_id = if String.starts_with?(key, "quanzhen_"), do: "clone_lib", else: @zone
    id = "#{zone_id}:#{key}"

    Enum.find_value(world.zones, fn
      %{id: ^zone_id} = zone ->
        case zone.characters do
          map when is_map(map) ->
            Map.get(map, key) || Map.get(map, String.to_atom(to_string(key)))

          list when is_list(list) ->
            Enum.find(list, &(&1.id == id))

          _ ->
            nil
        end

      _ ->
        nil
    end)
  end

  defp loaded_room(world, key) do
    Enum.find(world.rooms, &(&1.id == "#{@zone}:#{key}"))
  end

  defp loaded_item(world, key) do
    zone_id = @zone
    id = "#{@zone}:#{key}"

    Enum.find_value(world.zones, fn
      %{id: ^zone_id} = zone ->
        case zone.items do
          map when is_map(map) ->
            Map.get(map, key) || Map.get(map, String.to_atom(to_string(key)))

          list when is_list(list) ->
            Enum.find(list, &(&1.id == id))

          _ ->
            nil
        end

      _ ->
        nil
    end)
  end

  # ---- UCL 数据与接线 --------------------------------------------------

  describe "UCL 数据与接线" do
    test "quanzhen UCL 通过加载且源 comments 已清空", %{world: world} do
      assert File.stat!("data/world/quanzhen.comments.txt").size == 0
      assert is_map(loaded_char(world, "seller"))
      assert is_map(loaded_char(world, "zhangyao"))
      assert is_map(loaded_char(world, "bing"))
      assert is_map(loaded_char(world, "wujiang"))
      assert is_map(loaded_room(world, "baishulin4"))
      assert is_map(loaded_room(world, "shantang"))
    end

    test "房间里 count / ricewater 状态与 laojundian 守卫配置落地", %{world: world} do
      assert loaded_room(world, "baishulin4").state["count"] == 1
      assert loaded_room(world, "shantang").state["ricewater"] == 5

      laojundian = loaded_room(world, "laojundian")
      assert laojundian.behavior == "guarded_exit"
      assert laojundian.behavior_config.guard_directions == ["east"]
      assert laojundian.behavior_config.guard_npc == "qiu chuji"

      qiu = loaded_char(world, "quanzhen_qiu")
      assert qiu.meta.guarder.family == "全真教"
    end

    test "seller / zhangyao accept 与 bing engage.handler 接线", %{world: world} do
      assert Enum.at(loaded_char(world, "seller").meta.accept, 0).kind == "quanzhen_seller"
      assert Enum.at(loaded_char(world, "zhangyao").meta.accept, 0).kind == "quanzhen_zhangyao"
      assert loaded_char(world, "bing").meta.engage.fight.handler == "Kantele.NPC.QuanzhenBing"
    end

    test "gao / shanshen / shouwu / fuling only_do_effect 与 jitui/tie_ling 数据", %{world: world} do
      for key <- ["gao", "shanshen", "shouwu", "fuling"] do
        assert loaded_item(world, key).meta.only_do_effect == true, "#{key} 缺 only_do_effect"
      end

      jitui = loaded_item(world, "jitui")
      assert jitui.meta.food_remaining == 4
      assert jitui.meta.finish_eat_to == "quanzhen:jitui_bone"
      assert is_map(loaded_item(world, "jitui_bone"))
      assert loaded_item(world, "tie_ling").meta.despawn_after == 1800
    end

    test "RoomActionHandlers / RoomLeaveHandlers 注册 #57 房间" do
      assert RoomActionHandlers.lookup(@baishulin4, "do_kan") ==
               {:ok, {Baishulin4.Kan, :run}}

      assert RoomActionHandlers.lookup(@chanfang3, "do_jingxiu") ==
               {:ok, {Chanfang3.Jingxiu, :run}}

      assert RoomActionHandlers.lookup(@liangong, "do_strike") ==
               {:ok, {Liangong.Practice, :run}}

      assert RoomActionHandlers.lookup(@liangong, "do_finger") ==
               {:ok, {Liangong.Practice, :run}}

      assert RoomActionHandlers.lookup(@shantang, "do_serve") ==
               {:ok, {Shantang.Serve, :run}}

      assert @kedian2 in RoomLeaveHandlers.rooms()
      c = RoomLeaveHandlers.run(conn(temp: %{"rent_paid" => 1}), @kedian2, "down")
      assert is_nil(PlayerMeta.get_temp(final_char(c).meta, "rent_paid"))
    end

    test "tie_ling despawn_after：落入房间后按秒定时销毁（LPC init call_out dest）" do
      defn = item("quanzhen:tie_ling", "重阳令", %{despawn_after: 1})
      Items.put("quanzhen:tie_ling", defn)
      instance = %Instance{id: "tie_ling_probe", item_id: "quanzhen:tie_ling", item: defn}

      assert :ok = Room.add_item(@baishulin4, instance)
      assert {:ok, _} = Room.get_item(@baishulin4, "tie_ling_probe")

      Process.sleep(1_200)
      assert :error = Room.get_item(@baishulin4, "tie_ling_probe")
    end
  end

  # ---- 房间动作 --------------------------------------------------------

  describe "baishulin4 do_kan" do
    test "非 frutex / 无武器均逐字拒绝" do
      c = Baishulin4.Kan.run(conn(), %{verb: "kan", trailing: "shugan", room_id: @baishulin4})
      assert out_text(c) == "你要砍什么？\n"

      c = Baishulin4.Kan.run(conn(), %{verb: "kan", trailing: "frutex", room_id: @baishulin4})
      assert out_text(c) == "不用家伙恐怕不行吧！\n"
    end

    test "count > 0 砍出茯苓并扣 count；count = 0 只播空砍文案" do
      weapon = %{item_id: "clone_lib:changjian", name: "长剑"}
      combat = %Combat{equipped: %{weapon: weapon}}
      c = conn(combat: combat)

      c = Baishulin4.Kan.run(c, %{verb: "kan", trailing: "frutex", room_id: @baishulin4})
      assert channel_text(c) =~ "竟然是一块成型的茯苓"
      assert Room.get_state_by_id(@baishulin4, "count") == 0
      assert Enum.any?(final_char(c).inventory, &(&1.item_id == "quanzhen:fuling"))

      c = Baishulin4.Kan.run(c, %{verb: "kan", trailing: "frutex", room_id: @baishulin4})
      assert channel_text(c) =~ "可下面却什么都没有，将{npc}累得够呛"
    end
  end

  describe "chanfang3 do_jingxiu / jingxiu / halt_jingxiu" do
    defp taoist_conn(opts \\ []) do
      stats = %Stats{
        potential: 20_000,
        learned_points: 0,
        int: 20,
        str: 20,
        skills: %{"taoism" => 250}
      }

      conn(
        Keyword.merge(
          [
            room_id: @chanfang3,
            stats: stats,
            vitals: %Vitals{qi: 500, max_qi: 500, jing: 500, max_jing: 500}
          ],
          opts
        )
      )
    end

    test "忙/战斗/精不足/道学不足/参数/潜能/最少 100 七道门" do
      busy = %Combat{busy: 2}

      assert out_text(
               Chanfang3.Jingxiu.run(taoist_conn(combat: busy), %{
                 trailing: "1000",
                 room_id: @chanfang3
               })
             ) ==
               "等你忙完了手头的事情再说！\n"

      fighting = %Combat{enemies: [%{"id" => "player:foe"}]}

      assert out_text(
               Chanfang3.Jingxiu.run(taoist_conn(combat: fighting), %{
                 trailing: "1000",
                 room_id: @chanfang3
               })
             ) ==
               "你边打架一边静修？真有你的。\n"

      low_jing = %Vitals{jing: 100, max_jing: 500}

      assert out_text(
               Chanfang3.Jingxiu.run(taoist_conn(vitals: low_jing), %{
                 trailing: "1000",
                 room_id: @chanfang3
               })
             ) ==
               "你现在的精不够，无法静修。\n"

      low_skill = %Stats{potential: 20_000, int: 20, skills: %{"taoism" => 249}}

      assert out_text(
               Chanfang3.Jingxiu.run(taoist_conn(stats: low_skill), %{
                 trailing: "1000",
                 room_id: @chanfang3
               })
             ) ==
               "你对道学心法理解太浅，静修获得不了什么进境。\n"

      assert out_text(Chanfang3.Jingxiu.run(taoist_conn(), %{trailing: "", room_id: @chanfang3})) ==
               "你要花多少潜能进行静修？\n"

      assert out_text(
               Chanfang3.Jingxiu.run(taoist_conn(), %{trailing: "20000", room_id: @chanfang3})
             ) ==
               "你现在没有这么多的潜能！\n"

      assert out_text(
               Chanfang3.Jingxiu.run(taoist_conn(), %{trailing: "99", room_id: @chanfang3})
             ) ==
               "你至少要花一百点潜能才能有所进步。\n"
    end

    test "cost >= 100 开始静修，逐拍消耗直至完成并清 short_desc" do
      :rand.seed(:exsss, {1, 2, 3})
      c = Chanfang3.Jingxiu.run(taoist_conn(), %{trailing: "100", room_id: @chanfang3})
      assert channel_text(c) =~ "开始专心研究道学心法"
      assert channel_text(c) =~ "静修完毕，面露微笑，站了起来"

      character = final_char(c)
      assert PlayerMeta.get_temp(character.meta, "pending/jingxiu") == 0
      assert is_nil(character.meta.short_desc)
      assert character.meta.stats.learned_points == 100
      assert Stats.skill(character.meta.stats, "taoism") > 250
    end

    test "halt 清 pending/short_desc 并私发+广播起身文案" do
      meta =
        PlayerMeta.put_temp(
          %PlayerMeta{temp: %{}, short_desc: "正坐在地下冥神静修。"},
          "pending/jingxiu",
          1
        )
        |> PlayerMeta.put_temp("potential_cost", 300)

      c = Chanfang3.Jingxiu.halt(conn(temp: meta.temp, stats: %Stats{skills: %{}}), @chanfang3)
      assert out_text(c) == "你睁开眼睛，站了起来。\n"
      assert channel_text(c) =~ "慢慢的睁开了双眼，站了起来"
      assert is_nil(final_char(c).meta.short_desc)
      assert PlayerMeta.get_temp(final_char(c).meta, "pending/jingxiu") == 0
    end
  end

  describe "liangong do_strike / do_finger" do
    test "qi > 25 提升对应基础技能、扣 25 气并发领悟文案" do
      stats = %Stats{str: 20, skills: %{"strike" => 10, "finger" => 10}}
      c = conn(room_id: @liangong, stats: stats)

      c = Liangong.Practice.run(c, %{verb: "da", trailing: "", room_id: @liangong})
      assert channel_text(c) =~ "挥起一掌猛击向牛皮纸册"
      assert out_text(c) == "你对「基本掌法」有了新的领悟。\n"
      assert final_char(c).meta.vitals.qi == 475
      assert Stats.skill(final_char(c).meta.stats, "strike") > 10

      c =
        Liangong.Practice.run(%{c | output: []}, %{verb: "ci", trailing: "", room_id: @liangong})

      assert channel_text(c) =~ "伸指狠狠地点向沙袋"
      assert out_text(c) == "你对「基本指法」有了新的领悟。\n"
      assert final_char(c).meta.vitals.qi == 450
      assert Stats.skill(final_char(c).meta.stats, "finger") > 10
    end

    test "qi <= 25 只播动作不扣气不领悟" do
      c =
        conn(
          room_id: @liangong,
          vitals: %Vitals{qi: 25, max_qi: 500},
          stats: %Stats{skills: %{"strike" => 10}}
        )

      c = Liangong.Practice.run(c, %{verb: "da", trailing: "", room_id: @liangong})
      assert channel_text(c) =~ "挥起一掌猛击向牛皮纸册"
      assert out_text(c) == ""
      assert final_char(c).meta.vitals.qi == 25
    end
  end

  describe "shantang do_serve" do
    test "非全真教 / 持米饭 / 房内有水碗三道拒绝" do
      assert out_text(Shantang.Serve.run(conn(room_id: @shantang), %{room_id: @shantang})) ==
               "火工道人大眼一瞪，说道：你是哪来的，敢来混饭吃！\n"

      family_conn = conn(room_id: @shantang, family: %{name: "全真教"})

      with_rice = %{
        family_conn
        | character: %{family_conn.character | inventory: [inst("i1", "quanzhen:rice")]}
      }

      assert out_text(Shantang.Serve.run(with_rice, %{room_id: @shantang})) ==
               "火工道人眉头一皱，说道：吃完了再拿，别浪费食物。\n"

      bowl = inst("bowl_probe", "quanzhen:bowl")
      assert :ok = Room.add_item(@shantang, bowl)

      assert out_text(Shantang.Serve.run(family_conn, %{room_id: @shantang})) ==
               "火工道人眉头一皱，说道：吃完了再拿，别浪费食物。\n"

      assert :ok = Room.remove_item(@shantang, bowl.id)

      assert channel_text(Shantang.Serve.run(family_conn, %{room_id: @shantang})) =~
               "火工道人将热气腾腾的饭菜递到你手中"
    end

    test "ricewater > 0 发米饭+水碗并递减；用完播歉声" do
      c = conn(room_id: @shantang, family: %{name: "全真教"})
      c = Shantang.Serve.run(c, %{room_id: @shantang})
      assert channel_text(c) =~ "火工道人将热气腾腾的饭菜递到你手中，笑道：你慢用。"
      assert Room.get_state_by_id(@shantang, "ricewater") == 4
      assert Enum.any?(final_char(c).inventory, &(&1.item_id == "quanzhen:rice"))
      assert Enum.any?(final_char(c).inventory, &(&1.item_id == "quanzhen:bowl"))

      Room.put_state_by_id(@shantang, "ricewater", 0)

      c =
        Shantang.Serve.run(conn(inventory: [], room_id: @shantang, family: %{name: "全真教"}), %{
          room_id: @shantang
        })

      assert channel_text(c) =~ "嗨，吃的喝的都没了。"
    end
  end

  # ---- valid_leave / NPC init ------------------------------------------

  describe "房间守卫与 NPC init" do
    test "jingxiushi east：非全真教且刘处玄在场拦截，全真教放行" do
      liu = %{id: "quanzhen:liu", name: "刘处玄", meta: %{aliases: ["liu chuxuan"]}}
      context = %{characters: [liu]}
      room = %Room{id: @jingxiushi, exit_vetoes: []}

      assert @handler.check_exit_vetoes(room, context, conn().character, "east") ==
               {:deny, "刘处玄伸手拦住你道：后面是本教祖师清修之地，请止步。\n"}

      member = conn(family: %{name: "全真教"}).character
      assert @handler.check_exit_vetoes(room, context, member, "east") == :allow
      assert @handler.check_exit_vetoes(room, context, conn().character, "west") == :allow
    end

    test "bing / wujiang killer init 与 bing accept_fight" do
      npc = %{id: "quanzhen:bing", name: "官兵", room_id: @laojundian}
      player = %{pid: self(), id: "player:quanzhen"}
      c = conn(room_id: @laojundian, temp: %{"killer_probe" => 1})
      # 验证正常进屋不报错（CallOut 需真实 NPC 进程）
      assert QuanzhenNpcInit.init(npc, player, c) == :skip
      assert QuanzhenBing.engage_decide(npc, player, "fight") == :allow
      engage = %{engage: %{fight: %{accept: true, handler: "Kantele.NPC.QuanzhenBing"}}}
      assert EngageRule.engage_rule(engage, "fight").handler == "Kantele.NPC.QuanzhenBing"
      assert EngageRule.decide(engage, "fight", "官兵", npc, player) == :allow
    end
  end

  # ---- accept_object ---------------------------------------------------

  describe "seller / zhangyao accept_object" do
    defp reply_pid do
      pid = self()
      %{reply_to: pid, from_name: "测试玩家", from_temp_tmark_yao: 1}
    end

    defp take_result do
      receive do
        %Event{topic: "give_character_object/result", data: data} -> data
      after
        500 -> flunk("未收到 give_character_object/result")
      end
    end

    test "seller 四道门：非钱/缺货/未问药/面值不足/成功发何首乌" do
      npc = %{id: "quanzhen:seller", room_id: @seller_room}
      gold = inst("ig", "clone_lib:gold", %{amount: 10_000})
      coin = inst("ic", "clone_lib:coin", %{amount: 100})

      QuanzhenSellerAccept.handle(conn(), npc, inst("ix", "quanzhen:fuling"), reply_pid(), "测试玩家")
      assert take_result().reason == "小贩诧异地说道：你给我这个干什么？"

      Room.put_state_by_id(@seller_room, "quanzhen_seller/count", 0)
      QuanzhenSellerAccept.handle(conn(), npc, gold, reply_pid(), "测试玩家")
      assert take_result().reason == "小贩抱歉地说道：实在对不住，现在我手里也没货了？"

      Room.put_state_by_id(@seller_room, "quanzhen_seller/count", 3)

      QuanzhenSellerAccept.handle(
        conn(),
        npc,
        gold,
        Map.delete(reply_pid(), :from_temp_tmark_yao),
        "测试玩家"
      )

      assert take_result().reason == "小贩疑惑地说道：我又不是乞丐，你没事给我钱干嘛？"

      QuanzhenSellerAccept.handle(conn(), npc, coin, reply_pid(), "测试玩家")
      assert take_result().reason == "小贩阴笑着说道：嘿嘿，给我这么多钱哪。"

      QuanzhenSellerAccept.handle(conn(), npc, gold, reply_pid(), "测试玩家")

      assert take_result() == %{
               ok: true,
               instance_id: "ig",
               message: "小贩说道：既然您出得起价钱，这味药可就归您了。\n",
               grant_items: ["quanzhen:shouwu"]
             }

      assert Room.get_state_by_id(@seller_room, "quanzhen_seller/count") == 2
    end

    test "zhangyao 双材料状态机：龟甲→茯苓炼成、重复拒收、非材料拒绝" do
      npc = %{id: "quanzhen:zhangyao", room_id: @zhangyao_room}
      guijia = inst("gj", "clone_lib:guijia")
      fuling = inst("fl", "quanzhen:fuling")

      QuanzhenZhangyaoAccept.handle(
        conn(),
        npc,
        inst("bad", "quanzhen:rice"),
        reply_pid(),
        "测试玩家"
      )

      assert take_result().reason == "掌药道长摇头道：这不是配药的材料。"

      QuanzhenZhangyaoAccept.handle(conn(), npc, guijia, reply_pid(), "测试玩家")
      assert take_result().message == "掌药道长接过龟甲，笑道：龟甲有了，就缺茯苓了。\n"

      QuanzhenZhangyaoAccept.handle(conn(), npc, guijia, reply_pid(), "测试玩家")
      assert take_result().reason == "掌药道长摇了摇头，说道：这龟甲我已经有了。"

      QuanzhenZhangyaoAccept.handle(conn(), npc, fuling, reply_pid(), "测试玩家")
      assert take_result().grant_items == ["quanzhen:gao"]
      refute Room.get_state_by_id(@zhangyao_room, "quanzhen_zhangyao/guijia")
      refute Room.get_state_by_id(@zhangyao_room, "quanzhen_zhangyao/fuling")
    end

    test "zhangyao 茯苓先行再龟甲同样炼成（保留原版「接过龟甲」文案）" do
      npc = %{id: "quanzhen:zhangyao", room_id: @zhangyao_room}
      guijia = inst("gj2", "clone_lib:guijia")
      fuling = inst("fl2", "quanzhen:fuling")

      QuanzhenZhangyaoAccept.handle(conn(), npc, fuling, reply_pid(), "测试玩家")
      assert take_result().message == "掌药道长接过茯苓，笑道：茯苓有了，就缺龟甲了。\n"

      QuanzhenZhangyaoAccept.handle(conn(), npc, guijia, reply_pid(), "测试玩家")
      assert take_result().message =~ "掌药道长接过龟甲，说道：龟甲和茯苓都有了"
    end

    test "GiveEvent.result_character_object grant_items 发放实物" do
      c =
        GiveEvent.result_character_object(conn(), %Event{
          topic: "give_character_object/result",
          data: %{ok: true, instance_id: "ig", message: "给你。\n", grant_items: ["quanzhen:shouwu"]}
        })

      assert Enum.any?(final_char(c).inventory, &(&1.item_id == "quanzhen:shouwu"))
      assert out_text(c) == "给你。\n"
    end
  end

  # ---- only_do_effect --------------------------------------------------

  describe "ItemEats 全真四味药" do
    test "gao pill_drug 未清时拒服且不销毁；正常服食上 pill_drug + 忙 + 销毁" do
      instance = inst("gao1", "quanzhen:gao")

      c =
        conn(
          vitals: %Vitals{qi: 500, max_qi: 500, jingli: 10, max_jingli: 500},
          inventory: [instance]
        )

      blocked =
        ItemEats.eat(
          %{c | session: %{"conditions" => %{"pill_drug" => 100}}},
          instance,
          item("quanzhen:gao", "龟苓膏"),
          c.character
        )

      assert {:done, bc} = blocked
      assert out_text(bc) =~ "你觉得现在内息未定"
      assert Enum.any?(final_char(bc).inventory, &(&1.id == "gao1"))

      {:done, c2} = ItemEats.eat(c, instance, item("quanzhen:gao", "龟苓膏"), c.character)
      assert out_text(c2) =~ "你只觉得精神健旺之极"
      assert channel_text(c2) =~ "服下一块龟苓膏，急忙开始运功吸收药力"
      assert final_char(c2).meta.vitals.jingli == final_char(c2).meta.vitals.max_jingli
      assert final_char(c2).meta.vitals.max_jingli > 500
      assert Combat.busy?(final_char(c2).meta.combat)
      refute Enum.any?(final_char(c2).inventory, &(&1.id == "gao1"))
    end

    test "shanshen 满气血拒服；受损则 max_qi +200 并销毁" do
      instance = inst("ss1", "quanzhen:shanshen")
      full = conn(vitals: %Vitals{qi: 480, max_qi: 500, base_qi: 500}, inventory: [instance])

      assert {:done, c} =
               ItemEats.eat(full, instance, item("quanzhen:shanshen", "老山参"), full.character)

      assert out_text(c) == "你现在没有必要服用这支老山参。\n"
      assert Enum.any?(final_char(c).inventory, &(&1.id == "ss1"))

      hurt = conn(vitals: %Vitals{qi: 200, max_qi: 250, base_qi: 500}, inventory: [instance])

      assert {:done, c2} =
               ItemEats.eat(hurt, instance, item("quanzhen:shanshen", "老山参"), hurt.character)

      assert channel_text(c2) =~ "吃下一株老山参"
      assert final_char(c2).meta.vitals.max_qi == 450
      refute Enum.any?(final_char(c2).inventory, &(&1.id == "ss1"))
    end

    test "shouwu max_jingli < 100 提升 2 点，否则无效，两者均触发 unconcious" do
      instance = inst("sw1", "quanzhen:shouwu")

      low =
        conn(
          vitals: %Vitals{qi: 500, max_qi: 500, jingli: 10, max_jingli: 50},
          inventory: [instance]
        )

      assert {:done, c} =
               ItemEats.eat(low, instance, item("quanzhen:shouwu", "何首乌"), low.character)

      assert out_text(c) =~ "只觉得精神健旺之极"

      assert final_char(c).meta.vitals.max_jingli ==
               min(52, JingliLimit.current(low.character.meta.stats, low.character))

      refute Enum.any?(final_char(c).inventory, &(&1.id == "sw1"))

      high =
        conn(
          vitals: %Vitals{qi: 500, max_qi: 500, jingli: 100, max_jingli: 200},
          inventory: [instance]
        )

      assert {:done, c2} =
               ItemEats.eat(high, instance, item("quanzhen:shouwu", "何首乌"), high.character)

      assert out_text(c2) =~ "但是好象没什么用"
      refute Enum.any?(final_char(c2).inventory, &(&1.id == "sw1"))
    end

    test "fuling 播报并销毁" do
      instance = inst("fl1", "quanzhen:fuling")
      c = conn(inventory: [instance])
      assert {:done, c2} = ItemEats.eat(c, instance, item("quanzhen:fuling", "茯苓"), c.character)
      assert out_text(c2) == "你三口两口把茯苓吃了下去。\n"
      refute Enum.any?(final_char(c2).inventory, &(&1.id == "fl1"))
    end
  end
end
