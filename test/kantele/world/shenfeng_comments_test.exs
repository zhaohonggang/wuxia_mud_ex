defmodule Kantele.World.ShenfengCommentsTest.FakeRoom do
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
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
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

defmodule Kantele.World.ShenfengCommentsTest do
  @moduledoc """
  #42 `data/world/shenfeng.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance, as: ItemInstance
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}

  alias Kantele.World.{
    ExitVetoContext,
    ItemActionHandlers,
    Items,
    Loader,
    LpcCondition,
    Room,
    RoomActionHandlers,
    RoomItemInit,
    RoomLeaveHandlers,
    SingletonItems
  }

  alias Kantele.World.Container
  alias Kantele.World.ShenfengCommentsTest.FakeRoom
  alias Kantele.World.RoomActions.Shenfeng.Bridge.Zou
  alias Kantele.World.RoomActions.Shenfeng.Feicui1.{ClothWet, Jump, Skeleton3}
  alias Kantele.World.RoomActions.Shenfeng.Feicui2.{Climb, Zuan}
  alias Kantele.World.RoomActions.Shenfeng.Shamo3.KillUser
  alias Kantele.World.RoomActions.Shenfeng.Shishi
  alias Kantele.World.RoomActions.Shenfeng.Yongdao1
  alias Kantele.World.RoomActions.Shenfeng.{DarkCave, Yushi}

  @room_ids [
    "shenfeng:bridge1",
    "shenfeng:bridge2",
    "shenfeng:feicui1",
    "shenfeng:feicui2",
    "shenfeng:shanjiao",
    "shenfeng:shenfeng",
    "shenfeng:shishi",
    "shenfeng:yongdao1",
    "shenfeng:yongdao2",
    "shenfeng:yushi",
    "shenfeng:caoyuan7",
    "shenfeng:shamo3"
  ]

  defp player(opts) do
    opts = if is_list(opts), do: Enum.into(opts, %{}), else: opts

    %Character{
      id: Map.get(opts, :id, "player:shenfeng"),
      name: Map.get(opts, :name, "测试玩家"),
      pid: Map.get(opts, :pid, self()),
      room_id: Map.get(opts, :room_id, "shenfeng:bridge1"),
      inventory: Map.get(opts, :inventory, []),
      meta: %PlayerMeta{
        stats: Map.get(opts, :stats, Stats.new()),
        vitals: Map.get(opts, :vitals, Vitals.new()),
        combat: Map.get(opts, :combat, %Combat{}),
        env: Map.get(opts, :env, %{}),
        temp: Map.get(opts, :temp, %{})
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
      {:publish, _channel, %Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  defp item(world, key), do: Enum.find(world.items, &(&1.id == "shenfeng:#{key}"))
  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "shenfeng:#{key}"))

  defp veto_check(veto, dir, me),
    do: LpcCondition.check(veto, ExitVetoContext.build(dir: dir, me: me, room: nil, context: %{}))

  defp fire_instance do
    %ItemInstance{
      id: ItemInstance.generate_id(),
      item_id: "xiyu:fire",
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
    SingletonItems.reset()
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  test "静态配置：shibi 10% 物品集、shishi 动态壁述、物品静态字段与动作注册", %{world: world} do
    parsed = Elias.parse(File.read!("data/world/shenfeng.ucl"))
    sets = get_in(parsed, [:room_object_sets, :shibi, :sets])
    assert length(sets) == 10
    assert Enum.count(sets, &(&1 == %{})) == 9
    assert [treasure] = Enum.reject(sets, &(&1 == %{}))
    assert length(treasure.refs) == 3

    # Loader 按 10% 概率随机抽一组（9 空 + 1 宝藏），因此房里可能为空、也可能
    # 恰好刷出宝藏组三件；不变式是「只能出现宝藏组那三件，绝不能是别的物品」。
    assert Enum.all?(Map.get(room(world, "shibi"), :item_instances, []), fn inst ->
             inst.item_id in ["shenfeng:gold", "shenfeng:bixue", "shenfeng:skeleton"]
           end)

    shishi = room(world, "shishi")
    assert shishi.description =~ "伸手不见五指"
    assert shishi.item_desc["wall"]["kind"] == "room_temp_tiers"
    assert hd(shishi.item_desc["wall"]["tiers"])["key"] == "mark/light"

    assert item(world, "dogrou").meta.food_remaining == 4
    assert item(world, "dogrou").meta.food_supply == true
    assert item(world, "dogrou").meta.food == 50
    assert item(world, "hulu").meta.max_liquid == 15
    assert item(world, "hulu").meta.liquid.name == "米酒"
    assert item(world, "hulu").meta.liquid.remaining == 15
    assert item(world, "qcloth").meta.armor_prop.armor == 3
    assert item(world, "ycloth").meta.armor_prop.armor == 3
    assert item(world, "skeleton3").meta.max_encumbrance == 800_000
    assert item(world, "skeleton3").meta.is_container == true

    assert RoomActionHandlers.lookup("shenfeng:bridge1", "do_zou") == {:ok, {Zou, :run}}
    assert RoomActionHandlers.lookup("shenfeng:bridge2", "do_zou") == {:ok, {Zou, :run}}
    assert RoomActionHandlers.lookup("shenfeng:feicui1", "do_jump") == {:ok, {Jump, :run}}
    assert RoomActionHandlers.lookup("shenfeng:feicui2", "do_zuan") == {:ok, {Zuan, :run}}
    assert RoomActionHandlers.lookup("shenfeng:feicui2", "do_climb") == {:ok, {Climb, :run}}
    assert RoomActionHandlers.lookup("shenfeng:shishi", "do_use") == {:ok, {Shishi.Use, :run}}

    assert RoomActionHandlers.lookup("shenfeng:yongdao1", "do_tiao") ==
             {:ok, {Yongdao1.Tiao, :run}}

    assert RoomActionHandlers.lookup("shenfeng:yushi", "do_climb") == {:ok, {Yushi.Climb, :run}}

    assert RoomActionHandlers.lookup("shenfeng:shenfeng", "do_climb") ==
             {:ok, {Kantele.World.RoomActions.Shenfeng.Shenfeng.Climb, :run}}

    assert RoomActionHandlers.lookup("shenfeng:shanjiao", "do_climb") ==
             {:ok, {Kantele.World.RoomActions.Shenfeng.Shanjiao.Climb, :run}}

    assert ItemActionHandlers.lookup("do_move_shenfeng_skeleton") ==
             {:ok, {Kantele.World.ItemActions.LonelyBook, :run}}
  end

  test "bridge1 / bridge2 do_zou：轻功 >= 100 双向过桥" do
    low = player(%{stats: Stats.set_skill(Stats.new(), "dodge", 99)})
    low_conn = Zou.run(conn(low), %{verb: "zou", trailing: "bridge", room_id: "shenfeng:bridge1"})

    assert text(low_conn) =~ "吓得你赶忙收回了脚步"
    assert current(low_conn).room_id == "shenfeng:bridge1"

    assert Zou.run(conn(low), %{verb: "zou", trailing: "other", room_id: "shenfeng:bridge1"})
           |> text() =~ "你要走什么？"

    high = player(%{stats: Stats.set_skill(Stats.new(), "dodge", 100)})
    conn1 = Zou.run(conn(high), %{verb: "zou", trailing: "bridge", room_id: "shenfeng:bridge1"})

    assert current(conn1).room_id == "shenfeng:bridge2"
    assert channel_text(conn1) =~ "只见{npc}轻轻跃上独木桥，飘然而去。"
    assert channel_text(conn1) =~ "{npc}从独木桥上飘然而下，来到了山峰的对面。"

    conn2 =
      Zou.run(conn(current(conn1)), %{
        verb: "zou",
        trailing: "bridge",
        room_id: "shenfeng:bridge2"
      })

    assert current(conn2).room_id == "shenfeng:bridge1"
  end

  test "feicui1 do_jump pool：双广播 + 衣物沾湿 + no_wear 干燥标记" do
    assert Jump.run(conn(player(%{})), %{verb: "jump", trailing: "", room_id: "shenfeng:feicui1"}) ==
             :not_handled

    combat = %Combat{equipped: %{cloth: %{name: "粗布衣", material: "cloth"}}}
    p = player(%{combat: combat, room_id: "shenfeng:feicui1", temp: %{"daub" => "old"}})

    c =
      Jump.run(conn(p, %{feicui1_wet_roll: 0}), %{
        verb: "jump",
        trailing: "pool",
        room_id: "shenfeng:feicui1"
      })

    assert current(c).room_id == "shenfeng:feicui2"
    assert channel_text(c) =~ "{npc}望着翡翠池，再也禁不住诱惑，扑通一声跳进了水中。"
    assert channel_text(c) =~ "{npc}扑通一声跳进了翡翠池中。"
    assert text(c) =~ "你身上的粗布衣全湿透了。\n"
    assert current(c).meta.temp["armor/cloth/no_wear"] =~ "还是湿乎乎的，你没法穿。"
    assert Map.has_key?(current(c).meta.temp, "daub") == false

    # 同一场景无穿衣时不发湿衣文案
    bare =
      Jump.run(conn(player(%{room_id: "shenfeng:feicui1"})), %{
        verb: "tiao",
        trailing: "pool",
        room_id: "shenfeng:feicui1"
      })

    refute text(bare) =~ "全湿透了"

    assert elem(ClothWet.wash(conn(player(%{combat: combat})), 0), 1) ==
             "你身上的粗布衣全湿透了。\n"
  end

  test "feicui1 skeleton3 容器：首次进入装填飞驼金甲并幂等" do
    skeleton = %ItemInstance{
      id: ItemInstance.generate_id(),
      item_id: "shenfeng:skeleton3",
      created_at: DateTime.utc_now()
    }

    :ok = Room.add_item("shenfeng:feicui1", skeleton)
    assert Container.contents(skeleton) == []

    RoomItemInit.on_enter(conn(player(%{room_id: "shenfeng:feicui1"})), "shenfeng:feicui1")

    [loaded] = Room.item_instances_by_id("shenfeng:feicui1")
    assert loaded.id == skeleton.id
    assert [feituo] = Container.contents(loaded)
    assert feituo.item_id == "clone_lib:feituo"

    Skeleton3.ensure_feituo("shenfeng:feicui1")
    [loaded2] = Room.item_instances_by_id("shenfeng:feicui1")
    assert length(Container.contents(loaded2)) == 1
  end

  test "feicui2 zuan hole / climb rattan 与 shanjiao/shenfeng 攀爬" do
    p = player(%{room_id: "shenfeng:feicui2"})
    c1 = Zuan.run(conn(p), %{verb: "zuan", trailing: "hole", room_id: "shenfeng:feicui2"})
    assert current(c1).room_id == "shenfeng:lake3"
    assert channel_text(c1) =~ "只见测试玩家紧闭呼吸，一个猛子朝池底的洞钻去。"
    assert text(c1) =~ "你朝池底的洞钻去，哪知突然一道暗流冲来"
    assert channel_text(c1) =~ "{npc}被暗流从瀑布里抛了出来。"

    assert Zuan.run(conn(p), %{verb: "zuan", trailing: "bad", room_id: "shenfeng:feicui2"})
           |> text() =~ "你要钻什么？"

    c2 = Climb.run(conn(p), %{verb: "climb", trailing: "rattan", room_id: "shenfeng:feicui2"})
    assert current(c2).room_id == "shenfeng:feicui1"
    assert channel_text(c2) =~ "只见测试玩家顺着青藤爬了上去。"
    assert channel_text(c2) =~ "{npc}顺着青藤水淋淋地爬了上来。"

    shanjiao = player(%{room_id: "shenfeng:shanjiao"})

    c3 =
      Kantele.World.RoomActions.Shenfeng.Shanjiao.Climb.run(conn(shanjiao), %{
        verb: "climb",
        trailing: "up",
        room_id: "shenfeng:shanjiao"
      })

    assert current(c3).room_id == "shenfeng:shenfeng"
    assert text(c3) =~ "你费了好大劲，终于爬上了神峰，累得你直喘粗气。"
    assert channel_text(c3) =~ "只见测试玩家气喘嘘嘘地爬了上来。"

    shenfeng = player(%{room_id: "shenfeng:shenfeng"})

    c4 =
      Kantele.World.RoomActions.Shenfeng.Shenfeng.Climb.run(conn(shenfeng), %{
        verb: "climb",
        trailing: "down",
        room_id: "shenfeng:shenfeng"
      })

    assert current(c4).room_id == "shenfeng:shanjiao"
    assert text(c4) =~ "你顺着神峰山腰的斧凿痕迹慢慢地爬了下来。"
    assert channel_text(c4) =~ "只见测试玩家战战兢兢地从神峰上爬了下来。"
  end

  test "caoyuan7 valid_leave：仅拦 NPC 往 north" do
    parsed = Elias.parse(File.read!("data/world/shenfeng.ucl"))
    [v] = get_in(parsed, [:rooms, :caoyuan7, :valid_leave])
    npc = %{id: "npc:test", name: "测试NPC", pid: nil}
    me = player(%{})

    assert veto_check(v, "north", npc) == {:block, "高昌迷宮NPC立入禁止。"}
    assert veto_check(v, "westdown", npc) == :allow
    assert veto_check(v, "north", me) == :allow
    assert v.message == "高昌迷宮NPC立入禁止。"
  end

  test "shishi use fire / tiao down：点灯、黑暗恢复与轻功摔落" do
    assert Shishi.Use.run(conn(player(%{})), %{
             verb: "use",
             trailing: "fire",
             room_id: "shenfeng:shishi"
           }) == :not_handled

    p = player(%{room_id: "shenfeng:shishi", inventory: [fire_instance()]})
    c1 = Shishi.Use.run(conn(p), %{verb: "use", trailing: "fire", room_id: "shenfeng:shishi"})

    assert channel_text(c1) =~ "{npc}取出火折一晃，火光下只见四面石壁都是晶莹白玉"
    assert Room.get_state_by_id("shenfeng:shishi", "mark/light") == p.id
    assert Room.get_state_by_id("shenfeng:shishi", "long") =~ "借着微弱的火光"

    c2 = Shishi.Use.run(conn(p), %{verb: "use", trailing: "fire", room_id: "shenfeng:shishi"})
    assert text(c2) =~ "你已经点着火折了。\n"

    fall_p =
      player(%{
        room_id: "shenfeng:shishi",
        stats: Stats.set_skill(Stats.new(), "dodge", 149),
        vitals: %Vitals{Vitals.new() | qi: 500}
      })

    c3 =
      Shishi.Tiao.run(conn(fall_p), %{verb: "tiao", trailing: "down", room_id: "shenfeng:shishi"})

    assert current(c3).room_id == "shenfeng:yongdao2"
    assert current(c3).meta.vitals.qi == 0
    assert Map.get(current(c3).meta, :damage, %{}) |> Map.get(:ghost) == true
    assert Room.get_state_by_id("shenfeng:shishi", "mark/light") == nil
    assert Room.get_state_by_id("shenfeng:shishi", "long") =~ "伸手不见五指"
    assert channel_text(c3) =~ "测试玩家径自拿着火折跳了下去，洞内随即又是一片漆黑。"
    assert channel_text(c3) =~ "突然听得「砰」的一声"
  end

  test "yongdao1 use fire / tiao down：成功跳下销毁火折并播手一松" do
    Room.put_state_by_id("shenfeng:yongdao1", "mark/light", "player:shenfeng")
    Room.put_state_by_id("shenfeng:yongdao1", "long", "凭借火折的微光")

    p =
      player(%{
        id: "player:shenfeng",
        room_id: "shenfeng:yongdao1",
        stats: Stats.set_skill(Stats.new(), "dodge", 150),
        inventory: [fire_instance()]
      })

    c =
      Yongdao1.Tiao.run(conn(p), %{verb: "jump", trailing: "down", room_id: "shenfeng:yongdao1"})

    assert current(c).room_id == "shenfeng:shishi"
    assert current(c).inventory == []
    assert channel_text(c) =~ "测试玩家从上面跳了下来。"
    assert channel_text(c) =~ "突然间{npc}手一松，火折子不知掉到哪里去了。"
    assert Room.get_state_by_id("shenfeng:yongdao1", "mark/light") == nil
    assert Room.get_state_by_id("shenfeng:yongdao1", "long") =~ "伸手不见五指"
  end

  test "yushi climb bed：置 marks/爬1 并拦重复攀爬" do
    p = player(%{room_id: "shenfeng:yushi"})

    assert Yushi.Climb.run(conn(p), %{verb: "climb", trailing: "bad", room_id: "shenfeng:yushi"})
           |> text() =~ "你要爬上那里？"

    c1 = Yushi.Climb.run(conn(p), %{verb: "climb", trailing: "bed", room_id: "shenfeng:yushi"})
    assert current(c1).meta.temp["marks/爬1"] == 1
    assert channel_text(c1) =~ "{npc}一溜身，爬上了玉床。"

    c2 =
      Yushi.Climb.run(conn(current(c1)), %{
        verb: "climb",
        trailing: "bed",
        room_id: "shenfeng:yushi"
      })

    assert text(c2) =~ "你已经在玉床上了。\n"
  end

  test "shamo3 valid_leave：三档饮水结算" do
    dry = player(%{room_id: "shenfeng:shamo3", vitals: %Vitals{Vitals.new() | water: 0}})
    c1 = RoomLeaveHandlers.run(conn(dry), "shenfeng:shamo3", "east")
    assert text(c1) =~ "你已经感到快不行了，冥冥中觉得有人把你抬到龙门客栈。"
    assert current(c1).room_id == "shenfeng:longmen"
    assert Map.get(current(c1).meta, :damage, %{}) |> Map.get(:ghost) == true

    thirsty = player(%{room_id: "shenfeng:shamo3", vitals: %Vitals{Vitals.new() | water: 10}})
    c2 = RoomLeaveHandlers.run(conn(thirsty), "shenfeng:shamo3", "west")
    assert text(c2) =~ "你过度缺水，渴得眼冒金星。\n"
    assert current(c2).meta.vitals.water == 0

    normal = player(%{room_id: "shenfeng:shamo3", vitals: %Vitals{Vitals.new() | water: 50}})
    c3 = RoomLeaveHandlers.run(conn(normal), "shenfeng:shamo3", "east")
    assert current(c3).meta.vitals.water == 30
    refute text(c3) =~ "渴得眼冒金星"
  end

  test "shamo3 kill_user：玩家不在房或有秃鹰在场时不重复生成" do
    p = player(%{room_id: "shenfeng:not_shamo3"})
    assert KillUser.fire_kill_user("shenfeng:shamo3", p.pid, %{id: p.id, name: p.name}) == :ok
    refute channel_text(conn(p)) =~ "黑影从天而降"

    :sys.replace_state(:global.whereis_name({Kalevala.World.Room, "shenfeng:shamo3"}), fn state ->
      npc = %Character{
        id: "fake:tu_ying",
        name: "突鹰",
        room_id: "shenfeng:shamo3",
        meta: %PlayerMeta{temp: %{}}
      }

      put_in(state.private.characters, [npc])
    end)

    p2 = player(%{room_id: "shenfeng:shamo3"})

    :sys.replace_state(:global.whereis_name({Kalevala.World.Room, "shenfeng:shamo3"}), fn state ->
      put_in(state.private.characters, [p2 | state.private.characters])
    end)

    assert KillUser.fire_kill_user("shenfeng:shamo3", p2.pid, %{id: p2.id, name: p2.name}) == :ok
    refute channel_text(conn(p2)) =~ "黑影从天而降"
    assert conn(p) |> Map.get(:private) |> Map.get(:channel_changes) == []
  end

  test "shishi/yongdao1 DarkCave 无光与错误参数提示" do
    p = player(%{room_id: "shenfeng:shishi"})

    assert text(
             Shishi.Tiao.run(conn(p), %{
               verb: "tiao",
               trailing: "down",
               room_id: "shenfeng:shishi"
             })
           ) =~ "洞里一片漆黑，你根本探不清方向。\n"

    Room.put_state_by_id("shenfeng:yongdao1", "mark/light", "player:other")

    assert text(
             Yongdao1.Tiao.run(conn(p), %{
               verb: "tiao",
               trailing: "bad",
               room_id: "shenfeng:yongdao1"
             })
           ) =~ "你要往哪跳？\n"

    assert DarkCave.tiao_down(conn(p), %{trailing: "down", room_id: "shenfeng:yongdao1"}, %{
             dest_room: "shenfeng:shishi"
           }) != :not_handled
  end
end
