defmodule Kantele.World.WanjieguCommentsTest.FakeRoom do
  use GenServer

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  def update(room_id, fun) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) -> GenServer.call(pid, {:update, fun})
      _ -> :ok
    end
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

  @impl true
  def handle_call({:update, fun}, _from, state) do
    {:reply, :ok, fun.(state)}
  end
end

defmodule Kantele.World.WanjieguCommentsTest do
  @moduledoc """
  #53 `data/world/wanjiegu.comments.txt`（822 行 / 47 块）清理回归测试。
  
  覆盖：后院推石 9 次开北通道、药房/右厢房容器装填、黄眉大师 savemu 问询、
  木婉清收绝情花与离场、钟灵 init/收闪电貂/被杀标记、钟万仇 init 开战、
  UCL 数据与 handler 注册。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.World
  alias Kantele.World.{InquiryHandlers, Items, Loader, NpcInit, Room, RoomActionHandlers}
  alias Kantele.World.InquiryHandlers.WanjieguMonkSavemu
  alias Kantele.World.NpcInit.Wanjiegu, as: WanjieguNpcInit
  alias Kantele.World.RoomActions.Wanjiegu.Backyard.Push, as: BackyardPush
  alias Kantele.World.WanjieguMuAccept
  alias Kantele.World.WanjieguZhonglingAccept

  @zone "wanjiegu"
  @backyard "wanjiegu:backyard"
  @drug_room "wanjiegu:drug_room"
  @right_room "wanjiegu:right_room"

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    start_supervised!({Kantele.World.WanjieguCommentsTest.FakeRoom, {@backyard, name: "后院"}})

    start_supervised!(
      Supervisor.child_spec(
        {Kantele.World.WanjieguCommentsTest.FakeRoom, {@drug_room, name: "药房"}},
        id: :wanjiegu_drug_room
      )
    )

    start_supervised!(
      Supervisor.child_spec(
        {Kantele.World.WanjieguCommentsTest.FakeRoom, {@right_room, name: "右厢房"}},
        id: :wanjiegu_right_room
      )
    )

    Items.put("wanjiegu:flower", item("wanjiegu:flower", "绝情花"))
    Items.put("wanjiegu:diao", item("wanjiegu:diao", "闪电貂"))
    :ok
  end

  # ---- 工具 ------------------------------------------------------------

  defp item(id, name, meta \\ %{}) do
    %Kalevala.World.Item{id: id, name: name, meta: meta, callback_module: Kantele.World.Item}
  end

  defp inst(id, item_id, meta \\ %{}) do
    %Instance{id: id, item_id: item_id, item: item(item_id, "test"), meta: meta}
  end

  defp conn(opts \\ []) do
    room_id = Keyword.get(opts, :room_id, @backyard)

    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:test-wanjiegu"),
      name: Keyword.get(opts, :name, "测试玩家"),
      room_id: room_id,
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        family: Keyword.get(opts, :family, %{}),
        vitals:
          Keyword.get(opts, :vitals, %Vitals{
            qi: 100,
            max_qi: 100,
            jing: 100,
            max_jing: 100,
            neili: 100
          }),
        stats: Keyword.get(opts, :stats, %Stats{str: 30}),
        combat: Keyword.get(opts, :combat, %Combat{}),
        env: Keyword.get(opts, :env, %{})
      }
    }

    %Conn{
      character: character,
      private: %Conn.Private{room: %Room{id: room_id}, channel_changes: []},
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

  # ---- UCL / loader 数据 ----

  test "UCL 问询/收受规则与容器 no_shown 正确加载", %{world: world} do
    monk = loaded_char(world, :monk)
    # Loader.parse_inquiries/1 会把 inquiry map 的键统一转为字符串
    assert monk.meta.inquiries["救人"] == %{"kind" => "wanjiegu_savemu"}
    assert monk.meta.inquiries["help"] == %{"kind" => "wanjiegu_savemu"}
    assert monk.meta.inquiries["救木婉清"] == %{"kind" => "wanjiegu_savemu"}

    assert [%{kind: "wanjiegu_flower"}] = loaded_char(world, :mu).meta.accept
    assert [%{kind: "wanjiegu_diao"}] = loaded_char(world, :zhongling).meta.accept

    # Loader 把 UCL 的 no_shown = 1 归一为 %Item.Meta{no_shown: true}
    assert loaded_item(world, :cao).meta.no_shown == true
    assert loaded_item(world, :mortar).meta.no_shown == true
    assert loaded_item(world, :flower).name == "绝情花"
    assert loaded_item(world, :x_drug).name == "阴阳合和散"
  end

  test "handler 注册齐全" do
    assert {:ok, {BackyardPush, :run}} = RoomActionHandlers.lookup(@backyard, "do_push")

    assert {:ok, {Kantele.World.RoomActions.Wanjiegu.Entrance.Push, :run}} =
             RoomActionHandlers.lookup("wanjiegu:entrance", "do_push")

    assert {:ok, {Kantele.World.RoomActions.Wanjiegu.Grassland.Knock, :run}} =
             RoomActionHandlers.lookup("wanjiegu:grassland", "do_knock")

    assert {:ok, {Kantele.World.RoomActions.Wanjiegu.TreeHole.Pull, :run}} =
             RoomActionHandlers.lookup("wanjiegu:tree_hole", "do_pull")

    assert InquiryHandlers.lookup("wanjiegu_savemu") == WanjieguMonkSavemu
  end

  # ---- backyard do_push / pushstone / check_trigger / reset ----

  test "后院 push 无参数 → 你要干什么？" do
    c = BackyardPush.run(conn(), %{verb: "push", trailing: "", room_id: @backyard})
    assert out_text(c) == "你要干什么？\n"
  end

  test "后院 push 非 rock → :not_handled（放行全局 push）" do
    assert BackyardPush.run(conn(), %{verb: "push", trailing: "tree", room_id: @backyard}) ==
             :not_handled
  end

  test "后院 push rock 力气不足 → 你的力气太小了" do
    c = conn(stats: %Stats{str: 24})

    assert BackyardPush.run(c, %{verb: "push", trailing: "rock", room_id: @backyard})
           |> out_text() ==
             "你的力气太小了，用点内力试试看！\n"
  end

  test "后院 push rock 启动 2 秒 pushstone，并播报气运丹田" do
    c = conn()
    result = BackyardPush.run(c, %{verb: "push", trailing: "rock", room_id: @backyard})
    assert channel_text(result) =~ "{npc}气运丹田，发内力推动大石头。\n"

    BackyardPush.pushstone(self(), @backyard, 100, 0)
    assert_receive %Event{topic: "trap/effect", data: %{effects: effects}}
    assert effects == [{:vision, "大石头动了一下。\n"}, {:add, :neili, 0}]
    assert Room.get_state_by_id(@backyard, "trigger") == 1
  end

  test "后院 pushstone 内力不足 → 私发休息一会再推" do
    BackyardPush.pushstone(self(), @backyard, 5, 10)
    assert_receive %Event{topic: "trap/effect", data: %{effects: effects}}
    assert effects == [{:text, "你的内力不够了，休息一会再推吧！\n"}]
    assert Room.get_state_by_id(@backyard, "trigger") == nil
  end

  test "后院 check_trigger 满 9 次开 north → stone_room，reset 复原" do
    Room.put_state_by_id(@backyard, "trigger", 9)
    c = BackyardPush.check_trigger(conn(), @backyard)
    assert channel_text(c) =~ "大石终于被推开了，露出通向石屋的通道。\n"
    assert Room.has_exit_by_id?(@backyard, "north")
    assert Room.get_state_by_id(@backyard, "trigger") == nil

    :ok = BackyardPush.reset(@backyard)
    refute Room.has_exit_by_id?(@backyard, "north")
    assert Room.get_state_by_id(@backyard, "trigger") == nil
  end

  # ---- 容器 reset 装填 ----

  test "药房石臼/右厢房药草按 reset 语义装填一次" do
    mortar = inst("mortar-inst", "wanjiegu:mortar")
    cao = inst("cao-inst", "wanjiegu:cao")

    Kantele.World.WanjieguCommentsTest.FakeRoom.update(@drug_room, fn state ->
      put_in(state, [:private, :item_instances], [mortar])
    end)

    Kantele.World.WanjieguCommentsTest.FakeRoom.update(@right_room, fn state ->
      put_in(state, [:private, :item_instances], [cao])
    end)

    c = conn(room_id: @drug_room)
    _ = World.RoomItemInit.on_enter(c, @drug_room)
    _ = World.RoomItemInit.on_enter(c, @right_room)

    [m] = Room.item_instances_by_id(@drug_room)
    assert m.meta["init"] == 1
    assert length(World.Container.contents(m)) <= 1

    Enum.each(World.Container.contents(m), fn child ->
      assert child.item_id == "wanjiegu:x_drug"
    end)

    [cao_after] = Room.item_instances_by_id(@right_room)
    assert cao_after.meta["init"] == 1

    Enum.each(World.Container.contents(cao_after), fn child ->
      assert child.item_id == "wanjiegu:flower"
    end)
  end

  # ---- 黄眉大师 savemu 问询 ----

  test "黄眉大师 savemu 无段延庆 → 木姑娘在里面" do
    data = %{
      asker_id: conn().character.id,
      npc_room_id: @backyard,
      npc_name: "黄眉大师",
      npc_pid: nil
    }

    c = WanjieguMonkSavemu.run(conn(), %{}, data)
    assert channel_text(c) == "黄眉大师说道：木姑娘在里面，快拿解药给她。\n"
  end

  test "黄眉大师 savemu 段延庆在场 → 缠斗台词 + npc/call-out" do
    npc_pid = self()
    duan = %{id: "duan:duanyq", name: "段延庆", pid: self()}

    Kantele.World.WanjieguCommentsTest.FakeRoom.update(@backyard, fn state ->
      put_in(state, [:private, :characters], [duan])
    end)

    data = %{
      asker_id: conn().character.id,
      npc_room_id: @backyard,
      npc_name: "黄眉大师",
      npc_pid: npc_pid
    }

    c = WanjieguMonkSavemu.run(conn(), %{}, data)
    assert channel_text(c) == "黄眉大师说道：好吧，你拿解药给木姑娘，我来缠住段延庆。\n"
    assert_receive %Event{topic: "npc/call-out", data: %{function: :fight_duan}}
  end

  # ---- 木婉清 accept_object / do_give ----

  test "木婉清拒收非绝情花" do
    data = %{reply_to: self(), npc_room_id: @drug_room, from_name: "测试玩家"}
    _ = WanjieguMuAccept.handle(conn(), %{}, inst("i1", "wanjiegu:cao"), data, "测试玩家")
    assert_receive %Event{topic: "give_character_object/result", data: %{ok: false}}
  end

  test "木婉清收绝情花 → 接受广播 + 1 秒 do_give 回调 + 消耗实例" do
    data = %{
      reply_to: self(),
      npc_room_id: @drug_room,
      from_id: "player:test-wanjiegu",
      from_name: "测试玩家"
    }

    npc = %{id: "wanjiegu:mu", name: "木婉清", pid: self()}
    c = WanjieguMuAccept.handle(conn(), npc, inst("i2", "wanjiegu:flower"), data, "测试玩家")
    assert channel_text(c) == "测试玩家拿出一朵绝情花给木婉清。\n"

    assert_receive %Event{
      topic: "give_character_object/result",
      data: %{ok: true, instance_id: "i2"}
    }

    assert_receive %Event{topic: "npc/call-out", data: %{function: :do_give}}, 2_000
  end

  test "木婉清 do_give 四段播报 + 奖励 + 离场" do
    mu = %Kalevala.Character{
      id: "wanjiegu:mu",
      name: "木婉清",
      room_id: @drug_room,
      meta: %Kantele.Character.NonPlayerMeta{}
    }

    Kantele.World.WanjieguCommentsTest.FakeRoom.update(@drug_room, fn state ->
      put_in(state, [:private, :characters], [mu])
    end)

    npc_conn = %{conn(room_id: @drug_room) | character: mu}
    c = WanjieguMuAccept.do_give(npc_conn, %{pid: self()})
    text = channel_text(c)

    assert text =~ "木婉清将绝情花吃了下去，她中的「阴阳合和散」的药性解除了！\n"
    assert text =~ "木婉清说道：太谢谢了，我这就要离开这是非之地，后会有期！\n"
    assert text =~ "木婉清取出一根彩菱往外一抛，身影如风一般飞了出去。\n"
    assert text =~ "只听外面脚步声渐渐远去，又有人追了过去。\n"

    assert_receive %Event{topic: "trap/effect", data: %{effects: effects}}
    assert [{:add, :combat_exp, exp}, {:add, :potential, pot}] = effects
    assert exp in 20..80
    assert pot in 20..50
    assert Room.item_instances_by_id(@drug_room) == []
  end

  # ---- 钟灵 accept_object ----

  test "钟灵收闪电貂 → 两句私发" do
    data = %{reply_to: self()}
    _ = WanjieguZhonglingAccept.handle(conn(), %{}, inst("i3", "wanjiegu:diao"), data, "测试玩家")

    assert_receive %Event{topic: "give_character_object/result", data: %{ok: true, message: msg}}

    assert msg ==
             "钟灵说道：谢谢你帮我找回了闪电貂！\n" <>
               "钟灵说道：下次你见到段誉时，告诉他我已经回家了。\n"
  end

  test "钟灵拒收非闪电貂" do
    _ =
      WanjieguZhonglingAccept.handle(
        conn(),
        %{},
        inst("i4", "wanjiegu:flower"),
        %{reply_to: self()},
        "测试玩家"
      )

    assert_receive %Event{topic: "give_character_object/result", data: %{ok: false}}
  end

  # ---- NPC init ----

  test "钟万仇 init → 提示 + 开战 call-out" do
    npc = %{id: "wanjiegu:zhong", name: "钟万仇", pid: self(), room_id: @backyard}
    player = %{id: "player:test-wanjiegu", name: "测试玩家", pid: self(), room_id: @backyard}

    assert {:vision, "钟万仇对{name}说道：想要救木婉清？你去死吧！\n"} = WanjieguNpcInit.init(npc, player, conn())

    assert_receive %Event{topic: "npc/call-out", data: %{function: :kill_ob}}
  end

  test "钟灵 init → 只有提示不开战" do
    npc = %{id: "wanjiegu:zhongling", name: "钟灵", pid: self()}
    player = %{id: "player:test-wanjiegu", name: "测试玩家"}

    assert {:vision, "钟灵对{name}说道：快去救木姐姐，木姐姐被关在后面的石屋里！\n"} =
             WanjieguNpcInit.init(npc, player, conn())

    refute_receive %Event{topic: "npc/call-out"}
  end

  test "NpcInit 总派发命中万劫谷 NPC" do
    npc = %{id: "wanjiegu:zhongling", name: "钟灵", pid: nil}
    player = %{id: "player:test-wanjiegu", name: "测试玩家"}

    assert {:vision, text} = NpcInit.init(npc, player, conn())
    assert text =~ "快去救木姐姐"
  end
end
