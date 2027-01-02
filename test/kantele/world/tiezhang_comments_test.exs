defmodule Kantele.World.TiezhangCommentsTest.FakeRoom do
  use GenServer

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  def reset(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) -> GenServer.call(pid, :reset)
      _ -> :ok
    end
  end

  @impl true
  def init({room_id, opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{
         id: room_id,
         state: Keyword.get(opts, :state, %{}),
         flags: Keyword.get(opts, :flags, [])
       },
       private: %{characters: [], item_instances: []}
     }}
  end

  @impl true
  def handle_call(:reset, _from, state) do
    {:reply, :ok,
     %{
       state
       | data: %Kantele.World.Room{id: state.data.id, state: %{}},
         private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.TiezhangCommentsTest do
  @moduledoc """
  #51 `data/world/tiezhang.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.World.Item.Instance, as: ItemInstance
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.Util.TreeMap

  alias Kantele.World.{
    Container,
    ItemActionHandlers,
    Items,
    Loader,
    Room,
    RoomActionHandlers,
    RoomItemInit,
    Trap
  }

  alias Kantele.World.Item.Liquid

  alias Kantele.World.ItemActions.{
    TiezhangHaigu,
    TiezhangShanshuiJiao,
    TiezhangWumuYishuDu,
    TiezhangYcjJian,
    TiezhangZhangpuDu
  }

  alias Kantele.World.RoomActions.Tiezhang.Hhyuan3.Cross
  alias Kantele.World.RoomActions.Tiezhang.Lgfang.Cha
  alias Kantele.World.RoomActions.Tiezhang.Mzfeng.Caiqi
  alias Kantele.World.RoomActions.Tiezhang.Shishi.Qian
  alias Kantele.World.RoomActions.Tiezhang.Wmfeng.Move
  alias Kantele.World.TiezhangCommentsTest.FakeRoom
  alias Kantele.World.Trap.{TiezhangGuards, TiezhangThorns}

  @room_ids [
    "tiezhang:mishi",
    "tiezhang:hhyuan_3",
    "tiezhang:shishi",
    "tiezhang:wmfeng",
    "tiezhang:lgfang",
    "tiezhang:mzfeng",
    "tiezhang:shanlu_6"
  ]

  defp player(opts) do
    opts = if is_list(opts), do: Enum.into(opts, %{}), else: opts

    %Character{
      id: Map.get(opts, :id, "player:tiezhang"),
      name: Map.get(opts, :name, "测试玩家"),
      pid: Map.get(opts, :pid, self()),
      room_id: Map.get(opts, :room_id, "tiezhang:guangchang"),
      inventory: Map.get(opts, :inventory, []),
      meta: %PlayerMeta{
        stats: Map.get(opts, :stats, Stats.new()),
        vitals: Map.get(opts, :vitals, Vitals.new()),
        combat: Map.get(opts, :combat, %Combat{}),
        env: Map.get(opts, :env, %{}),
        temp: Map.get(opts, :temp, %{}),
        family: Map.get(opts, :family, nil)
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

  defp channel_text(conn) do
    (conn.private.channel_changes || [])
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  defp item(world, key), do: Enum.find(world.items, &(&1.id == "tiezhang:#{key}"))
  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "tiezhang:#{key}"))

  defp instance(item_id, meta \\ %{}) do
    %ItemInstance{
      id: ItemInstance.generate_id(),
      item_id: item_id,
      meta: meta,
      created_at: DateTime.utc_now()
    }
  end

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    world = Kantele.World.TestWorld.load()

    for item <- world.items do
      Items.put(item.id, item)
    end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    %{world: world}
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  test "静态配置：UCL 物品 actions 列表化、房间 handler 与 trap 条件", %{world: world} do
    parsed = Elias.parse(File.read!("data/world/tiezhang.ucl"))

    [g] = get_in(parsed, [:rooms, :guangchang, :valid_leave])
    assert g.condition == "tiezhang_guangchang_guard(me, dir)"
    assert g.direction == "northup"

    [s] = get_in(parsed, [:rooms, :shanmen, :valid_leave])
    assert s.condition == "tiezhang_shanmen_guard(me, dir)"
    assert s.direction == "northup"
    assert get_in(parsed, [:rooms, :shanmen, :item_desc, :paizi]) == "“擅入者--死”"

    assert get_in(parsed, [:items, :shanshui, :actions]) == [
             %{verb: "jiao", handler: "do_jiao_shanshui"},
             %{verb: "water", handler: "do_jiao_shanshui"}
           ]

    assert get_in(parsed, [:items, :zhangpu, :actions]) == [
             %{verb: "du", handler: "do_du_zhangpu"},
             %{verb: "study", handler: "do_du_zhangpu"}
           ]

    assert ItemActionHandlers.lookup("do_jiao_shanshui") ==
             {:ok, {TiezhangShanshuiJiao, :run}}

    assert ItemActionHandlers.lookup("do_du_wumu") == {:ok, {TiezhangWumuYishuDu, :run}}
    assert ItemActionHandlers.lookup("do_jian_ycj") == {:ok, {TiezhangYcjJian, :run}}
    assert ItemActionHandlers.lookup("do_du_zhangpu") == {:ok, {TiezhangZhangpuDu, :run}}
    assert ItemActionHandlers.lookup("do_move_haigu") == {:ok, {TiezhangHaigu, :run}}
    assert ItemActionHandlers.lookup("do_move_haigu_1") == {:ok, {TiezhangHaigu, :run}}

    assert RoomActionHandlers.lookup("tiezhang:lgfang", "do_cha") == {:ok, {Cha, :run}}
    assert RoomActionHandlers.lookup("tiezhang:mzfeng", "do_caiqi") == {:ok, {Caiqi, :run}}
    assert RoomActionHandlers.lookup("tiezhang:shishi", "do_qian") == {:ok, {Qian, :run}}
    assert RoomActionHandlers.lookup("tiezhang:hhyuan_3", "do_cross") == {:ok, {Cross, :run}}
    assert RoomActionHandlers.lookup("tiezhang:wmfeng", "do_move") == {:ok, {Move, :run}}

    assert item(world, "haigu").meta.no_get == 1
    assert item(world, "ycj").meta.damage == 1000
    assert item(world, "wumu_yishu").meta.no_drop == 1
    assert item(world, "zhangpu").meta.weight == 600
    assert Liquid.definition(item(world, "qingshui_hulu")).remaining == 10
  end

  test "hclu 四房荆棘：按方向只触发一次，扣 qi 50 且不拦移动", %{world: world} do
    expected = [{:text, "你的双腿被荆棘刺破，鲜血流了出来。\n"}, {:damage, :qi, 50}]

    for {key, dirs} <- [
          {"hclu", ["northup", "southeast"]},
          {"hclu_2", ["northwest", "southdown"]},
          {"hclu_3", ["northup", "southeast"]},
          {"hclu_4", ["northup", "southdown"]}
        ],
        dir <- dirs do
      r = room(world, key)
      assert {:allow, effects} = Trap.dispatch(r, player(%{}), dir)
      assert effects == expected
    end

    hclu = room(world, "hclu")
    assert {:allow, []} = Trap.dispatch(hclu, player(%{}), "north")

    assert {:allow, [{:text, _}, {:damage, :qi, 50}]} =
             TiezhangThorns.evaluate(player(%{}), "northup", hclu)
  end

  test "guangchang / shanmen 守卫 trap：门派、方向、守卫在场与豁免", %{world: world} do
    guangchang = room(world, "guangchang")
    feng = [%{name: "冯勇", aliases: ["feng yong"]}]
    with_guard = Map.put(guangchang, :characters, feng)
    outsider = player(%{})

    assert {:block, msg, []} = Trap.dispatch(with_guard, outsider, "northup")
    assert msg == "冯勇身形一晃，忽然挡住你，厉声说道：这位壮士不是本帮弟子，休得在本帮乱闯。\n"
    assert {:allow, []} = Trap.dispatch(with_guard, outsider, "south")
    assert {:allow, []} = Trap.dispatch(Map.put(guangchang, :characters, []), outsider, "northup")

    assert {:allow, []} = Trap.dispatch(with_guard, player(%{family: %{name: "铁掌帮"}}), "northup")

    exempt = player(%{env: TreeMap.set(%{}, ["move_party", "绝情谷--铁掌帮"], 1)})

    assert {:allow, []} = Trap.dispatch(with_guard, exempt, "northup")

    shanmen = room(world, "shanmen")
    guard = [%{name: "黑衣帮众", aliases: ["heiyi bangzhong"]}]
    with_guard = Map.put(shanmen, :characters, guard)

    strong = player(%{stats: %{Stats.new() | combat_exp: 10_000}})

    assert {:block, msg, []} = Trap.dispatch(with_guard, strong, "northup")
    assert msg == "黑衣帮众抽刀拦住你的去路，说道：“你不是铁掌帮弟子，不能上山！\n"

    weak = player(%{stats: %{Stats.new() | combat_exp: 9_999}})
    assert {:allow, []} = Trap.dispatch(with_guard, weak, "northup")

    member = player(%{stats: %{Stats.new() | combat_exp: 10_000}, family: %{name: "铁掌帮"}})

    assert {:allow, []} = Trap.dispatch(with_guard, member, "northup")
    assert {:allow, []} = Trap.dispatch(Map.put(shanmen, :characters, []), strong, "northup")
    assert {:allow, []} = Trap.dispatch(with_guard, strong, "southdown")

    assert {:allow, []} = TiezhangGuards.guangchang(outsider, "northup", %{characters: []})
    assert {:allow, []} = TiezhangGuards.shanmen(outsider, "southdown", %{characters: guard})
  end

  test "mishi on_enter：轻功 <= 30 被瀑布冲出并受伤，> 30 不受影响" do
    p =
      player(%{
        room_id: "tiezhang:mishi",
        stats: Stats.set_skill(Stats.new(), "dodge", 30),
        vitals: %Vitals{Vitals.new() | qi: 500, max_qi: 1000}
      })

    c = RoomItemInit.on_enter(conn(p), "tiezhang:mishi")
    cur = current(c)
    assert cur.room_id == "tiezhang:hhyuan_3"
    assert cur.meta.vitals.qi == 450
    assert cur.meta.vitals.max_qi == 950
    assert text(c) =~ "你从瀑布中摔了出来，只觉得浑身无处不疼，还受了几处伤。\n"
    assert channel_text(c) =~ "被瀑布冲得左摇右晃，难以站稳，身体不由自主的摔出瀑布之外！"
    assert channel_text(c) =~ "只见测试玩家从瀑布中摔了出来，躺在地上半天爬不起来！"

    safe =
      player(%{
        room_id: "tiezhang:mishi",
        stats: Stats.set_skill(Stats.new(), "dodge", 31),
        vitals: %Vitals{Vitals.new() | qi: 500, max_qi: 1000}
      })

    c2 = RoomItemInit.on_enter(conn(safe), "tiezhang:mishi")
    assert current(c2).room_id == "tiezhang:mishi"
    assert current(c2).meta.vitals.qi == 500
  end

  test "haigu / haigu_1 do_move：显字取书、重复劝退、毒气致死、钢针晕倒移送", %{world: world} do
    book = instance("tiezhang:wumu_yishu")
    item_def = item(world, "haigu")
    inst = instance("tiezhang:haigu")
    :ok = Room.add_item("tiezhang:shishi", inst)

    params = %{
      handler: "do_move_haigu",
      verb: "move",
      trailing: "haigu",
      item: item_def,
      instance: inst,
      room_id: "tiezhang:shishi"
    }

    # 未显字 → 毒气
    poison = player(%{room_id: "tiezhang:shishi"})
    c1 = TiezhangHaigu.run(conn(poison), params)
    assert channel_text(c1) =~ "突然从骸骨的下面冒出一股毒气，钻进{npc}的鼻子中。"
    assert current(c1).meta.temp["last_damage_from"] == "中毒"
    assert Map.get(current(c1).meta, :damage, %{}) |> Map.get(:ghost) == true

    # 已显字且无书 → 发书并移除骸骨
    ready = player(%{room_id: "tiezhang:shishi", temp: %{"wumu_shanshui" => 1}})
    c2 = TiezhangHaigu.run(conn(ready), params)
    assert channel_text(c2) =~ "发现下面有一本书，{npc}急忙拣起揣到怀中。"
    assert channel_text(c2) =~ "那骸骨突然迎头向{npc}扑将下来"
    assert Enum.any?(current(c2).inventory, &(&1.item_id == "tiezhang:wumu_yishu"))
    refute Enum.any?(Room.item_instances_by_id("tiezhang:shishi"), &(&1.id == inst.id))

    # 已显字且已持书 → 劝退
    has_book =
      player(%{room_id: "tiezhang:shishi", temp: %{"wumu_shanshui" => 1}, inventory: [book]})

    c3 = TiezhangHaigu.run(conn(has_book), params)
    assert channel_text(c3) =~ "骸骨急道：书都拿到了还不快滚"

    # 参数不匹配 → :not_handled
    assert TiezhangHaigu.run(conn(ready), %{params | trailing: "other"}) == :not_handled

    # haigu_1 钢针
    inst1 = instance("tiezhang:haigu_1")

    c4 =
      TiezhangHaigu.run(
        conn(player(%{room_id: "tiezhang:shishi", vitals: %Vitals{Vitals.new() | qi: 150}})),
        %{
          handler: "do_move_haigu_1",
          verb: "move",
          trailing: "haigu",
          item: item(world, "haigu_1"),
          instance: inst1,
          room_id: "tiezhang:shishi"
        }
      )

    assert channel_text(c4) =~ "突然从骸骨的身后射出一枚钢针，刺入{npc}的体内。"
    assert current(c4).room_id == "tiezhang:shanlu_6"
    assert current(c4).meta.vitals.qi == 0
  end

  test "shanshui do_jiao：液体递减 + wumu_shanshui 标记、空容器与无容器文案", %{world: world} do
    shanshui = item(world, "shanshui")
    params = %{verb: "jiao", trailing: "shanshui", item: shanshui, room_id: "tiezhang:shishi"}

    none = player(%{inventory: [instance("tiezhang:shanshui")]})
    c0 = TiezhangShanshuiJiao.run(conn(none), params)
    assert text(c0) == "你的身上没有带盛水的器具！\n"

    empty_hulu = instance("tiezhang:qingshui_hulu", %{"liquid_remaining" => 0})
    empty = player(%{inventory: [instance("tiezhang:shanshui"), empty_hulu]})
    c1 = TiezhangShanshuiJiao.run(conn(empty), params)
    assert text(c1) == "你的清水葫芦已经空了，再也挤不出一滴清水了！\n"

    hulu = instance("tiezhang:qingshui_hulu")
    full = player(%{inventory: [instance("tiezhang:shanshui"), hulu]})
    c2 = TiezhangShanshuiJiao.run(conn(full), params)
    assert text(c2) =~ "你从清水葫芦里倒出些清水来，涂在画上。\n"
    assert text(c2) =~ "忽见画的右下角依稀露出几行字迹：“..穆遗书，..铁掌..，中....峰，第二..节。”\n"
    cur = current(c2)
    assert cur.meta.temp["wumu_shanshui"] == 1
    [updated_hulu] = Enum.filter(cur.inventory, &(&1.id == hulu.id))
    assert Liquid.state(item(world, "qingshui_hulu"), updated_hulu).remaining == 9

    assert TiezhangShanshuiJiao.run(conn(full), %{params | trailing: "other"}) == :not_handled
  end

  test "wumu_yishu do_du：首次 int+1 并置 mark/+int，重复只给奇书文案", %{world: world} do
    item_def = item(world, "wumu_yishu")
    params = %{verb: "du", trailing: "yishu", item: item_def, room_id: "tiezhang:shishi"}
    p = player(%{stats: %{Stats.new() | int: 20}})

    c1 = TiezhangWumuYishuDu.run(conn(p), params)
    assert text(c1) =~ "你随手翻阅，但见一字一句之间，无不阐明临阵对敌的妙法，不禁大声赞叹！\n"
    assert text(c1) =~ "你的悟性提高了！\n"
    cur = current(c1)
    assert cur.meta.stats.int == 21
    assert TreeMap.query(cur.meta.env, ["mark", "+int"]) == 1

    c2 = TiezhangWumuYishuDu.run(conn(cur), params)
    assert text(c2) == "这可真是一部兵法奇书呀！！！\n"
    assert current(c2).meta.stats.int == 21

    assert TiezhangWumuYishuDu.run(conn(cur), %{params | trailing: "other"}) == :not_handled
  end

  test "zhangpu do_du：门控链、neili 档位与成功提升 tie-zhang", %{world: world} do
    item_def = item(world, "zhangpu")
    room_id = "tiezhang:lgfang"
    params = %{verb: "du", trailing: "zhangpu", item: item_def, room_id: room_id}

    base_stats =
      Stats.new()
      |> Stats.set_skill("literate", 1)
      |> Stats.set_skill("tie-zhang", 50)
      |> Map.put(:combat_exp, 1_000_000)

    run = fn opts ->
      p = player(Map.merge(%{room_id: room_id, stats: base_stats}, opts))
      TiezhangZhangpuDu.run(conn(p), params)
    end

    assert TiezhangZhangpuDu.run(conn(player(%{room_id: room_id})), %{params | trailing: "x"}) ==
             :not_handled

    assert text(run.(%{combat: %Combat{busy: 1}})) == "你现在正忙着呢。\n"
    assert text(run.(%{combat: %Combat{enemies: [%{}]}})) == "你无法在战斗中专心下来研读新知！\n"

    illiterate = %{base_stats | skills: Map.delete(base_stats.skills, "literate")}
    assert text(run.(%{stats: illiterate})) == "你是个文盲，先学点文化(literate)吧。\n"

    assert text(run.(%{vitals: %{Vitals.new() | jing: 29}})) ==
             "你现在过于疲倦，无法专心下来研读新知。\n"

    shallow = Stats.set_skill(base_stats, "tie-zhang", 121)

    assert text(run.(%{stats: shallow})) ==
             "你研读了一会儿，但是发现上面所说的对你而言都太浅显了，没有学到任何东西。\n"

    deep = Stats.set_skill(base_stats, "tie-zhang", 49)

    assert text(run.(%{stats: deep})) ==
             "你研读了一会儿，但是发现上面所述的对你而言都太深奥了，没有学到任何东西。\n"

    assert text(run.(%{vitals: %{Vitals.new() | neili: 9}})) ==
             "你内力不够，无法钻研这么高深的武功。\n"

    low_exp = %{base_stats | combat_exp: 0}

    assert text(run.(%{stats: low_exp})) == "你的实战经验不足，再怎么读也没用。\n"

    # 三档 neili：50→10，61→20，101→30
    for {level, lost} <- [{50, 10}, {61, 20}, {101, 30}] do
      stats = Stats.set_skill(base_stats, "tie-zhang", level)
      vitals = %{Vitals.new() | jing: 100, neili: 200}
      c = run.(%{stats: stats, vitals: vitals})
      assert text(c) =~ "你研读《铁掌掌谱》，颇有心得。\n"
      cur = current(c)
      assert cur.meta.vitals.jing == 75
      assert cur.meta.vitals.neili == 200 - lost
      assert Stats.skill(cur.meta.stats, "tie-zhang") == level + 30
      assert channel_text(c) =~ "测试玩家"
    end
  end

  test "lgfang do_cha / mzfeng do_caiqi：门控链与练功成功" do
    lg_params = %{verb: "charu", trailing: "huo", room_id: "tiezhang:lgfang"}

    strike50 =
      Stats.new()
      |> Stats.set_skill("strike", 50)
      |> Map.put(:combat_exp, 1_000_000)

    lg = fn opts ->
      p = player(Map.merge(%{room_id: "tiezhang:lgfang", stats: strike50}, opts))
      Cha.run(conn(p), lg_params)
    end

    assert text(
             Cha.run(conn(player(%{room_id: "tiezhang:lgfang"})), %{lg_params | trailing: "x"})
           ) ==
             "你想往哪儿插呀！\n"

    assert text(lg.(%{combat: %Combat{busy: 1}})) == "你现在正忙着呢。\n"

    low = Stats.set_skill(strike50, "strike", 29)

    assert text(lg.(%{stats: low})) ==
             "你将双手插入镬中，灼热的铁沙登时烫得你怪叫不止，看来还是吧掌法练高点再来吧。\n"

    high = Stats.set_skill(strike50, "strike", 101)

    assert text(lg.(%{stats: high})) ==
             "你将双手插入镬中，发现用铁沙练习已丝毫提高不了你的掌法了。\n"

    no_exp = %{strike50 | combat_exp: 0}
    assert text(lg.(%{stats: no_exp})) == "你的实战经验不够，无法再加深你的掌法！\n"

    assert text(lg.(%{vitals: %{Vitals.new() | qi: 39}})) ==
             "你觉得一股热气直逼上来，焦燥难当。还是休息一下再接着练吧！\n"

    ok = lg.(%{vitals: %{Vitals.new() | qi: 100}})
    assert current(ok).meta.vitals.qi == 70
    assert Stats.skill(current(ok).meta.stats, "strike") == 90
    assert channel_text(ok) =~ "将双手插进镬中的铁沙里。"
    assert text(ok) =~ "灼热的铁沙将你的双手烫得通红，你觉得双手登时变得更加强壮有力了。\n"

    mz_params = %{verb: "caiqi", trailing: "song", room_id: "tiezhang:mzfeng"}

    force50 =
      Stats.new()
      |> Stats.set_skill("force", 50)
      |> Map.put(:combat_exp, 1_000_000)

    mz = fn opts ->
      p = player(Map.merge(%{room_id: "tiezhang:mzfeng", stats: force50}, opts))
      Caiqi.run(conn(p), mz_params)
    end

    bad = Caiqi.run(conn(player(%{room_id: "tiezhang:mzfeng"})), %{mz_params | trailing: "x"})
    assert channel_text(bad) =~ "你想干什么？"
    assert text(mz.(%{combat: %Combat{busy: 1}})) == "你现在正忙着呢。\n"

    assert text(mz.(%{stats: Stats.set_skill(force50, "force", 101)})) ==
             "依照你的内功修为已经再无法从树中吸取任何东西了！\n"

    assert text(mz.(%{stats: Stats.set_skill(force50, "force", 29)})) ==
             "你的内功修为太低了，没办法从树中采气！\n"

    assert text(mz.(%{stats: %{force50 | combat_exp: 0}})) ==
             "你的实战经验不够，无法再加深你的内功！\n"

    assert text(mz.(%{vitals: %{Vitals.new() | jing: 39}})) ==
             "你忽然觉得精神不济，无法控制体内的真气！\n"

    ok2 = mz.(%{vitals: %{Vitals.new() | jing: 100}})
    assert current(ok2).meta.vitals.jing == 70
    assert Stats.skill(current(ok2).meta.stats, "force") == 50 + 13
    assert channel_text(ok2) =~ "闭上双眼，双手紧紧地贴住树干，开始缓缓吐呐练功。"
  end

  test "shishi do_qian / hhyuan_3 do_cross / wmfeng do_move 失败门控", %{world: world} do
    qian = %{verb: "qian", trailing: "shouyin", room_id: "tiezhang:shishi"}

    assert text(Qian.run(conn(player(%{room_id: "tiezhang:shishi"})), %{qian | trailing: "x"})) ==
             "你要干什么？\n"

    low =
      player(%{room_id: "tiezhang:shishi", stats: Stats.set_skill(Stats.new(), "tie-zhang", 49)})

    c_low = Qian.run(conn(low), qian)
    assert channel_text(c_low) =~ "将双手嵌在石桌的手印上，结果什么都没有发生。\n"
    assert current(c_low).inventory == []

    no_book =
      player(%{room_id: "tiezhang:shishi", stats: Stats.set_skill(Stats.new(), "tie-zhang", 50)})

    c_empty = Qian.run(conn(no_book), qian)
    assert text(c_empty) == "\n你将双手嵌在石桌的手印上，只听「轰隆隆」一阵闷响，石桌移开，可是下面什么也没有。\n"

    Room.put_state_by_id("tiezhang:shishi", "mishi_book", 1)
    c_ok = Qian.run(conn(no_book), qian)
    assert Room.get_state_by_id("tiezhang:shishi", "mishi_book") == 0
    assert Enum.any?(current(c_ok).inventory, &(&1.item_id == "tiezhang:zhangpu"))
    assert channel_text(c_ok) =~ "石桌下豁然有一本书籍。"
    assert channel_text(c_ok) =~ "见状大喜，立忙将其拣了起来。"

    cross =
      Cross.run(conn(player(%{room_id: "tiezhang:hhyuan_3"})), %{
        verb: "cross",
        trailing: "pubu",
        room_id: "tiezhang:hhyuan_3"
      })

    assert text(cross) == "你要往哪儿穿？\n"

    move = %{verb: "move", trailing: "bei", room_id: "tiezhang:wmfeng"}

    assert text(Move.run(conn(player(%{room_id: "tiezhang:wmfeng"})), %{move | trailing: "x"})) ==
             "你要推什么？\n"

    weak = player(%{room_id: "tiezhang:wmfeng", stats: %{Stats.new() | str: 23}})
    assert text(Move.run(conn(weak), move)) == "你将吃奶的劲都用上了，可还是无法把石碑推开。\n"

    weak_force =
      player(%{
        room_id: "tiezhang:wmfeng",
        stats: Stats.new() |> Map.put(:str, 30) |> Stats.set_skill("force", 99)
      })

    assert text(Move.run(conn(weak_force), move)) == "你推了半天，发现石碑还是纹丝不动。\n"

    assert item(world, "haigu").meta.no_get == 1
  end

  test "haigu1 / haigu2 骸骨容器：首次进入装填藏物并幂等", %{world: world} do
    h1 = instance("tiezhang:haigu1")
    h2 = instance("tiezhang:haigu2")
    :ok = Room.add_item("tiezhang:shishi", h1)
    :ok = Room.add_item("tiezhang:mzfeng", h2)

    RoomItemInit.on_enter(conn(player(%{room_id: "tiezhang:shishi"})), "tiezhang:shishi")
    RoomItemInit.on_enter(conn(player(%{room_id: "tiezhang:mzfeng"})), "tiezhang:mzfeng")

    [loaded1] = Room.item_instances_by_id("tiezhang:shishi")
    assert loaded1.meta["init"] == 1
    assert [child1] = Container.contents(loaded1)
    assert child1.item_id == "clone_lib:parry_book"

    [loaded2] = Room.item_instances_by_id("tiezhang:mzfeng")
    assert loaded2.meta["init"] == 1
    assert [child2] = Container.contents(loaded2)
    assert child2.item_id == "city:duanjian"

    # 再次进入不重复装填
    RoomItemInit.on_enter(conn(player(%{room_id: "tiezhang:shishi"})), "tiezhang:shishi")
    [again] = Room.item_instances_by_id("tiezhang:shishi")
    assert length(Container.contents(again)) == 1

    assert item(world, "haigu1").meta.no_get == 1
  end
end
