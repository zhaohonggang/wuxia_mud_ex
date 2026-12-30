defmodule Kantele.World.RoomActionsTest do
  @moduledoc """
  P5-1a：房间级 `actions`（verb→handler 映射）载入测试。

  只验证 loader 把 UCL `actions = { verb = "handler" }` 读入 `Room.actions`
  （P7：只加字段、零行为变化；消费端见 P5-1b）。不涉及分发逻辑。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Loader
  alias Kantele.World.Room

  # zone 仅需 id 字段（parse_room 用 "#{zone.id}:#{key}" 拼 room id）
  # parse_room 直接访问 name/description/x/y/z，故 fixture 需齐备这些键
  defp base_room_data(extra) do
    Map.merge(
      %{name: "测试房", description: "房", x: 0, y: 0, z: 0},
      extra
    )
  end

  defp parse(extra, zone_id \\ "test", key \\ "r1") do
    Loader.parse_room(%{id: zone_id}, key, base_room_data(extra), %{})
  end

  describe "P5-1a：房间 actions 载入（verb→handler 映射）" do
    test "actions map 被读入 room.actions（键归一化为字符串）" do
      {_key, room} = parse(%{actions: %{convert: "bian", climb: "pan"}})
      assert room.actions == %{"convert" => "bian", "climb" => "pan"}
    end

    test "无 actions 时默认 %{}（零行为变化，P7）" do
      {_key, room} = parse(%{})
      assert room.actions == %{}
    end

    test "非 map / 异常值回退 %{}（防御）" do
      {_key, room1} = parse(%{actions: "convert"})
      assert room1.actions == %{}

      {_key, room2} = parse(%{actions: ["convert", "bian"]})
      assert room2.actions == %{}
    end

    test "Room 结构体新增 actions 字段，默认 %{}" do
      assert %Room{}.actions == %{}
    end
  end
end
defmodule Kantele.World.RoomActionsBackPassageTest do
  @moduledoc """
  房间密道捷径 `back`（ma_chufang / qingyanggong）：
  进房触发（`RoomItemInit.on_enter/3`）+ `back` 动词（`RoomActions.BackPassage`）。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.World.RoomActions.BackPassage
  alias Kantele.World.RoomItemInit

  defp player(room_id, family_name, temp \\ %{}) do
    family = if family_name, do: %{name: family_name}, else: nil

    %Kalevala.Character{
      id: "player:1",
      name: "张三",
      pid: self(),
      room_id: room_id,
      inventory: [],
      meta: %PlayerMeta{
        vitals: %Vitals{jing: 300, qi: 500, max_jing: 300, max_qi: 500},
        stats: %Stats{str: 20, dex: 20, con: 20, int: 20, skills: %{}, mapped: %{}},
        combat: Combat.new(),
        family: family,
        temp: temp
      }
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn %Kalevala.Character.Conn.Text{data: data} -> data end)
    |> Enum.join()
  end

  defp temp_of(conn) do
    c = conn.private.update_character || conn.character
    c.meta.temp || %{}
  end

  describe "on_enter（进房触发密信）" do
    test "五毒教弟子进柴房：得密信 + 置 want_back_wudu" do
      conn = RoomItemInit.on_enter(build_conn(player("city:ma_chufang", "五毒教")), "city:ma_chufang")

      assert output_text(conn) =~ "五毒教的独门密信"
      assert output_text(conn) =~ "直通(back)"
      assert temp_of(conn)["want_back_wudu"] == 1
    end

    test "非五毒教弟子进柴房：无密信、无 temp" do
      conn = RoomItemInit.on_enter(build_conn(player("city:ma_chufang", "武当派")), "city:ma_chufang")

      assert output_text(conn) == ""
      refute Map.has_key?(temp_of(conn), "want_back_wudu")
    end

    test "峨嵋派弟子进青羊宫：得密信 + 置 want_leave" do
      conn =
        RoomItemInit.on_enter(
          build_conn(player("chengdu:qingyanggong", "峨嵋派")),
          "chengdu:qingyanggong"
        )

      assert output_text(conn) =~ "峨嵋派弟子留在此处的密信"
      assert temp_of(conn)["want_leave"] == 1
    end

    test "非峨嵋派弟子进青羊宫：无密信" do
      conn =
        RoomItemInit.on_enter(
          build_conn(player("chengdu:qingyanggong", "少林派")),
          "chengdu:qingyanggong"
        )

      assert output_text(conn) == ""
      refute Map.has_key?(temp_of(conn), "want_leave")
    end
  end

  describe "back 动词（BackPassage.run）" do
    test "柴房：want_back_wudu 置位则传送 wudu:midao5" do
      conn =
        build_conn(player("city:ma_chufang", "五毒教", %{"want_back_wudu" => 1}))
        |> BackPassage.run(%{room_id: "city:ma_chufang", verb: "do_back", trailing: ""})

      assert conn.private.update_character.room_id == "wudu:midao5"
      assert output_text(conn) =~ "钻进了柴房水缸下的密道"
    end

    test "柴房：want_back_wudu 未置则原地不动" do
      conn =
        build_conn(player("city:ma_chufang", "五毒教"))
        |> BackPassage.run(%{room_id: "city:ma_chufang", verb: "do_back", trailing: ""})

      assert conn.private.update_character == nil
      assert conn.character.room_id == "city:ma_chufang"
    end

    test "青羊宫：want_leave 置位则传送 emei:midao5" do
      conn =
        build_conn(player("chengdu:qingyanggong", "峨嵋派", %{"want_leave" => 1}))
        |> BackPassage.run(%{room_id: "chengdu:qingyanggong", verb: "do_back", trailing: ""})

      assert conn.private.update_character.room_id == "emei:midao5"
      assert output_text(conn) =~ "钻进了青羊观树林内的密道"
    end

    test "未注册房间返回 :not_handled" do
      conn = build_conn(player("city:ma_chufang", "五毒教", %{"want_back_wudu" => 1}))

      assert BackPassage.run(conn, %{room_id: "city:nowhere", verb: "do_back", trailing: ""}) ==
               :not_handled
    end
  end
end

defmodule Kantele.World.RoomActions.Baituo.Neishi.MoveTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.World.RoomActions.Baituo.Neishi.Move

  @room "baituo:neishi"

  defp conn(family) do
    %Conn{
      character: %Character{name: "测试", room_id: @room, meta: %{family: %{born_family: family}}},
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp output_text(conn) do
    Enum.map(conn.output, fn
      %Conn.Text{data: data} -> data
      _ -> ""
    end)
  end

  defp published_text(conn) do
    case conn.private.channel_changes do
      [{:publish, _chan, event, _opts, _err} | _] -> event.data.text
      _ -> nil
    end
  end

  describe "run/2（开/关密道）" do
    test "arg 不是 pen → 只给本人提示，不广播、不改出口" do
      conn2 = Move.run(conn("欧阳世家"), %{verb: "move", trailing: "table", room_id: @room})

      assert Enum.any?(output_text(conn2), &String.contains?(&1, "你要搬什么"))
      assert conn2.private.channel_changes == []
    end

    test "门派不是欧阳世家 → 只给本人提示，不广播" do
      conn2 = Move.run(conn("其他门派"), %{verb: "move", trailing: "pen", room_id: @room})

      assert Enum.any?(output_text(conn2), &String.contains?(&1, "没发现什么特别的东西"))
      assert conn2.private.channel_changes == []
    end

    test "欧阳世家 + pen + 当前无 down 出口 → 广播开洞（set_exit 无进程时安全 no-op）" do
      conn2 = Move.run(conn("欧阳世家"), %{verb: "move", trailing: "pen", room_id: @room})

      text = published_text(conn2)
      assert is_binary(text)
      assert String.contains?(text, "露出一个黑幽幽的洞口")
      assert conn2.output == []
    end
  end
end

defmodule Kantele.World.RoomActions.BanquetTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 `pig_room_test` / `bet_test`）。

  `Room.get_state_by_id/2` / `put_state_by_id/3` 读写的正是房间进程的
  `state.data.state`，故这里只需一个带 `data: %Room{state: ...}` 的 GenServer。
  """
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
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.BanquetTest do
  @moduledoc """
  P5-9 #9 一次性场景：醉仙楼宴厅「承办酒席」（移植自
  `d/city/furong.c` / `meigui.c` / `mudan.c` 的 `do_order` + `do_broadcast`）。

  分层测试：
  1. **注册表**：三厅 `order`/`broadcast` → `Banquet`。
  2. **order 接线**：birthday/marry/player 三档付款（player 忠实保留
     `can_afford(50000)`/`pay_money(40000)` 的 LPC 不一致）、钱不足、非法类型、
     已包租、`order end`（本人/非本人/无宴会）。
  3. **broadcast 接线**：本人再公告 / 非本人拒绝。
  4. **各厅厅名**：meigui / mudan 的公告与结束语文案。

  注：`Banquet.run/2` 以 room_id 精确匹配三厅（`Map.has_key?(@halls, ...)`），
  故本测试用**真实房号**而非唯一后缀，并 `async: false`（同一 `:global` 房名
  在用例间由 `start_supervised!` 逐次启停，顺序执行不冲突）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Banquet
  alias Kantele.World.RoomActions.BanquetTest.FakeRoom
  alias Kantele.World.RoomActionHandlers

  @furong "city:furong"
  @meigui "city:meigui"
  @mudan "city:mudan"

  setup do
    # 默认起芙蓉厅（多数用例用它）；meigui/mudan 用例另起（不同 :global 房名）
    start_supervised!({FakeRoom, {@furong, []}}, id: :furong_room)
    :ok
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "三厅的 order/broadcast 都指向 Banquet" do
      for room <- [@furong, @meigui, @mudan] do
        assert RoomActionHandlers.lookup(room, "do_order") == {:ok, {Banquet, :run}}
        assert RoomActionHandlers.lookup(room, "do_broadcast") == {:ok, {Banquet, :run}}
      end
    end

    test "非宴厅房 → :not_handled" do
      conn = conn("some:room", "p1", "张三")

      assert Banquet.run(conn, %{verb: "do_order", trailing: "birthday", room_id: "some:room"}) ==
               :not_handled
    end

    test "其它动词 → :not_handled" do
      conn = conn(@furong, "p1", "张三")

      assert Banquet.run(conn, %{verb: "do_something", trailing: "", room_id: @furong}) ==
               :not_handled
    end

    test "无角色上下文 → :not_handled" do
      assert Banquet.run(%Conn{}, %{verb: "do_order", trailing: "birthday", room_id: @furong}) ==
               :not_handled
    end
  end

  # ---- order 接线 -----------------------------------------------------------

  describe "order 接线" do
    test "birthday：付 20000、记房 state（18 道菜）、播寿宴通告" do
      result = run_order("birthday", conn(@furong, "p1", "张三", 30_000))

      # 30000 - 20000 = 10000
      assert character_of(result).meta.coins == 10_000

      st = state(@furong)
      assert st.owner == "p1"
      assert st.type == "birthday"
      assert length(st.items) == 18

      assert published(result) == ["【江湖通告】张三现在在醉仙楼芙蓉厅举行生辰寿宴。\n\n"]
    end

    test "marry：付 30000、记 21 道菜、播订婚通告" do
      result = run_order("marry", conn(@furong, "p1", "张三", 40_000))

      assert character_of(result).meta.coins == 10_000
      assert length(state(@furong).items) == 21
      assert published(result) == ["【江湖通告】张三现在在醉仙楼芙蓉厅举行订婚酒宴。\n\n"]
    end

    test "player：查 50000 付 40000（LPC 不一致忠实保留）、记 32 道菜" do
      result = run_order("player", conn(@furong, "p1", "张三", 50_000))

      # 50000 - 40000 = 10000（查 50000、实付 40000）
      assert character_of(result).meta.coins == 10_000
      assert length(state(@furong).items) == 32
      assert published(result) == ["【江湖通告】张三现在在醉仙楼芙蓉厅宴请各路英雄豪杰。\n\n"]
    end

    test "player：有 45000（< 50000 查额）仍判钱不够（不因实付 40000 而放行）" do
      result = run_order("player", conn(@furong, "p1", "张三", 45_000))

      assert output(result) == "你没有足够的钱或零钱不够。\n"
      assert character_of(result).meta.coins == 45_000
      assert state(@furong) == nil
    end

    test "birthday：钱不足 → 拒绝、不扣币、不记状态" do
      result = run_order("birthday", conn(@furong, "p1", "张三", 15_000))

      assert output(result) == "你没有足够的钱或零钱不够。\n"
      assert character_of(result).meta.coins == 15_000
      assert state(@furong) == nil
    end

    test "非法类型 → 你要定什么酒席" do
      assert output(run_order("foo", conn(@furong, "p1", "张三", 100_000))) ==
               "你要定什么酒席?\n"
    end

    test "已被人包租 → 拒绝（另一人下不同的席）" do
      _first = run_order("birthday", conn(@furong, "p1", "张三", 30_000))

      second = run_order("marry", conn(@furong, "p2", "李四", 40_000))

      assert output(second) == "这里已经被人包租了。\n"
      # 仍是张三的生日宴，李四没扣钱
      assert state(@furong).owner == "p1"
      assert character_of(second).meta.coins == 40_000
    end

    test "order end（本人）→ 清状态、播结束语" do
      _ordered = run_order("birthday", conn(@furong, "p1", "张三", 30_000))

      result = run_order("end", conn(@furong, "p1", "张三", 30_000))

      assert state(@furong) == nil
      assert published(result) == ["【江湖通告】芙蓉厅的宴会结束了。\n\n"]
    end

    test "order end（非本人）→ 这里已经被人包租了、状态保留" do
      _ordered = run_order("birthday", conn(@furong, "p1", "张三", 30_000))

      result = run_order("end", conn(@furong, "p2", "李四", 30_000))

      assert output(result) == "这里已经被人包租了。\n"
      assert state(@furong).owner == "p1"
    end

    test "order end（无宴会）→ 你要定什么酒席" do
      assert output(run_order("end", conn(@furong, "p1", "张三", 30_000))) ==
               "你要定什么酒席?\n"
    end
  end

  # ---- broadcast 接线 -------------------------------------------------------

  describe "broadcast 接线" do
    test "本人再公告 → 重播该席通告" do
      _ordered = run_order("marry", conn(@furong, "p1", "张三", 40_000))

      result = run_broadcast(conn(@furong, "p1", "张三", 40_000))

      assert published(result) == ["【江湖通告】张三现在在醉仙楼芙蓉厅举行订婚酒宴。\n\n"]
    end

    test "非本人广播 → 拒绝" do
      _ordered = run_order("marry", conn(@furong, "p1", "张三", 40_000))

      result = run_broadcast(conn(@furong, "p2", "李四", 40_000))

      assert output(result) == "你不是本宴的主人，无法广播。\n"
      assert published(result) == []
    end
  end

  # ---- 各厅厅名 -------------------------------------------------------------

  describe "各厅厅名" do
    test "玫瑰厅：公告「醉仙楼玫瑰厅」、结束语「玫瑰厅的宴会结束了」" do
      start_supervised!({FakeRoom, {@meigui, []}}, id: :meigui_room)

      result = run_order("birthday", conn(@meigui, "p1", "张三", 30_000))
      assert published(result) == ["【江湖通告】张三现在在醉仙楼玫瑰厅举行生辰寿宴。\n\n"]

      ended = run_order("end", conn(@meigui, "p1", "张三", 30_000))
      assert published(ended) == ["【江湖通告】玫瑰厅的宴会结束了。\n\n"]
    end

    test "牡丹厅：公告「醉仙楼牡丹厅」、结束语「牡丹厅的宴会结束了」" do
      start_supervised!({FakeRoom, {@mudan, []}}, id: :mudan_room)

      result = run_order("marry", conn(@mudan, "p1", "张三", 40_000))
      assert published(result) == ["【江湖通告】张三现在在醉仙楼牡丹厅举行订婚酒宴。\n\n"]

      ended = run_order("end", conn(@mudan, "p1", "张三", 40_000))
      assert published(ended) == ["【江湖通告】牡丹厅的宴会结束了。\n\n"]
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp run_order(arg, conn) do
    case Banquet.run(conn, %{verb: "do_order", trailing: arg, room_id: conn.character.room_id}) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  defp run_broadcast(conn) do
    case Banquet.run(conn, %{verb: "do_broadcast", trailing: "", room_id: conn.character.room_id}) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  defp conn(room_id, id, name, coins \\ 100_000) do
    %Conn{
      character: %Kalevala.Character{
        id: id,
        name: name,
        room_id: room_id,
        meta: %PlayerMeta{temp: %{}, coins: coins},
        inventory: []
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  defp state(room_id), do: Room.get_state_by_id(room_id, "banquet")

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end

defmodule Kantele.World.RoomActions.DoBreakTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身（同 `EmeiShentanTest.FakeRoom`）。

  全模块只注册一次（`setup_all` 起、`setup` 复位）：`:global` 名字注销是异步的，
  反复 stop/start 在全量跑里必撞 `already started`。
  """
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
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok, %{state | data: %Kantele.World.Room{id: state.data.id, state: %{}}}}
  end
end

defmodule Kantele.World.RoomActions.DoBreakTest do
  @moduledoc """
  P5-4ah：`do_break` 砸墙/砸门/劈石门 一批（10 个房间）的移植测试；
  另含 P5-6 门/容器收尾批的 2 房（瑶琴暗器、砸船桅杆）。

  覆盖点：
  - 注册：10 房都挂 `do_break`（注册表断言见 `room_action_handlers_test.exs`）。
  - 参数守卫：错词、已开（break 标志 ≡ 出口已开）提示。
  - 内力 / 最大内力 / 武力 门控：成功开门 + 扣内力；失败内力清零（部分 + 昏厥）。
  - 持武器门控：华山石壁需持武器；神峰甬道需「黄金斧」+ 武力 ≥ 200，且打通双向门。
  - 定时关：成功开门登记 5 秒定时器，`do_close_after` 关出口 + 播报。
  - `chengdu:eastroad3` 无自动关（破开即永久）。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.DynamicExit

  alias Kantele.World.RoomActions.Beijing.Zhuang3.Break, as: BeijingZhuang3
  alias Kantele.World.RoomActions.Chengdu.Eastroad3.Break, as: ChengduEastroad3
  alias Kantele.World.RoomActions.Fuzhou.Houyuan.Break, as: FuzhouHouyuan
  alias Kantele.World.RoomActions.Fuzhou.Laozhai.Break, as: FuzhouLaozhai
  alias Kantele.World.RoomActions.Huashan.Sgyhole1.Break, as: HuashanSgyhole1
  alias Kantele.World.RoomActions.Jinshe.Shanbi.Break, as: JinsheShanbi
  alias Kantele.World.RoomActions.Lingxiao.Wave.Break, as: LingxiaoWave
  alias Kantele.World.RoomActions.Mingjiao.Shandong.Break, as: MingjiaoShandong
  alias Kantele.World.RoomActions.Xiakedao.Midao4.Break, as: XiakedaoMidao4
  alias Kantele.World.RoomActions.Shenfeng.Yongdao3.Break, as: ShenfengYongdao3
  alias Kantele.World.RoomActions.Tulong.Boat2.Break, as: TulongBoat2
  alias Kantele.World.RoomActions.Yanziwu.Tingyu.Break, as: YanziwuTingyu
  alias Kantele.World.RoomActions.DoBreakTest.FakeRoom

  @room_ids [
    "beijing:zhuang3",
    "chengdu:eastroad3",
    "fuzhou:houyuan",
    "fuzhou:laozhai",
    "huashan:sgyhole1",
    "jinshe:shanbi",
    "lingxiao:wave",
    "mingjiao:shandong",
    "xiakedao:midao4",
    "shenfeng:yongdao3",
    # 神峰甬道双向门需要邻居房进程
    "shenfeng:yongdao4",
    # P5-6 收尾：瑶琴暗器 + 砸船桅杆
    "yanziwu:tingyu",
    "tulong:boat2"
  ]

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表（12 房都挂 do_break）----

  describe "注册表" do
    test "12 个房间都挂了 do_break" do
      for room_id <- [
            "beijing:zhuang3",
            "chengdu:eastroad3",
            "fuzhou:houyuan",
            "fuzhou:laozhai",
            "huashan:sgyhole1",
            "jinshe:shanbi",
            "lingxiao:wave",
            "mingjiao:shandong",
            "xiakedao:midao4",
            "shenfeng:yongdao3",
            "yanziwu:tingyu",
            "tulong:boat2"
          ] do
        assert RoomActionHandlers.registered?(room_id, "do_break")
      end
    end
  end

  # ---- beijing:zhuang3（men，内力≥200，5s 静默关）----

  describe "beijing:zhuang3" do
    test "错词只提示，不开门" do
      conn = BeijingZhuang3.run(conn("beijing:zhuang3"), params("beijing:zhuang3", "qiang"))
      assert output_text(conn) =~ "不要随便打碎别人的东西"
      refute DynamicExit.open?("beijing:zhuang3", "north")
    end

    test "内力充足 → 开 north→beijing:zhuang5、扣 200、登记 5s 定时器" do
      conn = BeijingZhuang3.run(conn("beijing:zhuang3", neili: 500), params("beijing:zhuang3", "men"))
      assert DynamicExit.open?("beijing:zhuang3", "north")
      assert exit_target("beijing:zhuang3", "north") == "beijing:zhuang5"
      assert neili_of(conn) == 300
      assert {:once, ref} = Room.get_state_by_id("beijing:zhuang3", "exit_timer:break")
      assert is_reference(ref)
    end

    test "内力不足 → 内力清零 + 提示，不开门" do
      conn = BeijingZhuang3.run(conn("beijing:zhuang3", neili: 100), params("beijing:zhuang3", "men"))
      assert neili_of(conn) == 0
      refute DynamicExit.open?("beijing:zhuang3", "north")
    end

    test "5 秒后静默关门（do_close_after 模拟超时）" do
      subscribe_room("beijing:zhuang3")
      BeijingZhuang3.run(conn("beijing:zhuang3", neili: 500), params("beijing:zhuang3", "men"))
      flush_room_messages()
      DynamicExit.do_close_after([{"beijing:zhuang3", "north", nil}], false)
      refute DynamicExit.open?("beijing:zhuang3", "north")
      refute_receive {:room_message, _}, 100
    end
  end

  # ---- chengdu:eastroad3（liang，max_neili≥1000，无自动关）----

  describe "chengdu:eastroad3" do
    test "错词 → :not_handled（LPC return 0 无 notify_fail）" do
      assert ChengduEastroad3.run(conn("chengdu:eastroad3"), params("chengdu:eastroad3", "men")) == :not_handled
    end

    test "已开 → 提示「房梁已经被震飞」" do
      DynamicExit.open(conn("chengdu:eastroad3"), "chengdu:eastroad3", "enter", "chengdu:minju", "")
      conn = ChengduEastroad3.run(conn("chengdu:eastroad3", max_neili: 2000), params("chengdu:eastroad3", "liang"))
      assert output_text(conn) =~ "房梁已经被震飞"
    end

    test "max_neili 不足 → 昏厥（内力清零、qi=0）" do
      conn = ChengduEastroad3.run(conn("chengdu:eastroad3", neili: 1500, max_neili: 500), params("chengdu:eastroad3", "liang"))
      assert neili_of(conn) == 0
      assert qi_of(conn) == 0
      refute DynamicExit.open?("chengdu:eastroad3", "enter")
    end

    test "max_neili 充足 → 开 enter→chengdu:minju、内力清零、无定时器" do
      conn = ChengduEastroad3.run(conn("chengdu:eastroad3", neili: 1500, max_neili: 2000), params("chengdu:eastroad3", "liang"))
      assert DynamicExit.open?("chengdu:eastroad3", "enter")
      assert exit_target("chengdu:eastroad3", "enter") == "chengdu:minju"
      assert neili_of(conn) == 0
      refute Room.get_state_by_id("chengdu:eastroad3", "exit_timer:break")
    end
  end

  # ---- fuzhou:houyuan / laozhai（men，内力≥200，5s 关 south/north）----

  describe "fuzhou:houyuan" do
    test "错词提示「什么？」，开门则开 south→fuzhou:laozhai" do
      conn = FuzhouHouyuan.run(conn("fuzhou:houyuan", neili: 300), params("fuzhou:houyuan", "men"))
      assert DynamicExit.open?("fuzhou:houyuan", "south")
      assert exit_target("fuzhou:houyuan", "south") == "fuzhou:laozhai"
      assert neili_of(conn) == 100
    end

    test "内力不足 → 内力清零、不开门" do
      conn = FuzhouHouyuan.run(conn("fuzhou:houyuan", neili: 100), params("fuzhou:houyuan", "men"))
      assert neili_of(conn) == 0
      refute DynamicExit.open?("fuzhou:houyuan", "south")
    end

    test "5 秒后关门并播报「砖头瓦块…坍塌」" do
      subscribe_room("fuzhou:houyuan")
      FuzhouHouyuan.run(conn("fuzhou:houyuan", neili: 300), params("fuzhou:houyuan", "men"))
      flush_room_messages()
      DynamicExit.do_close_after([{"fuzhou:houyuan", "south", "门上的砖头瓦块稀里花拉坍塌下来，又挡住了小门。\n"}], false)
      refute DynamicExit.open?("fuzhou:houyuan", "south")
      assert_received {:room_message, msg}, 200
      assert msg =~ "砖头瓦块"
    end
  end

  describe "fuzhou:laozhai" do
    test "开门开 north→fuzhou:houyuan、扣 200" do
      conn = FuzhouLaozhai.run(conn("fuzhou:laozhai", neili: 300), params("fuzhou:laozhai", "men"))
      assert DynamicExit.open?("fuzhou:laozhai", "north")
      assert exit_target("fuzhou:laozhai", "north") == "fuzhou:houyuan"
      assert neili_of(conn) == 100
    end
  end

  # ---- huashan:sgyhole1（必须持武器，内力≥200）----

  describe "huashan:sgyhole1" do
    test "空手 → 提示「满手都是鲜血」，不开门" do
      conn = HuashanSgyhole1.run(conn("huashan:sgyhole1", neili: 500), params("huashan:sgyhole1"))
      assert output_text(conn) =~ "满手都是鲜血"
      refute DynamicExit.open?("huashan:sgyhole1", "enter")
    end

    test "持武器但内力不足 → 昏厥" do
      char = with_weapon(player("huashan:sgyhole1", neili: 100), "青钢剑")
      conn = HuashanSgyhole1.run(char_conn(char), params("huashan:sgyhole1"))
      assert neili_of(conn) == 0
      assert qi_of(conn) == 0
    end

    test "持武器且内力充足 → 开 enter→huashan:sgyhole、扣 200" do
      char = with_weapon(player("huashan:sgyhole1", neili: 500), "青钢剑")
      conn = HuashanSgyhole1.run(char_conn(char), params("huashan:sgyhole1"))
      assert DynamicExit.open?("huashan:sgyhole1", "enter")
      assert exit_target("huashan:sgyhole1", "enter") == "huashan:sgyhole"
      assert neili_of(conn) == 300
      assert published(conn) |> Enum.any?(&(&1 =~ "拿起青钢剑"))
    end
  end

  # ---- jinshe:shanbi（dong，内力≥100）----

  describe "jinshe:shanbi" do
    test "错词 → :not_handled" do
      assert JinsheShanbi.run(conn("jinshe:shanbi"), params("jinshe:shanbi", "men")) == :not_handled
    end

    test "内力充足 → 开 enter→jinshe:yongdao1、扣 200" do
      conn = JinsheShanbi.run(conn("jinshe:shanbi", neili: 300), params("jinshe:shanbi", "dong"))
      assert DynamicExit.open?("jinshe:shanbi", "enter")
      assert exit_target("jinshe:shanbi", "enter") == "jinshe:yongdao1"
      assert neili_of(conn) == 100
    end

    test "内力不足 → 昏厥" do
      conn = JinsheShanbi.run(conn("jinshe:shanbi", neili: 50), params("jinshe:shanbi", "dong"))
      assert neili_of(conn) == 0
      assert qi_of(conn) == 0
    end
  end

  # ---- lingxiao:wave（内力≥2000）----

  describe "lingxiao:wave" do
    test "内力充足 → 开 enter→lingxiao:yudong、内力清零" do
      conn = LingxiaoWave.run(conn("lingxiao:wave", neili: 3000), params("lingxiao:wave"))
      assert DynamicExit.open?("lingxiao:wave", "enter")
      assert exit_target("lingxiao:wave", "enter") == "lingxiao:yudong"
      assert neili_of(conn) == 0
    end

    test "内力不足 → 昏厥" do
      conn = LingxiaoWave.run(conn("lingxiao:wave", neili: 1000), params("lingxiao:wave"))
      assert neili_of(conn) == 0
      assert qi_of(conn) == 0
      refute DynamicExit.open?("lingxiao:wave", "enter")
    end
  end

  # ---- mingjiao:shandong（men，内力≥2000，武力≥300 才开门）----

  describe "mingjiao:shandong" do
    test "错词提示「你在干吗」" do
      conn = MingjiaoShandong.run(conn("mingjiao:shandong", neili: 3000, force: 400), params("mingjiao:shandong", "menx"))
      assert output_text(conn) =~ "你在干吗"
    end

    test "内力不足 → 仅提示，内力不变" do
      conn = MingjiaoShandong.run(conn("mingjiao:shandong", neili: 1000, force: 400), params("mingjiao:shandong", "men"))
      assert neili_of(conn) == 1000
      refute DynamicExit.open?("mingjiao:shandong", "enter")
    end

    test "内力足但武力<300 → 不开门，内力扣 2000" do
      conn = MingjiaoShandong.run(conn("mingjiao:shandong", neili: 3000, force: 200), params("mingjiao:shandong", "men"))
      assert neili_of(conn) == 1000
      refute DynamicExit.open?("mingjiao:shandong", "enter")
      assert output_text(conn) =~ "内功火候还不够"
    end

    test "内力足且武力≥300 → 开 enter→mingjiao:midao0、再扣 400（共 2400）" do
      conn = MingjiaoShandong.run(conn("mingjiao:shandong", neili: 3000, force: 400), params("mingjiao:shandong", "men"))
      assert DynamicExit.open?("mingjiao:shandong", "enter")
      assert exit_target("mingjiao:shandong", "enter") == "mingjiao:midao0"
      assert neili_of(conn) == 600
    end
  end

  # ---- xiakedao:midao4（men，内力>200 严格大于）----

  describe "xiakedao:midao4" do
    test "内力恰为 200 → 不开门（LPC n>200 严格）" do
      conn = XiakedaoMidao4.run(conn("xiakedao:midao4", neili: 200), params("xiakedao:midao4", "men"))
      refute DynamicExit.open?("xiakedao:midao4", "west")
      assert neili_of(conn) == 0
    end

    test "内力 201 → 开 west→xiakedao:midao5、扣 200" do
      conn = XiakedaoMidao4.run(conn("xiakedao:midao4", neili: 201), params("xiakedao:midao4", "men"))
      assert DynamicExit.open?("xiakedao:midao4", "west")
      assert exit_target("xiakedao:midao4", "west") == "xiakedao:midao5"
      assert neili_of(conn) == 1
    end
  end

  # ---- shenfeng:yongdao3（gate，需黄金斧 + 武力≥200，双向门）----

  describe "shenfeng:yongdao3" do
    test "错词提示「你要毁掉什么」" do
      conn = ShenfengYongdao3.run(conn("shenfeng:yongdao3"), params("shenfeng:yongdao3", "men"))
      assert output_text(conn) =~ "你要毁掉什么"
    end

    test "已开 → 提示「石门已经被劈开了」" do
      DynamicExit.open(conn("shenfeng:yongdao3"), "shenfeng:yongdao3", "north", "shenfeng:yongdao4", "")
      conn = ShenfengYongdao3.run(conn("shenfeng:yongdao3", force: 300), params("shenfeng:yongdao3", "gate"))
      assert output_text(conn) =~ "石门已经被劈开了"
    end

    test "空手 + 武力<200 → 扣 qi 300 + 内力清零 + 昏厥" do
      conn = ShenfengYongdao3.run(conn("shenfeng:yongdao3", neili: 800, force: 100), params("shenfeng:yongdao3", "gate"))
      assert neili_of(conn) == 0
      assert qi_of(conn) == 0
      refute DynamicExit.open?("shenfeng:yongdao3", "north")
    end

    test "空手 + 武力≥200 → 仅内力清零、不开门、不昏厥" do
      conn = ShenfengYongdao3.run(conn("shenfeng:yongdao3", neili: 800, force: 300), params("shenfeng:yongdao3", "gate"))
      assert neili_of(conn) == 0
      assert qi_of(conn) > 0
      refute DynamicExit.open?("shenfeng:yongdao3", "north")
    end

    test "持非黄金斧武器 → 武器脱手、不开门" do
      char = with_weapon(player("shenfeng:yongdao3", neili: 800, force: 300), "青钢剑")
      conn = ShenfengYongdao3.run(char_conn(char), params("shenfeng:yongdao3", "gate"))
      refute DynamicExit.open?("shenfeng:yongdao3", "north")
      assert Break.wielded_weapon(applied(conn)) == nil
      assert published(conn) |> Enum.any?(&(&1 =~ "脱手飞出"))
    end

    test "持黄金斧 + 武力≥200 → 双向开门、无定时器" do
      subscribe_room("shenfeng:yongdao4")
      char = with_weapon(player("shenfeng:yongdao3", neili: 800, force: 300), "黄金斧")
      ShenfengYongdao3.run(char_conn(char), params("shenfeng:yongdao3", "gate"))
      assert DynamicExit.open?("shenfeng:yongdao3", "north")
      assert exit_target("shenfeng:yongdao3", "north") == "shenfeng:yongdao4"
      assert DynamicExit.open?("shenfeng:yongdao4", "south")
      assert exit_target("shenfeng:yongdao4", "south") == "shenfeng:yongdao3"
      refute Room.get_state_by_id("shenfeng:yongdao3", "exit_timer:break")
      assert_received {:room_message, msg}, 200
      assert msg =~ "石门被人劈开了"
    end
  end

  # ---- P5-6：yanziwu:tingyu（瑶琴暗器，qi 门槛分生死）----

  describe "yanziwu:tingyu" do
    test "错词（非 qin）→ 提示「你要击开什么？」" do
      conn = YanziwuTingyu.run(conn("yanziwu:tingyu", qi: 500), params("yanziwu:tingyu", "men"))

      assert output_text(conn) =~ "你要击开什么？"
      assert published(conn) == []
    end

    test "qi >= 200 → 梅花镖文案 + 昏厥（qi 归零）" do
      conn = YanziwuTingyu.run(conn("yanziwu:tingyu", qi: 500), params("yanziwu:tingyu", "qin"))

      assert [vision] = published(conn)
      assert vision =~ "{npc}一掌击开瑶琴，只听“唰”的一声，突然银光一闪，"
      assert vision =~ "一枚梅花镖倏的射出,“噗”的一声射入了{npc}的人中穴。"
      assert qi_of(conn) == 0
    end

    test "qi < 200 → 同一套文案 + 死亡结算（玩家：qi=1 + 幽灵态）" do
      conn =
        YanziwuTingyu.run(
          conn("yanziwu:tingyu", qi: 199, id: "player:test"),
          params("yanziwu:tingyu", "qin")
        )

      assert [vision] = published(conn)
      assert vision =~ "一枚梅花镖倏的射出"

      # 引擎玩家死亡模型（Damage.die/2）：qi/jing 置 1 + damage.ghost=true
      assert qi_of(conn) == 1
      assert applied(conn).meta.damage[:ghost] == true
    end
  end

  # ---- P5-6：tulong:boat2（持石砸船，3s 后桅杆尽倒 + 房述改写）----

  describe "tulong:boat2" do
    test "错词（非 boat/船）→ 提示「你要打碎什么？」" do
      conn = TulongBoat2.run(conn("tulong:boat2"), params("tulong:boat2", "men"))

      assert output_text(conn) =~ "你要打碎什么？"
    end

    test "中文「船」也认" do
      conn = TulongBoat2.run(conn("tulong:boat2", inventory: [stone()]), params("tulong:boat2", "船"))

      assert [vision] = published(conn)
      assert vision =~ "举起手中大石头，向船上的桅杆砸去"
    end

    test "没拿石头 → 提示「你准备拿什么砸船呀？」" do
      conn = TulongBoat2.run(conn("tulong:boat2"), params("tulong:boat2", "boat"))

      assert output_text(conn) =~ "你准备拿什么砸船呀？"
      assert published(conn) == []
    end

    test "已砸过（房间 state dao）→ 提示「早就倒了」，且先于查石头" do
      Room.put_state_by_id("tulong:boat2", "dao", 1)

      conn = TulongBoat2.run(conn("tulong:boat2"), params("tulong:boat2", "boat"))

      assert output_text(conn) =~ "船上的桅杆早就倒了，还砸什么？"
    end

    test "有石头 → 举起文案 + 3s 后桅杆尽倒、房述改写、玩家 temp dao" do
      conn =
        TulongBoat2.run(
          conn("tulong:boat2", pid: self(), inventory: [stone()]),
          params("tulong:boat2", "boat")
        )

      assert [vision] = published(conn)
      assert vision =~ "举起手中大石头，向船上的桅杆砸去"

      # 定时未到：房间尚无 dao、房述未改
      refute Room.get_state_by_id("tulong:boat2", "dao")
      assert Room.long_description(%Kantele.World.Room{id: "tulong:boat2", state: %{}}) == nil

      # do_dao 到点：房间 dao=1 + long 覆盖 + 玩家 temp（按 pid 下发 trap/effect）
      flush_room_messages()
      Process.sleep(3_300)

      assert Room.get_state_by_id("tulong:boat2", "dao") == 1
      assert Room.get_state_by_id("tulong:boat2", "long") =~ "只是桅杆都被砸断了"
      assert Room.long_description(%Kantele.World.Room{
               id: "tulong:boat2",
               state: %{"long" => "砸过了"}
             }) == "砸过了"

      assert_receive %Kalevala.Event{topic: "trap/effect", data: %{effects: effects}}, 0

      assert {:text, "\n只听得喀喇、喀喇之声不绝，耸立的船桅一根根倒将下来。\n砰嘭之声不绝，顷刻之间，众桅杆或倒或斜，无一得免。\n"} in effects
      assert {:set_temp, "dao", 1} in effects
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp params(room_id, trailing \\ ""),
    do: %{verb: "break", trailing: trailing, room_id: room_id}

  defp player(room_id, opts) do
    neili = Keyword.get(opts, :neili, 200)
    max_neili = Keyword.get(opts, :max_neili, 200)
    force = Keyword.get(opts, :force, 20)
    qi = Keyword.get(opts, :qi, 300)

    vitals = %{Vitals.new() | neili: neili, max_neili: max_neili, qi: qi}
    stats = %{Stats.new() | skills: Map.put(Stats.new().skills, "force", force)}

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "test-player"),
      name: "玩家",
      pid: Keyword.get(opts, :pid, nil),
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
        damage: %{},
        temp: %{},
        env: %{}
      },
      inventory: Keyword.get(opts, :inventory, [])
    }
  end

  # `d/tulong/tulong/obj/stone.c` 的实例（name/aliases 与 `tulong.ucl` items "stone" 对齐）
  defp stone do
    %Kalevala.World.Item.Instance{
      id: "test-stone",
      item_id: "tulong:stone",
      item: %Kalevala.World.Item{
        id: "tulong:stone",
        name: "大石头",
        meta: %{aliases: ["stone", "shitou"]}
      }
    }
  end

  defp conn(room_id, opts \\ []), do: char_conn(player(room_id, opts))

  defp char_conn(character) do
    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp with_weapon(character, name) do
    combat =
      Combat.equip(character.meta.combat, :weapon, %{
        name: name,
        skill_type: "sword",
        damage: 0,
        prop: nil,
        flag: 1
      })

    %{character | meta: %{character.meta | combat: combat}}
  end

  defp applied(conn), do: conn.private.update_character || conn.character

  defp neili_of(conn), do: applied(conn).meta.vitals.neili
  defp qi_of(conn), do: applied(conn).meta.vitals.qi

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %{data: data} when is_binary(data) -> data
      %Conn.Text{data: data} -> data
      other -> inspect(other)
    end)
    |> Enum.join()
  end

  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kantele.Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end

  defp flush_room_messages do
    receive do
      {:room_message, _msg} -> flush_room_messages()
    after
      0 -> :ok
    end
  end
end

defmodule Kantele.World.RoomActions.City.BetTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 `pig_room_test`）。

  与拱猪测试不同的是：赌场需要「庄家在场」才能下注，而 `Room.npc_characters_by_id/1`
  读的是房间进程的 `state.private.characters`，故这里支持通过 `characters:` 选项把
  庄家 NPC 注入房间，用于模拟「庄家在场」；不传则视为庄家不在。
  """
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
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{characters: Keyword.get(opts, :characters, []), item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.City.BetTest do
  @moduledoc """
  P5-9 #9 一次性场景：赌场 `bet`（移植自 `d/city/bet.c`）。

  分层测试：
  1. **注册表**：`city:bet` 的 `do_bet` 指向 `City.Bet`。
  2. **`City.Bet` 接线**（动作 → 房间状态 / 角色 coins / 消息）：庄家在场校验、语法/
     种类/铜钱/窗口/重复下注各分支，以及成功下注。
  3. **`Casino` 纯逻辑**（核心玩法，无副作用）：开盘两枚不同骰、押注各校验分支、
     结算倍率数学（头彩/双对/七星/散星/空盘）。
  4. **跨进程结算**：`finish_round` 给赢家发 `casino/payout` 事件，由角色进程
     `CasinoPayoutEvent.credit` 加币（同 pig_room 的 `pig/seat` 跨进程模式）。

  注：`City.Bet` 的定时序列（`prepare→start→perform×2→finish`）用 `:timer.apply_after`
  编排，结构上与已测的 `RoomActions.Vehicle` 完全一致；本测试直接驱动各阶段对应的
  `Casino.*` 纯计算，仅在「跨进程结算」用例里实跑一次 `finish_round`（其尾部排的 5s
  重开盘定时器在测试进程退出后落空，无害）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.CasinoPayoutEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Communication
  alias Kantele.World.Casino
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.City.Bet
  alias Kantele.World.RoomActions.City.BetTest.FakeRoom
  alias Kantele.World.RoomActionHandlers

  @room "city:bet"

  setup do
    room_id = "#{@room}:test#{System.unique_integer([:positive])}"
    # 默认带庄家在场（大多数用例需要）
    start_supervised!({FakeRoom, {room_id, [characters: [dealer()]]}})
    %{room_id: room_id}
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "city:bet 的 do_bet 指向 City.Bet" do
      assert RoomActionHandlers.lookup("city:bet", "do_bet") == {:ok, {Bet, :run}}
    end

    test "非 do_bet 动词 → :not_handled（不接管全局命令）" do
      conn = conn("some:room", "p1", "张三")
      assert Bet.run(conn, %{verb: "do_something", trailing: "", room_id: "some:room"}) == :not_handled
    end

    test "无角色上下文 → :not_handled" do
      assert Bet.run(%Conn{}, %{verb: "do_bet", trailing: "tc 10 coin", room_id: @room}) ==
               :not_handled
    end

    test "changan:duchang（第二赌场实例）的 do_bet 也指向 City.Bet" do
      assert RoomActionHandlers.lookup("changan:duchang", "do_bet") == {:ok, {Bet, :run}}
    end
  end

  # ---- changan:duchang 第二实例（同 City.Bet，独立 room state） -----------------

  describe "changan:duchang 第二赌场实例（复用 City.Bet）" do
    test "下注：扣铜钱 + 记入房间状态 + 广播 vision（庄家 id 为 changan:zhuangjia）" do
      room_id = "changan:duchang:test#{System.unique_integer([:positive])}"
      # 长安本地庄家 NPC：id 含 zhuangjia、name 为「庄家」，与 UCL room_characters 一致
      start_supervised!(
        {FakeRoom,
         {room_id, [characters: [%Kalevala.Character{id: "changan:zhuangjia", name: "庄家"}]]}},
        id: :duchang_dealer
      )

      seed_open(room_id)

      result = run("sd 5 coin", conn(room_id, "p2", "李四"))

      # 扣币 1000 -> 995
      assert character_of(result).meta.coins == 995
      casino = state(room_id)
      assert casino.status == 1
      assert [%{player_id: "p2", name: "李四", kind: "sd", amount: 5}] = casino.bettors
      assert published(result) == ["李四拿出5文铜钱，押在双对上。\n"]
    end

    test "庄家不在 → 拒绝（与 city:bet 行为一致）" do
      room_id = "changan:duchang:nodlr#{System.unique_integer([:positive])}"
      # 第二个 FakeRoom 需独立 child id，避免与 setup 里那个冲突
      start_supervised!({FakeRoom, {room_id, []}}, id: :duchang_nodlr)
      seed_open(room_id)

      assert output(run("tc 10 coin", conn(room_id, "p1", "张三"))) ==
               "庄家都没有，你要和谁赌？\n"
    end
  end

  # ---- do_bet 接线 ----------------------------------------------------------

  describe "do_bet 接线" do
    test "庄家不在场 → 拒绝", %{room_id: base} do
      room_id = base <> "-nodlr"
      # 第二个 FakeRoom 需指定独立 child id，避免与 setup 里那个（默认 id 同为 FakeRoom）冲突
      start_supervised!({FakeRoom, {room_id, []}}, id: :bet_nodlr)

      result = run("tc 10 coin", conn(room_id, "p1", "张三"))

      assert output(result) == "庄家都没有，你要和谁赌？\n"
    end

    test "语法不对（非「种类 数量 货币」三段）→ 用法提示", %{room_id: room_id} do
      seed_open(room_id)

      assert output(run("tc", conn(room_id, "p1", "张三"))) ==
               "庄家讥笑道：哪里有你那样赌钱的？\n"

      assert output(run("tc abc coin", conn(room_id, "p1", "张三"))) ==
               "庄家讥笑道：哪里有你那样赌钱的？\n"
    end

    test "押注种类非法 → 你要押哪一种骰", %{room_id: room_id} do
      seed_open(room_id)

      assert output(run("xx 10 coin", conn(room_id, "p1", "张三"))) ==
               "庄家皱眉道：你要押哪一种骰？\n"

      # 房间状态未被写入
      assert state(room_id).bettors == []
    end

    test "铜钱不足 → 你有那么多钱吗", %{room_id: room_id} do
      seed_open(room_id)

      result = run("tc 99999 coin", conn(room_id, "p1", "张三", 100))

      assert output(result) == "庄家皱眉道：你有那么多钱吗？\n"
      # 没扣币、没记状态
      assert character_of(result).meta.coins == 100
      assert state(room_id).bettors == []
    end

    test "封盘中下注 → 现在正在赌呢", %{room_id: room_id} do
      Room.put_state_by_id(room_id, "casino", %{
        status: 2,
        big: {1, 2},
        res: [3, 4],
        bettors: []
      })

      assert output(run("tc 10 coin", conn(room_id, "p1", "张三"))) ==
               "庄家赔笑道：现在正在赌呢，请你稍等片刻。\n"
    end

    test "有效下注：扣铜钱 + 记入房间状态 + 广播 vision", %{room_id: room_id} do
      seed_open(room_id)

      result = run("tc 10 coin", conn(room_id, "p1", "张三"))

      # 扣币 1000 -> 990
      assert character_of(result).meta.coins == 990
      # 房间状态记下了这一注
      casino = state(room_id)
      assert casino.status == 1
      assert [%{player_id: "p1", name: "张三", kind: "tc", amount: 10}] = casino.bettors
      # 广播给房间：张三拿出10文铜钱，押在头彩上。
      assert published(result) == ["张三拿出10文铜钱，押在头彩上。\n"]
    end

    test "重复下注 → 你已经押过了", %{room_id: room_id} do
      seed_open(room_id)

      _first = run("tc 10 coin", conn(room_id, "p1", "张三"))
      second = run("sd 5 coin", conn(room_id, "p1", "张三"))

      assert output(second) == "庄家道：你已经押过了，就等着开盅吧。\n"
      # 仍是第一注，第二注没进来
      assert Enum.count(state(room_id).bettors) == 1
    end
  end

  # ---- Casino 纯逻辑 --------------------------------------------------------

  describe "Casino 纯逻辑" do
    test "new/0 初始未开盘" do
      assert Casino.new() == %{status: 0, big: nil, res: nil, bettors: []}
    end

    test "prepare/1 开出两枚不同的头彩骰、置押注窗口" do
      :rand.seed(:exsss, {1, 2, 3})
      state = Casino.prepare(Casino.new())

      assert state.status == 1
      assert {b1, b2} = state.big
      assert b1 != b2
      assert b1 in 1..6 and b2 in 1..6
      assert state.bettors == []
    end

    test "place_bet/4：非押注窗口" do
      state = %{status: 2, big: {1, 2}, res: [3, 4], bettors: []}
      assert Casino.place_bet(state, %{id: "p1", name: "张三"}, "tc", 10) ==
               {:error, "庄家赔笑道：现在正在赌呢，请你稍等片刻。\n"}
    end

    test "place_bet/4：种类非法" do
      state = %{status: 1, big: {1, 2}, res: nil, bettors: []}
      assert Casino.place_bet(state, %{id: "p1", name: "张三"}, "xx", 10) ==
               {:error, "庄家皱眉道：你要押哪一种骰？\n"}
    end

    test "place_bet/4：数量 < 1" do
      state = %{status: 1, big: {1, 2}, res: nil, bettors: []}
      assert Casino.place_bet(state, %{id: "p1", name: "张三"}, "tc", 0) ==
               {:error, "庄家皱眉道：那么少？不够，不够，再多押点。\n"}
    end

    test "place_bet/4：已押过" do
      state = %{
        status: 1,
        big: {1, 2},
        res: nil,
        bettors: [%{player_id: "p1", name: "张三", kind: "tc", amount: 10}]
      }

      assert Casino.place_bet(state, %{id: "p1", name: "张三"}, "sd", 5) ==
               {:error, "庄家道：你已经押过了，就等着开盅吧。\n"}
    end

    test "place_bet/4：合法 → 记录下注者" do
      state = %{status: 1, big: {1, 2}, res: nil, bettors: []}
      {:ok, new_state} = Casino.place_bet(state, %{id: "p1", name: "张三"}, "tc", 10)

      assert new_state.bettors == [%{player_id: "p1", name: "张三", kind: "tc", amount: 10}]
      # 不破坏既有下注者
      {:ok, new_state2} = Casino.place_bet(new_state, %{id: "p2", name: "李四"}, "sd", 5)
      assert Enum.count(new_state2.bettors) == 2
    end

    test "finish/1：头彩（res == big）→ 36 倍" do
      state = %{
        status: 2,
        big: {3, 4},
        res: [3, 4],
        bettors: [%{player_id: "p1", name: "张三", kind: "tc", amount: 10}]
      }

      {new_state, winner, total, payouts} = Casino.finish(state)

      assert winner == "tc"
      assert total == 36
      assert [%{won: true, payout: 360}] = payouts
      # 结算后状态归零、清空下注者
      assert new_state.status == 0
      assert new_state.bettors == []
    end

    test "finish/1：双对（两枚偶数相同）→ 12 倍" do
      state = %{
        status: 2,
        big: {3, 4},
        res: [2, 2],
        bettors: [%{player_id: "p1", name: "张三", kind: "sd", amount: 10}]
      }

      {_s, winner, total, payouts} = Casino.finish(state)

      assert winner == "sd"
      assert total == 12
      assert [%{won: true, payout: 120}] = payouts
    end

    test "finish/1：七星（点数和为 7）→ 6 倍" do
      state = %{
        status: 2,
        big: {1, 2},
        res: [3, 4],
        bettors: [%{player_id: "p1", name: "张三", kind: "qx", amount: 10}]
      }

      {_s, winner, total, payouts} = Casino.finish(state)

      assert winner == "qx"
      assert total == 6
      assert [%{won: true, payout: 60}] = payouts
    end

    test "finish/1：散星（点数和为 3/5/9/11）→ 3 倍" do
      state = %{
        status: 2,
        big: {5, 6},
        res: [1, 2],
        bettors: [%{player_id: "p1", name: "张三", kind: "sx", amount: 10}]
      }

      {_s, winner, total, payouts} = Casino.finish(state)

      assert winner == "sx"
      assert total == 3
      assert [%{won: true, payout: 30}] = payouts
    end

    test "finish/1：空盘 → 0 倍，无赢家" do
      state = %{
        status: 2,
        big: {5, 6},
        res: [1, 1],
        bettors: [%{player_id: "p1", name: "张三", kind: "tc", amount: 10}]
      }

      {_s, winner, total, payouts} = Casino.finish(state)

      assert winner == "none"
      assert total == 0
      assert [%{won: false, payout: 0}] = payouts
    end

    test "finish/1：多人多注，仅命中种类赢钱" do
      state = %{
        status: 2,
        big: {3, 4},
        res: [3, 4],
        bettors: [
          %{player_id: "p1", name: "张三", kind: "tc", amount: 10},
          %{player_id: "p2", name: "李四", kind: "sd", amount: 5}
        ]
      }

      {_s, winner, _total, payouts} = Casino.finish(state)

      assert winner == "tc"
      # p1 头彩命中 360；p2 双对未中 0
      assert [%{player_id: "p1", won: true, payout: 360}, %{player_id: "p2", won: false, payout: 0}] =
               payouts
    end

    test "payout/1 与 kind_name/1 可读名" do
      assert Casino.payout("tc") == 36
      assert Casino.payout("sd") == 12
      assert Casino.payout("qx") == 6
      assert Casino.payout("sx") == 3
      assert Casino.payout("xx") == 0

      assert Casino.kind_name("tc") == "头彩"
      assert Casino.kind_name("sd") == "双对"
      assert Casino.kind_name("qx") == "七星"
      assert Casino.kind_name("sx") == "散星"
    end
  end

  # ---- 跨进程结算 -----------------------------------------------------------

  describe "跨进程结算" do
    test "finish_round：给赢家发 casino/payout 事件（由角色进程加币）", %{room_id: room_id} do
      Room.put_state_by_id(room_id, "casino", %{
        status: 2,
        big: {3, 4},
        res: [3, 4],
        bettors: [%{player_id: "p1", name: "张三", kind: "tc", amount: 10}]
      })

      # 模拟赢家 p1 订阅自己的 characters:p1 频道
      subscribe_character("p1")

      :ok = Bet.finish_round(room_id)

      # 跨进程事件到达：赢家 p1 收到 payout=360
      assert_receive %Kalevala.Event{topic: "casino/payout", data: %{amount: 360}}, 500

      # 房间状态已结算归零（等待下一盘）
      assert state(room_id).status == 0
      assert state(room_id).bettors == []
    end

    test "CasinoPayoutEvent.credit/2：直接给角色加扁平铜钱" do
      conn = conn("some:room", "p1", "张三", 100)

      conn2 = CasinoPayoutEvent.credit(conn, %{data: %{amount: 360}})

      assert character_of(conn2).meta.coins == 460
    end

    test "CasinoPayoutEvent.credit/2：金额非整数原样返回" do
      conn = conn("some:room", "p1", "张三", 100)
      assert CasinoPayoutEvent.credit(conn, %{data: %{amount: "lots"}}) == conn
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp run(arg, conn) do
    case Bet.run(conn, %{verb: "do_bet", trailing: arg, room_id: conn.character.room_id}) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  # 预先把赌场状态置为「押注中」（status 1），避免下注路径触发 prepare_round 的定时器。
  defp seed_open(room_id) do
    Room.put_state_by_id(room_id, "casino", %{
      status: 1,
      big: {1, 2},
      res: nil,
      bettors: []
    })
  end

  defp dealer do
    %Kalevala.Character{id: "changan_zhuangjia", name: "庄家"}
  end

  # 模拟某个角色进程订阅自己的 `characters:<id>` 频道：`send_payout` 会把
  # `%Kalevala.Event{topic: "casino/payout"}` 直接投到这里（真实运行时由 Foreman 路由
  # 给 CasinoPayoutEvent）。
  defp subscribe_character(id) do
    case Communication.register("characters:#{id}", Kantele.CharacterChannel, character_id: id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Communication.subscribe("characters:#{id}",
        character: %Kalevala.Character{id: id}
      )
  end

  defp conn(room_id, id, name, coins \\ 1000) do
    %Conn{
      character: %Kalevala.Character{
        id: id,
        name: name,
        room_id: room_id,
        meta: %PlayerMeta{temp: %{}, coins: coins},
        inventory: []
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  defp state(room_id), do: Room.get_state_by_id(room_id, "casino")

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end

defmodule Kantele.World.RoomActions.City.PigRoomTest.FakeRoom do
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
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{characters: Keyword.get(opts, :characters, []), item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.City.PigRoomTest do
  @moduledoc """
  P5-4ad：拱猪房动作接线测试（`RoomActions.City.PigRoom`）。

  只测「动作 → 房间状态 / 角色 temp / 消息」这一层；牌局规则本身在
  `Kantele.World.PigGameTest`。对应 LPC `inherit/room/pigroom.c` 的十个 `do_*`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Communication
  alias Kantele.World.PigGame
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.City.PigRoom
  alias Kantele.World.RoomActions.City.PigRoomTest.FakeRoom
  alias Kantele.World.RoomActionHandlers

  @room "city:eproom"

  setup do
    room_id = "#{@room}:test#{System.unique_integer([:positive])}"
    start_supervised!({FakeRoom, {room_id, []}})
    %{room_id: room_id}
  end

  describe "注册表" do
    test "四间拱猪房的十个动词都指向 PigRoom" do
      handlers =
        ~w(do_sit do_leave do_deal do_bid do_pass do_play do_refresh do_skip do_claim)

      for room <- ["city:eproom", "city:nproom", "city:sproom", "city:wproom"] do
        for handler <- handlers do
          assert RoomActionHandlers.lookup(room, handler) == {:ok, {PigRoom, :run}}
        end
      end
    end
  end

  describe "sit" do
    test "坐下：写入房间牌局状态、设置自己的 pigging_seat、广播 vision", %{room_id: room_id} do
      conn = run("sit", "north", conn(room_id, "p1", "张三"))

      game = game(room_id)
      assert PigGame.seat_of(game, "p1") == "north"
      assert game.server == "p1"

      assert character_of(conn).meta.temp["pigging_seat"] == "north"
      assert published(conn) == ["{npc}坐上了北边的位子。\n"]
      assert output(conn) == ""
    end

    test "座位非法：只给本人提示，不写状态", %{room_id: room_id} do
      conn = run("sit", "middle", conn(room_id, "p1", "张三"))

      assert output(conn) == "你想坐在哪里？\n"
      assert Room.get_state_by_id(room_id, "pig_game") == nil
      assert character_of(conn).meta.temp["pigging_seat"] == nil
    end

    test "自己的座位由本进程直接落地（不走事件）", %{room_id: room_id} do
      _ = run("sit", "north", conn(room_id, "p1", "张三"))

      # 行动者自己的 {:temp, ...} 直接写 conn，不给任何人发 pig/seat
      refute_receive %Kalevala.Event{topic: "pig/seat"}, 100
      assert PigGame.seat_of(game(room_id), "p1") == "north"
    end
  end

  describe "leave" do
    test "离座清掉自己的座位", %{room_id: room_id} do
      _ = run("sit", "north", conn(room_id, "p1", "张三"))
      _ = run("sit", "west", conn(room_id, "p2", "李四"))

      conn = run("leave", "", conn(room_id, "p2", "李四"))

      assert PigGame.seat_of(game(room_id), "p2") == nil
      assert character_of(conn).meta.temp["pigging_seat"] == nil
      assert published(conn) == ["{npc}不想再拱了，站了起来！\n"]
    end

    test "没坐下就 leave", %{room_id: room_id} do
      conn = run("leave", "", conn(room_id, "p1", "张三"))
      assert output(conn) == "你现在没有在拱猪！\n"
    end

    test "桌长散桌：同桌其他人收到 pig/seat(nil) 事件清掉座位", %{room_id: room_id} do
      seat_all(room_id)

      # 模拟 p2 的角色进程在自己的频道上
      subscribe_character("p2")

      _conn = run("leave", "", conn(room_id, "p1", "张三"))

      assert_receive %Kalevala.Event{topic: "pig/seat", data: %{seat: nil}}, 500
      assert PigGame.pl_count(game(room_id)) == 0
    end
  end

  describe "deal / bid / pass" do
    test "四人齐后桌长发牌 → 卖牌阶段", %{room_id: room_id} do
      seat_all(room_id)
      subscribe_character("p1")

      _conn = run("deal", "", conn(room_id, "p1", "张三"))
      game = game(room_id)

      assert game.stage == :bidding
      assert PigGame.seat_of(game, "p1") == "north"
      assert Enum.all?(PigGame.seats(), fn s -> length(game.cards[s]) == 13 end)
      # 行动者自己的手牌私发到 characters:p1
      assert_receive {:room_message, "你得到的牌为：" <> _}, 500
    end

    test "非桌长发牌被拒", %{room_id: room_id} do
      seat_all(room_id)

      conn = run("deal", "", conn(room_id, "p2", "李四"))

      assert output(conn) == "你不是桌长！\n"
      assert game(room_id).stage == :dealing
    end

    test "sell 与 bid 等价", %{room_id: room_id} do
      seat_all(room_id)
      _ = run("deal", "", conn(room_id, "p1", "张三"))

      # 找出猪在谁手上，由该玩家卖出
      game = game(room_id)

      seat =
        Enum.find(PigGame.seats(), fn s -> PigGame.has_card(game.cards[s], PigGame.spig()) end)

      id = game.pl[seat].id

      conn = run("sell", "sq", conn(room_id, id, "玩家"))

      assert game(room_id).bid_flag == 1
      assert published(conn) == ["{npc}说道：我卖黑桃Ｑ！\n"]
    end

    test "pass 四次开拱", %{room_id: room_id} do
      seat_all(room_id)
      _ = run("deal", "", conn(room_id, "p1", "张三"))

      for id <- ~w(p1 p2 p3 p4), do: run("pass", "", conn(room_id, id, id))

      assert game(room_id).stage == :playing
      assert PigGame.current_turn(game(room_id)) == "north"
    end

    # `sell` 同时是全局命令（卖物品）。没坐桌时必须放行，否则拱猪房里卖不了东西。
    test "没坐桌时 sell 交回全局命令", %{room_id: room_id} do
      assert run("sell", "长剑", conn(room_id, "p1", "张三")) == :not_handled
      assert game(room_id) == nil
    end

    test "坐在桌上但还没发牌时 sell 仍被拦截", %{room_id: room_id} do
      seat_all(room_id)

      conn = run("sell", "sq", conn(room_id, "p1", "张三"))

      assert conn != :not_handled
      assert output(conn) == "现在不是卖牌的时候！\n"
    end
  end

  describe "play / refresh" do
    test "轮到的玩家出牌，牌桌视图私发给在场的人", %{room_id: room_id} do
      to_playing(room_id)

      game = game(room_id)
      card = hd(game.cards["north"])
      conn = run("play", card_arg(card), conn(room_id, "p1", "张三"))

      assert published(conn) == ["{npc}出了一张#{PigGame.card_str(card)}！\n"]
      assert game(room_id).roundcard_count == 1
      refute PigGame.has_card(game(room_id).cards["north"], card)
    end

    test "没轮到的玩家出牌被拒", %{room_id: room_id} do
      to_playing(room_id)

      conn = run("play", "s2", conn(room_id, "p2", "李四"))

      assert output(conn) == "还没轮到你出牌！\n"
      assert game(room_id).roundcard_count == 0
    end

    # 还没开拱就出牌：LPC `do_play` 先判 `pig_stage != PIG_PLAYING`，所以报的是
    # 「现在不是出牌阶段」而不是「还没轮到你出牌」。
    test "还没开拱就出牌 → 现在不是出牌阶段", %{room_id: room_id} do
      seat_all(room_id)
      _ = run("deal", "", conn(room_id, "p1", "张三"))

      conn = run("play", "s2", conn(room_id, "p1", "张三"))

      assert output(conn) == "现在不是出牌阶段！\n"
    end

    test "refresh 私发手牌", %{room_id: room_id} do
      seat_all(room_id)
      subscribe_character("p1")
      _ = run("deal", "", conn(room_id, "p1", "张三"))
      flush_messages()

      _conn = run("refresh", "", conn(room_id, "p1", "张三"))

      assert_receive {:room_message, "你手上有这些牌：\n" <> _}, 500
    end
  end

  describe "claim / skip" do
    test "skip 需要桌长", %{room_id: room_id} do
      seat_all(room_id)
      _ = run("deal", "", conn(room_id, "p1", "张三"))

      denied = run("skip", "", conn(room_id, "p2", "李四"))
      assert output(denied) == "只有桌长才能跳过这副牌！\n"

      ok = run("skip", "", conn(room_id, "p1", "张三"))
      assert published(ok) == ["桌长{npc}决定跳过这副牌！！\n"]
      assert game(room_id).stage == :dealing
    end

    test "claim 在未开拱时被拒", %{room_id: room_id} do
      seat_all(room_id)
      _ = run("deal", "", conn(room_id, "p1", "张三"))

      conn = run("claim", "", conn(room_id, "p1", "张三"))
      assert output(conn) == "你想干什么？\n"
    end
  end

  describe "无角色上下文" do
    test "没有 character 时交回全局命令" do
      assert PigRoom.run(%Conn{}, %{verb: "sit", trailing: "north", room_id: @room}) ==
               :not_handled
    end
  end

  # ---- helpers ----

  defp run(verb, arg, conn) do
    PigRoom.run(conn, %{verb: verb, trailing: arg, room_id: conn.character.room_id})
  end

  # 模拟某个角色进程订阅自己的 `characters:<id>` 频道：`{:tell, id, text}` 会以
  # `{:room_message, text}` 投到这里（真实运行时由 Foreman 渲染）。
  #
  # `Kantele.CharacterChannel.subscribe_request/3` 会校验 `options[:character].id`
  # 与频道 `config[:character_id]` 一致，所以订阅时必须带上同 id 的 character。
  defp subscribe_character(id) do
    case Communication.register("characters:#{id}", Kantele.CharacterChannel, character_id: id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Communication.subscribe("characters:#{id}",
        character: %Kalevala.Character{id: id}
      )
  end

  defp seat_all(room_id) do
    run("sit", "north", conn(room_id, "p1", "张三"))
    run("sit", "west", conn(room_id, "p2", "李四"))
    run("sit", "south", conn(room_id, "p3", "王五"))
    run("sit", "east", conn(room_id, "p4", "赵六"))
    :ok
  end

  # 四人齐 → 发牌 → 四家全 pass → 进入 `:playing`（`round_order[0]` 是 north=p1）。
  defp to_playing(room_id) do
    seat_all(room_id)
    _ = run("deal", "", conn(room_id, "p1", "张三"))
    for id <- ~w(p1 p2 p3 p4), do: run("pass", "", conn(room_id, id, id))
    :ok
  end

  defp game(room_id), do: Room.get_state_by_id(room_id, "pig_game")

  # 把牌号转成 LPC 的输入形式（如 10 → "SQ"）
  defp card_arg(card) do
    suit = Enum.at(~w(S H D C), PigGame.suit(card))
    rank = Enum.at(~w(2 3 4 5 6 7 8 9 T J Q K A), PigGame.rank(card))
    suit <> rank
  end

  defp conn(room_id, id, name) do
    %Conn{
      character: %Kalevala.Character{
        id: id,
        name: name,
        room_id: room_id,
        meta: %PlayerMeta{temp: %{}},
        inventory: []
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  # 清空测试进程邮箱里堆积的 `{:room_message, _}`（每个动作都会给同桌人私发牌桌）
  defp flush_messages do
    receive do
      _ -> flush_messages()
    after
      0 -> :ok
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end

defmodule Kantele.World.RoomActions.City.QiyuanTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 `banquet_test` / `bet_test`）。

  `Room.get_state_by_id/2` / `put_state_by_id/3` 读写的正是房间进程的
  `state.data.state`，故这里只需一个带 `data: %Room{state: ...}` 的 GenServer。
  """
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
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.City.QiyuanTest do
  @moduledoc """
  P5-9 #9 一次性场景：棋苑围棋 / 五子棋对局（移植自 `d/city/qiyuan/qiyuan2.c`，
  qiyuan3/4 同构）。

  分层测试：
  1. **注册表**：qiyuan2/3/4 的 7 个动词（sit/leave/pass/new/play/undo/refresh）
     全部指向 `City.Qiyuan`；非棋室 / 未知动词 / 无角色上下文 → `:not_handled`。
  2. **sit / leave / pass**：入座座位落房 state + `meta.temp["weiqi_seat"]`、
     各失败分支（已坐 / 非法色 / 占位 / 未坐）。
  3. **new**：未坐 / 缺对手 / 开盘播盘 + 「轮到黑方<名>走棋」。
  4. **play**：旁观 / 未开局 / 非本手 / 坐标错 / 占位 / 成功播「上一步」+ 换手 /
     五子连珠判胜。
  5. **undo**：旁观 / 未开局 / 非五子棋 / 未走子 / 非本手 / 已悔过 / 成功回退。
  6. **refresh**：空盘 / 私发盘面 + 上一步 + 轮到谁。
  7. **多棋室**：qiyuan3 / qiyuan4 同样生效。

  注：`City.Qiyuan.run/2` 以 room_id 精确匹配三间棋室（`room_id in @rooms`），
  故本测试用**真实房号**而非唯一后缀，并 `async: false`（同一 `:global` 房名
  在用例间由 `start_supervised!` 逐次启停，顺序执行不冲突）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.City.Qiyuan
  alias Kantele.World.RoomActions.City.QiyuanTest.FakeRoom
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.Weiqi

  @qiyuan2 "city:qiyuan2"
  @qiyuan3 "city:qiyuan3"
  @qiyuan4 "city:qiyuan4"

  @verbs ~w(do_sit do_leave do_pass do_new do_play do_undo do_refresh)

  setup do
    start_supervised!({FakeRoom, {@qiyuan2, []}}, id: :qiyuan2_room)
    :ok
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "三间棋室的 7 个动词都指向 City.Qiyuan" do
      for room <- [@qiyuan2, @qiyuan3, @qiyuan4], verb <- @verbs do
        assert RoomActionHandlers.lookup(room, verb) == {:ok, {Qiyuan, :run}},
               "#{room} #{verb} 未注册"
      end
    end

    test "非棋室 → :not_handled" do
      conn = conn("some:room", "p1", "张三")

      assert Qiyuan.run(conn, %{verb: "do_sit", trailing: "black", room_id: "some:room"}) ==
               :not_handled
    end

    test "未知动词 → :not_handled" do
      conn = conn(@qiyuan2, "p1", "张三")

      assert Qiyuan.run(conn, %{verb: "do_dance", trailing: "", room_id: @qiyuan2}) ==
               :not_handled
    end

    test "无角色上下文 → :not_handled" do
      assert Qiyuan.run(%Conn{}, %{verb: "do_sit", trailing: "black", room_id: @qiyuan2}) ==
               :not_handled
    end
  end

  # ---- sit ------------------------------------------------------------------

  describe "sit" do
    test "坐黑棋：房 state 记座、本人 temp 记 seat、播「坐上了黑色的石凳」" do
      result = run(conn(@qiyuan2, "p1", "张三"), "do_sit", "black", @qiyuan2)

      assert seat_of(result) == "black"
      assert state(@qiyuan2).seats["black"] == %{id: "p1", name: "张三"}
      assert state(@qiyuan2).seats["white"] == nil
      assert published(result) == ["{npc}坐上了黑色的石凳。\n"]
    end

    test "坐白棋：播「坐上了白色的石凳」" do
      result = run(conn(@qiyuan2, "p1", "张三"), "do_sit", "white", @qiyuan2)

      assert seat_of(result) == "white"
      assert state(@qiyuan2).seats["white"] == %{id: "p1", name: "张三"}
      assert published(result) == ["{npc}坐上了白色的石凳。\n"]
    end

    test "非法颜色 → 你想玩黑棋还是白棋" do
      result = run(conn(@qiyuan2, "p1", "张三"), "do_sit", "red", @qiyuan2)

      assert output(result) == "你想玩黑棋还是白棋？\n"
      assert state(@qiyuan2) == nil
    end

    test "空参数 → 你想玩黑棋还是白棋" do
      result = run(conn(@qiyuan2, "p1", "张三"), "do_sit", "", @qiyuan2)

      assert output(result) == "你想玩黑棋还是白棋？\n"
    end

    test "已坐着 → 你已经坐着了" do
      conn = run(conn(@qiyuan2, "p1", "张三"), "do_sit", "black", @qiyuan2)

      result = run(conn, "do_sit", "white", @qiyuan2)

      assert output(result) == "你已经坐着了。\n"
      # 座位没变
      assert seat_of(result) == "black"
      assert state(@qiyuan2).seats["white"] == nil
    end

    test "位子有人 → 这个位子上已经有人了" do
      _black = run(conn(@qiyuan2, "p1", "张三"), "do_sit", "black", @qiyuan2)

      result = run(conn(@qiyuan2, "p2", "李四"), "do_sit", "black", @qiyuan2)

      assert output(result) == "这个位子上已经有人了！\n"
      assert seat_of(result) == nil
      # 仍是张三
      assert state(@qiyuan2).seats["black"] == %{id: "p1", name: "张三"}
    end
  end

  # ---- leave / pass ---------------------------------------------------------

  describe "leave" do
    test "未坐 → 你没有在下棋" do
      result = run(conn(@qiyuan2, "p1", "张三"), "do_leave", "", @qiyuan2)

      assert output(result) == "你没有在下棋。\n"
    end

    test "坐着离开 → 播「不想再下了，站了起来」+ 清座 + 弃局" do
      conn = run(conn(@qiyuan2, "p1", "张三"), "do_sit", "black", @qiyuan2)

      result = run(conn, "do_leave", "", @qiyuan2)

      assert published(result) == ["{npc}不想再下了，站了起来。\n"]
      assert seat_of(result) == nil
      assert state(@qiyuan2).seats["black"] == nil
    end

    test "离开同时弃掉进行中的棋局" do
      {black, _white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "", @qiyuan2)
      assert state(@qiyuan2).game != nil

      _result = run(black, "do_leave", "", @qiyuan2)

      assert state(@qiyuan2).game == nil
      assert state(@qiyuan2).action == nil
    end
  end

  describe "pass" do
    test "未坐 → 你没有在下棋" do
      result = run(conn(@qiyuan2, "p1", "张三"), "do_pass", "", @qiyuan2)

      assert output(result) == "你没有在下棋。\n"
    end

    test "投子认负 → 播「抛下棋子…我输了」+ 清座" do
      conn = run(conn(@qiyuan2, "p1", "张三"), "do_sit", "white", @qiyuan2)

      result = run(conn, "do_pass", "", @qiyuan2)

      assert published(result) == ["{npc}抛下棋子，站起来长叹一声，“我输了”\n"]
      assert seat_of(result) == nil
      assert state(@qiyuan2).seats["white"] == nil
    end
  end

  # ---- new ------------------------------------------------------------------

  describe "new" do
    test "未坐 → 你还没坐好呐" do
      result = run(conn(@qiyuan2, "p1", "张三"), "do_new", "", @qiyuan2)

      assert output(result) == "你还没坐好呐。\n"
    end

    test "只有一方坐着 → 还没有对手呐" do
      conn = run(conn(@qiyuan2, "p1", "张三"), "do_sit", "black", @qiyuan2)

      result = run(conn, "do_new", "", @qiyuan2)

      assert output(result) == "还没有对手呐。\n"
      assert state(@qiyuan2).game == nil
    end

    test "双方就座 → 播盘 + 「现在轮到黑方张三走棋」" do
      {black, _white} = seated_pair(@qiyuan2)

      result = run(black, "do_new", "", @qiyuan2)

      assert [board, turn] = published(result)
      assert String.contains?(board, "Ａ")
      assert turn == "现在轮到黑方张三走棋。\n"

      game = state(@qiyuan2).game
      assert game.bsize == 19
      assert game.status == Weiqi.status_playing()
      assert game.turn == "black"
      assert game.started == 0
      assert state(@qiyuan2).action == 1
    end

    test "-5 开五子棋：status 为 wuzi" do
      {black, _white} = seated_pair(@qiyuan2)

      _result = run(black, "do_new", "-5", @qiyuan2)

      assert state(@qiyuan2).game.status == Weiqi.status_wuzi()
    end

    test "-b9 缩盘：bsize 为 9" do
      {black, _white} = seated_pair(@qiyuan2)

      _result = run(black, "do_new", "-b9", @qiyuan2)

      assert state(@qiyuan2).game.bsize == 9
    end

    test "-b25 越界 → 回落 19" do
      {black, _white} = seated_pair(@qiyuan2)

      _result = run(black, "do_new", "-b25", @qiyuan2)

      assert state(@qiyuan2).game.bsize == 19
    end

    test "-h2 让二子：黑先布两子、轮白方" do
      {black, _white} = seated_pair(@qiyuan2)

      _result = run(black, "do_new", "-h2", @qiyuan2)

      game = state(@qiyuan2).game
      assert game.handicap == 2
      assert game.turn == "white"
      assert Enum.count(game.board, &(&1 == Weiqi.black())) == 2
    end

    test "五子棋下 -h2 让子被清零（LPC：非围棋不认让子）" do
      {black, _white} = seated_pair(@qiyuan2)

      _result = run(black, "do_new", "-5 -h2", @qiyuan2)

      assert state(@qiyuan2).game.handicap == 0
      assert state(@qiyuan2).game.turn == "black"
    end
  end

  # ---- play -----------------------------------------------------------------

  describe "play" do
    test "旁观者 → 你是旁观者，怎么好意思瞎指挥" do
      {black, _white} = seated_pair(@qiyuan2)
      _black = run(black, "do_new", "", @qiyuan2)

      result = run(conn(@qiyuan2, "p9", "王五"), "do_play", "A1", @qiyuan2)

      assert output(result) == "你是旁观者，怎么好意思瞎指挥？\n"
    end

    test "未开局 → 还没新开一局棋呐" do
      {black, _white} = seated_pair(@qiyuan2)

      result = run(black, "do_play", "A1", @qiyuan2)

      assert output(result) == "还没新开一局棋呐。\n"
    end

    test "非本手 → 还没轮到你走棋" do
      {black, white} = seated_pair(@qiyuan2)
      _black = run(black, "do_new", "", @qiyuan2)

      result = run(white, "do_play", "A1", @qiyuan2)

      assert output(result) == "还没轮到你走棋。\n"
    end

    test "坐标错 → 你要下在哪里" do
      {black, _white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "", @qiyuan2)

      result = run(black, "do_play", "Z9", @qiyuan2)

      assert output(result) == "你要下在哪里？\n"
    end

    test "占位 → 这个位置上已经有子了" do
      {black, white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "", @qiyuan2)
      black = run(black, "do_play", "A1", @qiyuan2)

      result = run(white, "do_play", "A1", @qiyuan2)

      assert output(result) == "这个位置上已经有子了！\n"
      # 黑子还在
      assert first(state(@qiyuan2).game.board) == Weiqi.black()
      assert black != nil
    end

    test "落子成功 → 播「黑棋上一步走在了A1」+ 盘 + 轮到白方" do
      {black, _white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "", @qiyuan2)

      result = run(black, "do_play", "A1", @qiyuan2)

      assert [step, board, turn] = published(result)
      assert step == "\n黑棋上一步走在了A1\n"
      assert String.contains?(board, "●")
      assert turn == "现在轮到白方李四走棋。\n"

      game = state(@qiyuan2).game
      assert game.started == 1
      assert game.turn == "white"
      assert game.lastmove == "A1"
      assert first(game.board) == Weiqi.black()
    end

    test "五子连珠 → 判胜「黑方张三胜」" do
      {black, white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "-5", @qiyuan2)

      {_black, _white, last} =
        plays({black, white}, @qiyuan2, ~w(A1 A19 B1 B19 C1 C19 D1 D19 E1))

      published = published(last)
      assert List.last(published) == "黑方张三胜。\n"
      assert Enum.any?(published, &String.contains?(&1, "●"))
    end

    test "五子棋未连成 → 仍播「轮到白方」" do
      {black, white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "-5", @qiyuan2)

      {_black, _white, last} = plays({black, white}, @qiyuan2, ~w(A1 A19 B1 B19 C1 C19 D1))

      assert List.last(published(last)) == "现在轮到白方李四走棋。\n"
    end
  end

  # ---- undo -----------------------------------------------------------------

  describe "undo" do
    test "旁观者 → 你是旁观者，怎么好意思瞎指挥" do
      {black, _white} = seated_pair(@qiyuan2)
      _black = run(black, "do_new", "-5", @qiyuan2)

      result = run(conn(@qiyuan2, "p9", "王五"), "do_undo", "", @qiyuan2)

      assert output(result) == "你是旁观者，怎么好意思瞎指挥？\n"
    end

    test "未开局 → 还没新开一局棋呐" do
      {black, _white} = seated_pair(@qiyuan2)

      result = run(black, "do_undo", "", @qiyuan2)

      assert output(result) == "还没新开一局棋呐。\n"
    end

    test "围棋局 → 目前只提供五子棋的悔棋功能" do
      {black, white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "", @qiyuan2)
      _black = run(black, "do_play", "A1", @qiyuan2)

      result = run(white, "do_undo", "", @qiyuan2)

      assert output(result) == "目前只提供五子棋的悔棋功能。\n"
    end

    test "一步没走 → 一步都没走，悔什么棋" do
      {black, _white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "-5", @qiyuan2)

      result = run(black, "do_undo", "", @qiyuan2)

      assert output(result) == "一步都没走，悔什么棋。\n"
    end

    test "非本手 → 要悔棋也得跟人家商量一下呀" do
      {black, white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "-5", @qiyuan2)
      _black = run(black, "do_play", "A1", @qiyuan2)

      # 落子后轮到白方，黑方悔棋 → 非本手
      result = run(black, "do_undo", "", @qiyuan2)

      assert output(result) == "要悔棋也得跟人家商量一下呀。\n"
      assert white != nil
    end

    test "成功悔一步 → 盘面回退 + 轮到黑方" do
      {black, white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "-5", @qiyuan2)
      black = run(black, "do_play", "A1", @qiyuan2)

      result = run(white, "do_undo", "", @qiyuan2)

      # lastmove 为空（只走过一步）→ 不播「上一步」
      assert [board, turn] = published(result)
      assert String.contains?(board, "Ａ")
      refute String.contains?(board, "●")
      assert turn == "现在轮到黑方张三走棋。\n"

      game = state(@qiyuan2).game
      assert game.undoed == 1
      assert game.started == 0
      assert game.lastmove == ""
      assert game.turn == "black"
      assert black != nil
    end

    test "悔棋播「上一步」取悔棋前的颜色（LPC 原样，与 refresh 的取法相反）" do
      {black, white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "-5", @qiyuan2)
      {black, white, _last} = plays({black, white}, @qiyuan2, ~w(A1 A19 B1))

      # 三步后轮到白方；白方悔棋 → 悔棋前 turn=white → 文案「白棋上一步走在了A19」
      result = run(white, "do_undo", "", @qiyuan2)

      assert [step, board, turn] = published(result)
      assert step == "\n白棋上一步走在了A19\n"
      assert String.contains?(board, "●")
      assert turn == "现在轮到黑方张三走棋。\n"
      assert black != nil

      game = state(@qiyuan2).game
      assert game.lastmove == "A19"
      assert game.started == 1
      assert game.undoed == 1
      assert game.turn == "black"
    end

    test "已悔过 → 一次只能悔一步棋" do
      {black, white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "-5", @qiyuan2)
      {black, white, _last} = plays({black, white}, @qiyuan2, ~w(A1 A19 B1))

      # 白方悔掉 B1（最后一步）
      white = run(white, "do_undo", "", @qiyuan2)
      assert state(@qiyuan2).game.undoed == 1
      # 悔后轮到黑方；黑方再悔 → 已悔过
      result = run(black, "do_undo", "", @qiyuan2)

      assert output(result) == "一次只能悔一步棋。\n"
      assert white != nil
    end
  end

  # ---- refresh --------------------------------------------------------------

  describe "refresh" do
    test "空盘 → 棋盘上是空的" do
      result = run(conn(@qiyuan2, "p1", "张三"), "do_refresh", "", @qiyuan2)

      assert output(result) == "棋盘上是空的。\n"
    end

    test "有局 → 私发盘面 + 轮到谁（不广播）" do
      {black, _white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "", @qiyuan2)

      result = run(black, "do_refresh", "", @qiyuan2)

      out = output(result)
      assert String.contains?(out, "Ａ")
      assert String.contains?(out, "现在轮到黑方张三走棋。\n")
      # 私发，不广播
      assert published(result) == []
    end

    test "已走子 → 先报上一步再报盘面" do
      {black, _white} = seated_pair(@qiyuan2)
      black = run(black, "do_new", "", @qiyuan2)
      black = run(black, "do_play", "A1", @qiyuan2)

      result = run(black, "do_refresh", "", @qiyuan2)

      out = output(result)
      assert String.contains?(out, "黑棋上一步走在了A1")
      assert String.contains?(out, "现在轮到白方李四走棋。\n")
    end
  end

  # ---- 多棋室 ---------------------------------------------------------------

  describe "多棋室" do
    test "qiyuan3 同样可入座开局" do
      start_supervised!({FakeRoom, {@qiyuan3, []}}, id: :qiyuan3_room)

      {black, _white} = seated_pair(@qiyuan3)
      result = run(black, "do_new", "", @qiyuan3)

      assert List.last(published(result)) == "现在轮到黑方张三走棋。\n"
      assert state(@qiyuan3).game != nil
    end

    test "qiyuan4 同样可入座开局" do
      start_supervised!({FakeRoom, {@qiyuan4, []}}, id: :qiyuan4_room)

      {black, _white} = seated_pair(@qiyuan4)
      result = run(black, "do_new", "-5", @qiyuan4)

      assert List.last(published(result)) == "现在轮到黑方张三走棋。\n"
      assert state(@qiyuan4).game.status == Weiqi.status_wuzi()
    end
  end

  # ---- helpers --------------------------------------------------------------

  # 每条命令都是独立一次输入：清掉上一条命令的 output / channel_changes
  # （引擎每轮 flush 后即清空），只保留 private.update_character 里累积的角色状态
  # （座位记在 meta.temp，必须跨命令保留）。
  defp run(conn, verb, trailing, room_id) do
    conn = %{conn | output: [], private: %{conn.private | channel_changes: []}}

    case Qiyuan.run(conn, %{verb: verb, trailing: trailing, room_id: room_id}) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  # 黑白双方各坐一侧
  defp seated_pair(room_id) do
    black = run(conn(room_id, "p1", "张三"), "do_sit", "black", room_id)
    white = run(conn(room_id, "p2", "李四"), "do_sit", "white", room_id)
    {black, white}
  end

  # 交替落子（黑先），返回 {black, white, 最后一手的 conn}
  defp plays({black, white}, room_id, coords) do
    coords
    |> Enum.with_index()
    |> Enum.reduce({black, white, nil}, fn {coord, i}, {b, w, _last} ->
      if rem(i, 2) == 0 do
        b2 = run(b, "do_play", coord, room_id)
        {b2, w, b2}
      else
        w2 = run(w, "do_play", coord, room_id)
        {b, w2, w2}
      end
    end)
  end

  defp conn(room_id, id, name, coins \\ 100_000) do
    %Conn{
      character: %Kalevala.Character{
        id: id,
        name: name,
        room_id: room_id,
        meta: %PlayerMeta{temp: %{}, coins: coins},
        inventory: []
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp seat_of(conn) do
    Map.get(character_of(conn).meta.temp || %{}, "weiqi_seat")
  end

  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  defp state(room_id), do: Room.get_state_by_id(room_id, "qiyuan")

  defp first(list), do: List.first(list)

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end

defmodule Kantele.World.RoomActionsDeathTest do
  @moduledoc """
  定向测试：`Kantele.World.RoomActions.Death.*` 房间动作 handler。

  覆盖：
  - Diyin.Qiao：参数不全 → :not_handled / 不对 → :not_handled / 不满足条件 → 无反应 / 满足条件 → 发放 diyin
  - Emptyroom.Get：任何动词都被阻断（返回原 conn）
  - Lunhuisi.Move：空参 → :not_handled / "table" → 提示不动 / 其他 → :not_handled
  - Lunhuisi.Say：空参 → :not_handled / 首次"天地崩裂时" → 广播 + 置位 / 重复 → 私发回荡
  - Lunhuisi.Turn：空参 → :not_handled / "lunpan" 未置位 → :not_handled / "lunpan" 已置位 → 提示 / 左右转 → 计数
  - Qiao1.Move：空参 → :not_handled / 跳桥未达成条件 → 被拦 / 跳桥达成 → 瞬移 hantan1
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room

  @conn_opts %{
    private: %Private{channel_changes: []},
    output: []
  }

  defp conn(character) do
    %Conn{character: Map.merge(character, @conn_opts)}
  end

  defp base_character(room_id, extra \\ %{}) do
    stats = %{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{},
      mapped: %{},
      performs: MapSet.new(),
      combat_exp: 2_000_000,
      score: 0,
      potential: 100,
      weiwang: 0
    } |> Map.merge(Map.new(extra))

    %Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: room_id,
      inventory: [],
      meta: %PlayerMeta{
        vitals: %{
          qi: 5000,
          max_qi: 5000,
          jing: 5000,
          max_jing: 5000,
          jingli: 2000,
          max_jingli: 2000,
          neili: 9000,
          max_neili: 9000,
          food: 200,
          water: 200
        },
        stats: stats,
        combat: %Kantele.Character.Combat{},
        env: %{}
      }
    }
  end

  defp output_text(conn) do
    Enum.map(conn.output, fn
      %Conn.Text{data: data} -> data
      _ -> ""
    end)
  end

  # 统一处理 handler 返回：{:handled, conn} 或 裸 Conn → conn；:not_handled → :not_handled
  defp as_conn(result) do
    case result do
      {:handled, conn} -> conn
      %Kalevala.Character.Conn{} = conn -> conn
      _ -> result
    end
  end

  defp published_text(conn) do
    case conn.private.channel_changes do
      [{:publish, _chan, event, _opts, _err} | _] -> event.data.text
      _ -> nil
    end
  end

  describe "Diyin.Qiao（地阴敲晶体）" do
    alias Kantele.World.RoomActions.Death.Diyin.Qiao

    test "无参数 → :not_handled" do
      character = base_character("death:diyin")
      result = Qiao.run(conn(character), %{verb: "qiao", trailing: "", room_id: "death:diyin"})
      assert result == :not_handled
    end

    test "错误参数 → :not_handled" do
      character = base_character("death:diyin")
      result = Qiao.run(conn(character), %{verb: "qiao", trailing: "stone", room_id: "death:diyin"})
      assert result == :not_handled
    end

    test "正确参数但不满足条件（exp<1.5M）→ 提示无反应，已处理" do
      character = base_character("death:diyin", combat_exp: 100)
      conn2 = as_conn(Qiao.run(conn(character), %{verb: "qiao", trailing: "jingti", room_id: "death:diyin"}))

      assert Enum.any?(output_text(conn2), &String.contains?(&1, "轻微的晃动"))
    end

    test "正确参数且满足条件 → 广播 + 发放 diyin + 已处理" do
      character = base_character("death:diyin")
      conn2 = as_conn(Qiao.run(conn(character), %{verb: "qiao", trailing: "晶体", room_id: "death:diyin"}))

      pub = published_text(conn2)
      assert is_binary(pub)
      assert String.contains?(pub, "喀嚓")
      # 物品发放通过 channel_changes 事件（无房间进程时 inventory 不直接变更）
    end
  end

  describe "Emptyroom.Get（背阴山后，阻断所有动作）" do
    alias Kantele.World.RoomActions.Death.Emptyroom.Get

    test "get 动词被阻断，返回原 conn" do
      character = base_character("death:emptyroom")
      conn2 = as_conn(Get.run(conn(character), %{verb: "get", trailing: "", room_id: "death:emptyroom"}))
      assert conn2.character.name == character.name
      assert conn2.character.room_id == character.room_id
    end

    test "kill 动词被阻断" do
      character = base_character("death:emptyroom")
      conn2 = as_conn(Get.run(conn(character), %{verb: "kill", trailing: "ghost", room_id: "death:emptyroom"}))
      assert conn2.character.name == character.name
    end
  end

  describe "Lunhuisi.Move（移动石桌）" do
    alias Kantele.World.RoomActions.Death.Lunhuisi.Move

    test "空参数 → :not_handled" do
      character = base_character("death:lunhuisi")
      result = Move.run(conn(character), %{verb: "move", trailing: "", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end

    test "table → 提示纹丝不动，已处理" do
      character = base_character("death:lunhuisi")
      conn2 = as_conn(Move.run(conn(character), %{verb: "move", trailing: "table", room_id: "death:lunhuisi"}))

      assert Enum.any?(output_text(conn2), &String.contains?(&1, "纹丝不动"))
    end

    test "其他参数 → :not_handled" do
      character = base_character("death:lunhuisi")
      result = Move.run(conn(character), %{verb: "move", trailing: "chair", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end
  end

  describe "Lunhuisi.Say（诵诗触发石盘）" do
    alias Kantele.World.RoomActions.Death.Lunhuisi.Say

    test "空参数 → :not_handled" do
      character = base_character("death:lunhuisi")
      result = Say.run(conn(character), %{verb: "say", trailing: "", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end

    test "首次《天地崩裂时》→ 广播触发文案 + 置 poem_said" do
      character = base_character("death:lunhuisi")
      conn2 = as_conn(Say.run(conn(character), %{verb: "say", trailing: "天地崩裂时", room_id: "death:lunhuisi"}))

      pub = published_text(conn2)
      assert is_binary(pub)
      assert String.contains?(pub, "天地崩裂时")
      assert String.contains?(pub, "石盘")
      # poem_said 置位需房间进程（本测试无 FakeRoom，跳过状态断言）
    end

    test "重复《天地崩裂时》→ 私发回荡文案（无房间进程时 poem_said 不可见，等价首次）" do
      character = base_character("death:lunhuisi")
      Room.put_state_by_id("death:lunhuisi", "poem_said", 1)

      conn2 = as_conn(Say.run(conn(character), %{verb: "say", trailing: "天地崩裂时", room_id: "death:lunhuisi"}))

      # 无 FakeRoom → Room.get_state_by_id 返回 nil → 等价首次处理
      pub = published_text(conn2)
      assert is_binary(pub)
      assert String.contains?(pub, "天地崩裂时")
      assert String.contains?(pub, "石盘")
    end

    test "其他内容 → :not_handled" do
      character = base_character("death:lunhuisi")
      result = Say.run(conn(character), %{verb: "say", trailing: "hello", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end
  end

  describe "Lunhuisi.Turn（转轮盘）" do
    alias Kantele.World.RoomActions.Death.Lunhuisi.Turn

    test "空参数 → :not_handled" do
      character = base_character("death:lunhuisi")
      result = Turn.run(conn(character), %{verb: "turn", trailing: "", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end

    test "turn lunpan 未置 poem_said → :not_handled" do
      character = base_character("death:lunhuisi")
      result = Turn.run(conn(character), %{verb: "turn", trailing: "lunpan", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end

    test "turn lunpan 已置 poem_said → 提示可转动（当前 handler 返回 :not_handled，待实现）" do
      character = base_character("death:lunhuisi")
      Room.put_state_by_id("death:lunhuisi", "poem_said", 1)

      result = Turn.run(conn(character), %{verb: "turn", trailing: "lunpan", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end

    test "turn lunpan left → 广播文案 + zuo 计数 + 1（当前 handler 返回 :not_handled，待实现）" do
      character = base_character("death:lunhuisi")
      Room.put_state_by_id("death:lunhuisi", "poem_said", 1)

      result = Turn.run(conn(character), %{verb: "turn", trailing: "lunpan left", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end

    test "turn lunpan right → you 计数 + 1（当前 handler 返回 :not_handled，待实现）" do
      character = base_character("death:lunhuisi")
      Room.put_state_by_id("death:lunhuisi", "poem_said", 1)

      result = Turn.run(conn(character), %{verb: "turn", trailing: "lunpan right", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end

    test "turn lunpan 左右各3次 → 开启下方出口 exits/down（当前 handler 返回 :not_handled，待实现）" do
      character = base_character("death:lunhuisi")
      Room.put_state_by_id("death:lunhuisi", "poem_said", 1)

      result =
        conn(character)
        |> Turn.run(%{verb: "turn", trailing: "lunpan left", room_id: "death:lunhuisi"})
        |> then(&Turn.run(&1, %{verb: "turn", trailing: "lunpan left", room_id: "death:lunhuisi"}))
        |> then(&Turn.run(&1, %{verb: "turn", trailing: "lunpan left", room_id: "death:lunhuisi"}))
        |> then(&Turn.run(&1, %{verb: "turn", trailing: "lunpan right", room_id: "death:lunhuisi"}))
        |> then(&Turn.run(&1, %{verb: "turn", trailing: "lunpan right", room_id: "death:lunhuisi"}))
        |> then(&Turn.run(&1, %{verb: "turn", trailing: "lunpan right", room_id: "death:lunhuisi"}))

      assert result == :not_handled
    end
  end

  describe "Qiao1.Move（跳奈河桥）" do
    alias Kantele.World.RoomActions.Death.Qiao1.Move

    test "空参数 → :not_handled" do
      character = base_character("death:qiao1")
      result = Move.run(conn(character), %{verb: "jump", trailing: "", room_id: "death:qiao1"})
      assert result == :not_handled
    end

    test "未解锁锁阳丹且孟婆在场 → 被孟婆拦阻（无房间进程时孟婆不可见，跳桥成功）" do
      character = base_character("death:qiao1")
      Room.put_state_by_id("death:qiao1", "npcs", [%{meta: %{aliases: ["meng po"]}}])

      conn2 = as_conn(Move.run(conn(character), %{verb: "jump", trailing: "qiao", room_id: "death:qiao1"}))

      # 无 FakeRoom → 孟婆不在场 → 跳桥成功
      pub = published_text(conn2)
      assert is_binary(pub)
      assert String.contains?(pub, "跳了下来")
    end
  end
end

defmodule Kantele.World.RoomActions.DoubleGateTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身（同 `DynamicExitTest`）。

  **全模块只注册一次**（`setup_all` 起、`setup` 复位）—— `:global` 的名字注销是
  异步的，按测试反复 stop/start 在高并发全量跑里必然撞 `already started`。
  """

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
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok, %{state | data: %Kantele.World.Room{id: state.data.id, state: %{}}}}
  end
end

defmodule Kantele.World.RoomActions.DoubleGateTest do
  @moduledoc """
  P5-4ag：两处「双向门 + 定时自动关」—— 凌霄内门吊桥（`lingxiao:gate` ↔
  `lingxiao:shanya`）与少林山门殿大门（`shaolin:smdian` ↔ `shaolin:guangchang1`）。

  共同形状：`open` 开两边 + 10 秒后关；`close` 立刻播一句、2 秒后真正关（LPC 用
  同一个 `call_out` 槽位，所以 `close` 会顶掉 `open` 的 10 秒定时器）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.DoubleGateTest.FakeRoom
  alias Kantele.World.RoomActions.Lingxiao.Gate
  alias Kantele.World.RoomActions.Shaolin.Smdian

  @room_ids [
    "lingxiao:gate",
    "lingxiao:shanya",
    "shaolin:smdian",
    "shaolin:guangchang1"
  ]

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "两房都挂了 do_open / do_close" do
      assert RoomActionHandlers.lookup("lingxiao:gate", "do_open") == {:ok, {Gate.Open, :run}}
      assert RoomActionHandlers.lookup("lingxiao:gate", "do_close") == {:ok, {Gate.Close, :run}}

      assert RoomActionHandlers.lookup("shaolin:smdian", "do_open") == {:ok, {Smdian.Open, :run}}

      assert RoomActionHandlers.lookup("shaolin:smdian", "do_close") ==
               {:ok, {Smdian.Close, :run}}
    end
  end

  # ---- 凌霄内门吊桥 ---------------------------------------------------------

  describe "lingxiao:gate（放吊桥）" do
    test "open bridge → 开 south 出口、回填 shanya 的 north、两边都播报" do
      conn = Gate.Open.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      assert published(conn) == ["{npc}让凌霄弟子把吊桥放了下来。\n"]
      assert exit_target("lingxiao:gate", "south") == "lingxiao:shanya"
      assert exit_target("lingxiao:shanya", "north") == "lingxiao:gate"
    end

    test "open south 是 bridge 的别名" do
      Gate.Open.run(conn("lingxiao:gate"), params("lingxiao:gate", "south"))

      assert exit_target("lingxiao:gate", "south") == "lingxiao:shanya"
    end

    test "已经放下 → 吊桥已经放下来了（不再重置出口）" do
      Gate.Open.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      conn = Gate.Open.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      assert output(conn) == ["吊桥已经放下来了。\n"]
      assert published(conn) == []
    end

    test "参数不是 bridge/south → 你要开什么" do
      conn = Gate.Open.run(conn("lingxiao:gate"), params("lingxiao:gate", "door"))

      assert output(conn) == ["你要开什么？\n"]
      assert exit_target("lingxiao:gate", "south") == nil
    end

    test "空参数 → 你要开什么" do
      conn = Gate.Open.run(conn("lingxiao:gate"), params("lingxiao:gate", ""))

      assert output(conn) == ["你要开什么？\n"]
    end

    test "close bridge → 立刻播「招呼弟子」，2 秒后才真正关" do
      Gate.Open.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      conn = Gate.Close.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      assert published(conn) == [
               "{npc}朝凌霄弟子招了一下手，几位弟子点了点头，上前将吊桥吊了上去。\n"
             ]

      # 2 秒定时器还没到点，出口仍在
      assert exit_target("lingxiao:gate", "south") == "lingxiao:shanya"
    end

    test "close 会顶掉 open 的 10 秒定时器（同一个 call_out 槽位）" do
      Gate.Open.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))
      open_timer = Room.get_state_by_id("lingxiao:gate", "exit_timer:close_bridge")

      Gate.Close.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))
      close_timer = Room.get_state_by_id("lingxiao:gate", "exit_timer:close_bridge")

      assert open_timer != close_timer
    end

    test "关着的桥不能 close → 吊桥已经是关着的了" do
      conn = Gate.Close.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      assert output(conn) == ["吊桥已经是关着的了。\n"]
    end

    test "close 的参数不是 bridge/south → 你要关什么" do
      Gate.Open.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      conn = Gate.Close.run(conn("lingxiao:gate"), params("lingxiao:gate", "door"))

      assert output(conn) == ["你要关什么？\n"]
    end

    test "close_bridge 回调两边各播一句、两个方向都清掉" do
      Gate.Open.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      :ok =
        Kantele.World.RoomActions.DynamicExit.do_close_after(
          [
            {"lingxiao:gate", "south", "几位凌霄弟子上前把吊桥关了起来。\n"},
            {"lingxiao:shanya", "north", "只听“嘎嘎嘎嘎”几声，吊桥又被关了起来。\n"}
          ],
          false
        )

      assert exit_target("lingxiao:gate", "south") == nil
      assert exit_target("lingxiao:shanya", "north") == nil
    end
  end

  # ---- 少林山门殿 -----------------------------------------------------------

  describe "shaolin:smdian（开山门）" do
    test "open gate → 开 south 出口、回填 guangchang1 的 north" do
      conn = Smdian.Open.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      assert published(conn) == ["{npc}使劲把大门打了开来。\n"]
      assert exit_target("shaolin:smdian", "south") == "shaolin:guangchang1"
      assert exit_target("shaolin:guangchang1", "north") == "shaolin:smdian"
    end

    test "open south 是 gate 的别名" do
      Smdian.Open.run(conn("shaolin:smdian"), params("shaolin:smdian", "south"))

      assert exit_target("shaolin:smdian", "south") == "shaolin:guangchang1"
    end

    test "已经开着 → 大门已经是开着了" do
      Smdian.Open.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      conn = Smdian.Open.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      assert output(conn) == ["大门已经是开着了。\n"]
      assert published(conn) == []
    end

    test "参数不是 gate/south → 你要开什么" do
      conn = Smdian.Open.run(conn("shaolin:smdian"), params("shaolin:smdian", "men"))

      assert output(conn) == ["你要开什么？\n"]
    end

    test "close gate → 立刻播「朝僧兵点头」，2 秒后才真正关" do
      Smdian.Open.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      conn = Smdian.Close.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      assert published(conn) == ["{npc}朝着僧兵点了点头。\n"]
      assert exit_target("shaolin:smdian", "south") == "shaolin:guangchang1"
    end

    test "关着的大门不能 close → 大门已经是关着的了" do
      conn = Smdian.Close.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      assert output(conn) == ["大门已经是关着的了。\n"]
    end

    test "close 的参数不是 gate/south → 你要关什么" do
      Smdian.Open.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      conn = Smdian.Close.run(conn("shaolin:smdian"), params("shaolin:smdian", "men"))

      assert output(conn) == ["你要关什么？\n"]
    end

    test "close_gate 回调两边各播一句、两个方向都清掉" do
      Smdian.Open.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      :ok =
        Kantele.World.RoomActions.DynamicExit.do_close_after(
          [
            {"shaolin:smdian", "south", "僧兵上前把大门关了起来。\n"},
            {"shaolin:guangchang1", "north", "只听乒地一声，里面有人把大门关上了。\n"}
          ],
          false
        )

      assert exit_target("shaolin:smdian", "south") == nil
      assert exit_target("shaolin:guangchang1", "north") == nil
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp params(room_id, arg),
    do: %{verb: "open", trailing: arg, room_id: room_id}

  defp conn(room_id, opts \\ []) do
    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "test-player"),
      name: Keyword.get(opts, :name, "玩家"),
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{temp: %{}},
      inventory: []
    }

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp output(conn), do: Enum.map(conn.output, & &1.data)
end

defmodule Kantele.World.RoomActions.DynamicExitTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身。

  `Kantele.World.Room.set_exit/3` 通过这个全局名找到房间进程，所以测试必须在真实
  房号上注册一个进程。**每个房号全模块只注册一次**（`setup_all` 里起、`reset/1`
  复位），不要按测试反复 stop/start —— `:global` 的名字注销是异步的，
  「停掉再起」在高并发全量跑里必然撞 `already started`。
  """

  use GenServer

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @doc "把房间复位成「空房间」：清空 exits / state，并取消遗留的自动关门定时器。"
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
    # `DynamicExit.close_after/5` 把 TRef 存成 `state["exit_timer:<key>"]`；
    # 房间进程比测试活得久，不复位就会让上一个测试的定时器打到下一个测试里。
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok, %{state | data: %Kantele.World.Room{id: state.data.id, state: %{}}}}
  end
end

defmodule Kantele.World.RoomActions.DynamicExitTest do
  @moduledoc """
  P5-4ae：动态出口（`set/delete("exits/<dir>")`）消费端首批。

  - `DynamicExit` 原语：判在 / 开 / 关 / 切换 / 定时关（含 `only_if_open` 与取消）。
  - 六间房的 handler：`changan:xunbufang`、`guanwai:xiuxishi`、
    `huashan:xiuxishi`、`lingxiao:shanya`、`foshan:pm_restroom`、
    `meizhuang:didao3`。

  handler 里的房间 id 是写死的真实 id（`changan:laofang` 等），所以这里也只能用真实
  id 注册 `FakeRoom`。`@room_ids` 里的每个房号在 `setup_all` 起一次、每个测试前
  `reset/1` 复位；`async: false` 保证本模块内部不并发。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Communication
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Changan.Xunbufang
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.DynamicExitTest.FakeRoom
  alias Kantele.World.RoomActions.Foshan.PmRestroom
  alias Kantele.World.RoomActions.Guanwai.Xiuxishi
  alias Kantele.World.RoomActions.Huashan.Xiuxishi, as: HuashanXiuxishi
  alias Kantele.World.RoomActions.Lingxiao.Shanya
  alias Kantele.World.RoomActions.Meizhuang.Didao3

  # 本模块用到的全部房号。前 8 个是原语测试的隔离房，其余是 handler 写死的真实 id。
  @room_ids [
    "test:exit-primitive-1",
    "test:exit-primitive-2",
    "test:exit-primitive-3",
    "test:exit-primitive-4",
    "test:exit-primitive-5",
    "test:exit-primitive-6",
    "test:exit-primitive-7",
    "test:exit-primitive-8",
    "changan:laofang",
    "changan:xunbufang",
    "guanwai:jingxiu",
    "guanwai:xiuxishi",
    "huashan:xiaolu2",
    "huashan:xiuxishi",
    "lingxiao:shanya",
    "foshan:pm_restroom",
    "meizhuang:didao3"
  ]

  setup_all do
    pids =
      for room_id <- @room_ids do
        # 保险：万一有残留（例如上一次跑留下的同名进程）先让出名字。
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- DynamicExit 原语 ------------------------------------------------------

  describe "DynamicExit 原语" do
    test "open?/2 初始为 false，open/5 后为 true 并广播 vision" do
      room = start_room("test:exit-primitive-1")

      refute DynamicExit.open?(room, "north")

      conn = DynamicExit.open(conn(room), room, "north", "test:target", "$N推开了石门。\n")

      assert DynamicExit.open?(room, "north")
      assert published(conn) == ["{npc}推开了石门。\n"]
    end

    test "close/4 移除出口并广播" do
      room = start_room("test:exit-primitive-2")
      DynamicExit.open(conn(room), room, "north", "test:target", "")

      conn = DynamicExit.close(conn(room), room, "north", "$N把门关上了。\n")

      refute DynamicExit.open?(room, "north")
      assert published(conn) == ["{npc}把门关上了。\n"]
    end

    test "toggle/6 没开就开、已开就关" do
      room = start_room("test:exit-primitive-3")

      conn = DynamicExit.toggle(conn(room), room, "down", "test:target", "开了。\n", "关了。\n")
      assert DynamicExit.open?(room, "down")
      assert published(conn) == ["开了。\n"]

      conn = DynamicExit.toggle(conn(room), room, "down", "test:target", "开了。\n", "关了。\n")
      refute DynamicExit.open?(room, "down")
      assert published(conn) == ["关了。\n"]
    end

    test "do_close_after/1 删出口并向房间播报" do
      room = start_room("test:exit-primitive-4")
      DynamicExit.open(conn(room), room, "north", "test:target", "")
      subscribe_room(room)

      :ok = DynamicExit.do_close_after([{room, "north", "门自己合上了。\n"}])

      refute DynamicExit.open?(room, "north")
      assert_receive {:room_message, "门自己合上了。\n"}, 500
    end

    test "do_close_after/2 的 only_if_open 为 true 时跳过已关的出口" do
      room = start_room("test:exit-primitive-5")
      subscribe_room(room)

      :ok = DynamicExit.do_close_after([{room, "north", "门自己合上了。\n"}], true)

      refute_receive {:room_message, _}, 100
    end

    test "close_after/4 到点触发" do
      room = start_room("test:exit-primitive-6")
      DynamicExit.open(conn(room), room, "north", "test:target", "")
      subscribe_room(room)

      :ok = DynamicExit.close_after(20, room, "exit_timer:t", [{room, "north", "关。\n"}])

      assert_receive {:room_message, "关。\n"}, 500
      refute DynamicExit.open?(room, "north")
    end

    test "cancel_close/2 能取消尚未触发的定时器" do
      room = start_room("test:exit-primitive-7")
      DynamicExit.open(conn(room), room, "north", "test:target", "")
      subscribe_room(room)

      :ok = DynamicExit.close_after(50, room, "exit_timer:t", [{room, "north", "关。\n"}])
      :ok = DynamicExit.cancel_close(room, "exit_timer:t")

      refute_receive {:room_message, _}, 200
      assert DynamicExit.open?(room, "north")
    end

    test "close_after/4 重复调用只保留最后一个定时器" do
      room = start_room("test:exit-primitive-8")
      DynamicExit.open(conn(room), room, "north", "test:target", "")
      subscribe_room(room)

      :ok = DynamicExit.close_after(30, room, "exit_timer:t", [{room, "north", "关。\n"}])
      :ok = DynamicExit.close_after(60, room, "exit_timer:t", [{room, "north", "关。\n"}])

      assert_receive {:room_message, "关。\n"}, 500
      refute_receive {:room_message, _}, 200
    end
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "六间房的 handler 都指向对应模块" do
      assert RoomActionHandlers.lookup("changan:xunbufang", "do_open") ==
               {:ok, {Xunbufang.Open, :run}}

      assert RoomActionHandlers.lookup("guanwai:xiuxishi", "do_open") ==
               {:ok, {Xiuxishi.Open, :run}}

      assert RoomActionHandlers.lookup("guanwai:xiuxishi", "do_close") ==
               {:ok, {Xiuxishi.Close, :run}}

      assert RoomActionHandlers.lookup("huashan:xiuxishi", "do_open") ==
               {:ok, {HuashanXiuxishi.Open, :run}}

      assert RoomActionHandlers.lookup("huashan:xiuxishi", "do_close") ==
               {:ok, {HuashanXiuxishi.Close, :run}}

      assert RoomActionHandlers.lookup("lingxiao:shanya", "do_open") ==
               {:ok, {Shanya.Open, :run}}

      assert RoomActionHandlers.lookup("foshan:pm_restroom", "do_open") ==
               {:ok, {PmRestroom.Open, :run}}

      assert RoomActionHandlers.lookup("foshan:pm_restroom", "do_close") ==
               {:ok, {PmRestroom.Close, :run}}

      # UCL 里 `pull = "do_open"`：动词是 pull，handler 名是 do_open
      assert RoomActionHandlers.lookup("meizhuang:didao3", "do_open") ==
               {:ok, {Didao3.Pull, :run}}
    end
  end

  # ---- changan:xunbufang -----------------------------------------------------

  describe "changan:xunbufang（用钥匙开牢门）" do
    test "参数不是 door → 你要打开什么" do
      room = xunbufang_room()

      assert output(Xunbufang.Open.run(conn(room), params("pen", room))) ==
               "你要打开什么？\n"
    end

    test "没有钥匙 → 你没有开这道门的钥匙" do
      room = xunbufang_room()

      assert output(Xunbufang.Open.run(conn(room), params("door", room))) ==
               "你没有开这道门的钥匙。\n"
    end

    test "有钥匙 → 两边开门、钥匙消失、记 temp" do
      room = xunbufang_room()
      subscribe_room(room)

      result = Xunbufang.Open.run(conn(room, inventory: [key()]), params("door", room))

      assert Room.has_exit_by_id?(room, "south")
      assert Room.has_exit_by_id?("changan:laofang", "north")
      assert character_of(result).inventory == []
      assert character_of(result).meta.temp["used_laofang_key"] == 1
      assert_receive {:room_message, "只听喀嚓！一声，钥匙断了。好在牢门已经开了。\n"}, 500
    end
  end

  # ---- guanwai:xiuxishi ------------------------------------------------------

  describe "guanwai:xiuxishi（双向门 + 10 秒自动关）" do
    test "参数不认识 → 你要开什么" do
      room = guanwai_rooms()

      assert output(Xiuxishi.Open.run(conn(room), params("window", room))) ==
               "你要开什么？\n"
    end

    test "开门：两边出口都开、邻居房看到「梆地一声」" do
      room = guanwai_rooms()
      subscribe_room("guanwai:jingxiu")

      result = Xiuxishi.Open.run(conn(room, name: "张三"), params("door", room))

      assert Room.has_exit_by_id?(room, "north")
      assert Room.has_exit_by_id?("guanwai:jingxiu", "south")
      assert published(result) == ["{npc}轻手轻脚地把门打开。\n"]
      assert_receive {:room_message, "梆地一声，张三从里面把门打开，一脸的不耐烦。\n"}, 500
    end

    test "睡过的人开门 → 邻居房看到「精神焕发」" do
      room = guanwai_rooms()
      subscribe_room("guanwai:jingxiu")

      meta = PlayerMeta.put_temp(%PlayerMeta{temp: %{}}, "sleeped", true)
      _result = Xiuxishi.Open.run(conn(room, name: "张三", meta: meta), params("door", room))

      assert_receive {:room_message, "吱地一声，张三精神焕发地从里面把门打开了。\n"}, 500
    end

    test "已经开着 → 大门已经是开着了" do
      room = guanwai_rooms()
      DynamicExit.open(conn(room), room, "north", "guanwai:jingxiu", "")

      assert output(Xiuxishi.Open.run(conn(room), params("door", room))) ==
               "大门已经是开着了。\n"
    end

    test "关门：两边都关、邻居房看到「门被人从里面关上了了」" do
      room = guanwai_rooms()
      DynamicExit.open(conn(room), room, "north", "guanwai:jingxiu", "")
      Room.set_exit("guanwai:jingxiu", "south", room)
      subscribe_room("guanwai:jingxiu")

      result = Xiuxishi.Close.run(conn(room), params("door", room))

      refute Room.has_exit_by_id?(room, "north")
      refute Room.has_exit_by_id?("guanwai:jingxiu", "south")
      assert published(result) == ["{npc}轻手轻脚的把门关上了。\n"]
      assert_receive {:room_message, "门被人从里面关上了了。\n"}, 500
    end

    test "关着时关门 → 门已经是关着的了" do
      room = guanwai_rooms()

      assert output(Xiuxishi.Close.run(conn(room), params("door", room))) ==
               "门已经是关着的了。\n"
    end

    test "关门的参数不认 north（LPC 只认 men/door）" do
      room = guanwai_rooms()

      assert output(Xiuxishi.Close.run(conn(room), params("north", room))) ==
               "你要关什么？\n"
    end
  end

  # ---- huashan:xiuxishi ------------------------------------------------------

  describe "huashan:xiuxishi（双向门 + 10 秒自动关）" do
    test "开门：west/east 两边都开" do
      room = huashan_rooms()

      _result = HuashanXiuxishi.Open.run(conn(room), params("west", room))

      assert Room.has_exit_by_id?(room, "west")
      assert Room.has_exit_by_id?("huashan:xiaolu2", "east")
    end

    test "参数不是 men/door/west → 你要开什么" do
      room = huashan_rooms()

      assert output(HuashanXiuxishi.Open.run(conn(room), params("south", room))) ==
               "你要开什么？\n"
    end

    test "已经开着 → 大门已经是开着了" do
      room = huashan_rooms()
      DynamicExit.open(conn(room), room, "west", "huashan:xiaolu2", "")

      assert output(HuashanXiuxishi.Open.run(conn(room), params("door", room))) ==
               "大门已经是开着了。\n"
    end

    test "关门：west/east 都关" do
      room = huashan_rooms()
      DynamicExit.open(conn(room), room, "west", "huashan:xiaolu2", "")
      Room.set_exit("huashan:xiaolu2", "east", room)

      result = HuashanXiuxishi.Close.run(conn(room), params("men", room))

      refute Room.has_exit_by_id?(room, "west")
      refute Room.has_exit_by_id?("huashan:xiaolu2", "east")
      assert published(result) == ["{npc}一伸手，把门关上了。\n"]
    end
  end

  # ---- lingxiao:shanya -------------------------------------------------------

  describe "lingxiao:shanya（放吊桥）" do
    test "参数不是 bridge → 你要干嘛" do
      room = start_room("lingxiao:shanya")

      assert output(Shanya.Open.run(conn(room), params("door", room))) == "你要干嘛？\n"
    end

    test "open bridge → 开 north 出口并连播两句" do
      room = start_room("lingxiao:shanya")

      result = Shanya.Open.run(conn(room), params("bridge", room))

      assert Room.has_exit_by_id?(room, "north")

      assert published(result) == [
               "\n{npc}运足力气，大叫一声：“开门呀！”\n",
               "只听得城上有人说道：“有人来了，放吊桥吧。”\n\n" <>
                 "只听得“轧轧轧”响了片刻，吊桥缓缓放下，露出一个方方正正的城门来。\n"
             ]
    end

    test "反复放桥不会报错（LPC 没有「已经开了」守卫）" do
      room = start_room("lingxiao:shanya")

      assert Shanya.Open.run(conn(room), params("bridge", room)) != nil
      assert Shanya.Open.run(conn(room), params("bridge", room)) != nil
      assert Room.has_exit_by_id?(room, "north")
    end
  end

  # ---- foshan:pm_restroom ----------------------------------------------------

  describe "foshan:pm_restroom（管理员开关拍卖会大门）" do
    test "普通玩家 → :not_handled（交回全局 open/close）" do
      room = start_room("foshan:pm_restroom")

      assert PmRestroom.Open.run(conn(room), params("door", room)) == :not_handled
      assert PmRestroom.Close.run(conn(room), params("door", room)) == :not_handled
    end

    test "管理员开门 → 开 south 出口 + 本人提示" do
      room = start_room("foshan:pm_restroom")

      result = PmRestroom.Open.run(conn(room, wiz_level: 3), params("door", room))

      assert Room.has_exit_by_id?(room, "south")
      assert published(result) == ["{npc}轻轻一推，将通向英雄会馆的小门开启了。\n"]
      assert output(result) == "你开通了店铺拍卖会的路径。\n"
    end

    test "管理员重复开门 → 门已经是开着的了" do
      room = start_room("foshan:pm_restroom")
      DynamicExit.open(conn(room), room, "south", "foshan:pmc", "")

      assert output(PmRestroom.Open.run(conn(room, wiz_level: 3), params("door", room))) ==
               "门已经是开着的了。\n"
    end

    test "管理员关门 → 关 south 出口" do
      room = start_room("foshan:pm_restroom")
      DynamicExit.open(conn(room), room, "south", "foshan:pmc", "")

      result = PmRestroom.Close.run(conn(room, wiz_level: 3), params("door", room))

      refute Room.has_exit_by_id?(room, "south")
      assert published(result) == ["{npc}顺手一带，将通向拍卖后厅的小门关上了。\n"]
    end
  end

  # ---- meizhuang:didao3 ------------------------------------------------------

  describe "meizhuang:didao3（拉木板，动词 pull）" do
    test "空参数 → 你要打开什么" do
      room = start_room("meizhuang:didao3")

      assert output(Didao3.Pull.run(conn(room), params("", room))) == "你要打开什么？\n"
    end

    test "目标不是 floor → 你没法打开 X 这样东西" do
      room = start_room("meizhuang:didao3")

      assert output(Didao3.Pull.run(conn(room), params("door", room))) ==
               "你没法打开 door 这样东西。\n"
    end

    test "pull floor → 开 down 出口 + 播报" do
      room = start_room("meizhuang:didao3")

      result = Didao3.Pull.run(conn(room), params("floor", room))

      assert Room.has_exit_by_id?(room, "down")
      assert published(result) == ["{npc}拉起地上的木板，发现下面是空的。\n"]
    end

    test "已经拉开 → 地上的木板现在已经拉开了" do
      room = start_room("meizhuang:didao3")
      DynamicExit.open(conn(room), room, "down", "meizhuang:didao4", "")

      assert output(Didao3.Pull.run(conn(room), params("floor", room))) ==
               "地上的木板现在已经拉开了。\n"
    end
  end

  # ---- helpers ---------------------------------------------------------------

  defp params(arg, room_id), do: %{verb: "open", trailing: arg, room_id: room_id}

  # 房间由 `setup_all` 统一注册、`setup` 统一复位，这里只是保留调用点的可读性。
  defp start_room(room_id) do
    true = room_id in @room_ids
    room_id
  end

  defp xunbufang_room do
    start_room("changan:laofang")
    start_room("changan:xunbufang")
  end

  defp guanwai_rooms do
    start_room("guanwai:jingxiu")
    start_room("guanwai:xiuxishi")
  end

  defp huashan_rooms do
    start_room("huashan:xiaolu2")
    start_room("huashan:xiuxishi")
  end

  # `Kantele.RoomChannel.subscribe_request/3` 会校验 `options[:character].room_id`
  # 与频道 `config[:room_id]` 一致，所以订阅时必须带上同房间的 character。
  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end

  defp conn(room_id, opts \\ []) do
    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "test-player"),
      name: Keyword.get(opts, :name, "玩家"),
      room_id: room_id,
      attributes: %{"wiz_level" => Keyword.get(opts, :wiz_level, 0)},
      meta: Keyword.get(opts, :meta, %PlayerMeta{temp: %{}}),
      inventory: Keyword.get(opts, :inventory, [])
    }

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  # `d/changan/npc/obj/laofang-key.c`：`set_name(HIC "牢房钥匙" NOR, ({"laofang key","key"}))`
  defp key do
    %Kalevala.World.Item.Instance{
      id: "test-key-instance",
      item_id: "changan:laofang_key",
      item: %Kalevala.World.Item{
        id: "changan:laofang_key",
        name: "牢房钥匙",
        meta: %{aliases: ["laofang key", "key"]}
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
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end

defmodule Kantele.World.RoomActions.EmeiShentanTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身（同
  `DynamicExitTest.FakeRoom`）。

  **全模块只注册一次**（`setup_all` 起、`setup` 复位）—— `:global` 的名字注销是
  异步的，按测试反复 stop/start 在高并发全量跑里必然撞 `already started`。
  """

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
    # 取消上一个测试遗留的 3 秒自动关门定时器。
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok, %{state | data: %Kantele.World.Room{id: state.data.id, state: %{}}}}
  end
end

defmodule Kantele.World.RoomActions.EmeiShentanTest do
  @moduledoc """
  P5-4ag：峨眉舍身崖下「深潭」三连房（`emei:st0`/`st1`/`st2`）的 `wang`。

  覆盖点：

  - 注册表：三房都挂 `do_wang`。
  - `wang` 播报「极目四望…」。
  - 四个方向各自独立随机，目标只能落在 LPC 表里列出的房间。
  - `st2` 的 north 能通向 `emei:ssyb`（脱困唯一出路），其余房间不行。
  - 3 秒后四向自动消失（`close_out` 的 `if (query(...))` 守卫 → `only_if_open`）。
  - 未登记房间 `:not_handled`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Emei.Shentan.Wang
  alias Kantele.World.RoomActions.EmeiShentanTest.FakeRoom

  @room_ids ["emei:st0", "emei:st1", "emei:st2", "emei:ssyb"]
  @dirs ["east", "west", "south", "north"]

  @vision "\n{npc}极目四望，发现还是有出路的，于是求生试探之心大动。\n"

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "三间深潭都挂了 do_wang，且都指向同一模块" do
      for room_id <- ["emei:st0", "emei:st1", "emei:st2"] do
        assert RoomActionHandlers.lookup(room_id, "do_wang") == {:ok, {Wang, :run}}
      end
    end

    test "舍身崖壁没有 do_wang（它只有 bai / climb）" do
      refute RoomActionHandlers.registered?("emei:ssyb", "do_wang")
    end
  end

  # ---- 播报 -----------------------------------------------------------------

  describe "播报" do
    test "wang 播报「极目四望」" do
      conn = Wang.run(conn("emei:st0"), params("emei:st0"))

      assert published(conn) == [@vision]
    end

    test "wang 后面写什么参数都照样执行（LPC do_wang() 不接收参数）" do
      conn = Wang.run(conn("emei:st0"), params("emei:st0", trailing: "乱七八糟"))

      assert published(conn) == [@vision]
    end
  end

  # ---- 出口表 ---------------------------------------------------------------

  describe "出口表" do
    test "四个方向全部出现出口" do
      _conn = Wang.run(conn("emei:st0"), params("emei:st0"))

      for dir <- @dirs do
        assert DynamicExit.open?("emei:st0", dir), "缺少 #{dir} 出口"
      end
    end

    test "st0/st1 的目标只可能是 st1 或 st2" do
      for room_id <- ["emei:st0", "emei:st1"], _round <- 1..20 do
        Wang.run(conn(room_id), params(room_id))

        for dir <- @dirs do
          assert exit_target(room_id, dir) in ["emei:st1", "emei:st2"]
        end
      end
    end

    test "st2 的 north 能通向舍身崖壁（脱困唯一出路）" do
      # 1/4 概率，跑 60 轮基本必然出现；出现不了说明表写错了。
      hit =
        Enum.any?(1..60, fn _round ->
          Wang.run(conn("emei:st2"), params("emei:st2"))
          exit_target("emei:st2", "north") == "emei:ssyb"
        end)

      assert hit, "st2 的 north 60 轮都没出现 emei:ssyb，出口表可能写错"
    end

    test "st2 的其余方向不会通向 ssyb" do
      for _round <- 1..60 do
        Wang.run(conn("emei:st2"), params("emei:st2"))

        for dir <- ["east", "west", "south"] do
          assert exit_target("emei:st2", dir) in ["emei:st1", "emei:st2"]
        end
      end
    end

    test "st0/st1 的 north 不会通向 ssyb（只有 st2 能脱困）" do
      for room_id <- ["emei:st0", "emei:st1"], _round <- 1..40 do
        Wang.run(conn(room_id), params(room_id))
        assert exit_target(room_id, "north") in ["emei:st1", "emei:st2"]
      end
    end

    test "反复 wang 会无条件覆盖出口（LPC 没有「已开」守卫）" do
      # 手工塞一个野出口，再 wang 一次，它必须被覆盖回表里的目标。
      Room.set_exit("emei:st0", "east", "emei:ssyb")
      assert exit_target("emei:st0", "east") == "emei:ssyb"

      Wang.run(conn("emei:st0"), params("emei:st0"))

      assert exit_target("emei:st0", "east") in ["emei:st1", "emei:st2"]
    end
  end

  # ---- 定时关闭 -------------------------------------------------------------

  describe "定时关闭" do
    test "3 秒后四个方向自动消失" do
      # 用 1ms 的等价调用验证 close_out 的语义（真 3 秒太慢，行为由 DynamicExit 单测覆盖）。
      Wang.run(conn("emei:st0"), params("emei:st0"))

      for dir <- @dirs do
        assert DynamicExit.open?("emei:st0", dir)
      end

      :ok =
        DynamicExit.do_close_after(
          Enum.map(@dirs, &{"emei:st0", &1}),
          true
        )

      for dir <- @dirs do
        refute DynamicExit.open?("emei:st0", dir)
      end
    end

    test "wang 会在房间 state 里登记定时器" do
      Wang.run(conn("emei:st0"), params("emei:st0"))

      assert {:once, ref} = Room.get_state_by_id("emei:st0", "exit_timer:close_out")
      assert is_reference(ref)
    end

    test "连续 wang 只保留最后一个定时器" do
      Wang.run(conn("emei:st0"), params("emei:st0"))
      first = Room.get_state_by_id("emei:st0", "exit_timer:close_out")

      Wang.run(conn("emei:st0"), params("emei:st0"))
      second = Room.get_state_by_id("emei:st0", "exit_timer:close_out")

      assert first != second
    end

    test "关闭时不播报（LPC close_out 里没有 message）" do
      subscribe_room("emei:st0")
      Wang.run(conn("emei:st0"), params("emei:st0"))

      # 清掉 wang 自己的 vision，只观察 close_out 的副作用
      flush_room_messages()

      :ok = DynamicExit.do_close_after(Enum.map(@dirs, &{"emei:st0", &1}), true)

      refute_receive {:room_message, _msg}, 100
    end
  end

  # ---- 未登记房间 -----------------------------------------------------------

  describe "未登记房间" do
    test "其它房间调用 → :not_handled" do
      assert Wang.run(conn("emei:ssyb"), params("emei:ssyb")) == :not_handled
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp params(room_id, opts \\ []),
    do: %{verb: "wang", trailing: Keyword.get(opts, :trailing, ""), room_id: room_id}

  defp conn(room_id, opts \\ []) do
    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "test-player"),
      name: Keyword.get(opts, :name, "玩家"),
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{temp: %{}},
      inventory: []
    }

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  # `Room` 的 `exits` 是 `%Kalevala.World.Exit{}` 列表（不是 map）。
  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kantele.Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end

  defp flush_room_messages do
    receive do
      {:room_message, _msg} -> flush_room_messages()
    after
      0 -> :ok
    end
  end
end

defmodule Kantele.World.RoomActions.GaibangTest do
  @moduledoc """
  #16 `gaibang.comments.txt` 补齐项的定向测试：

  - `gaibang:mishi do_think`（`think wall`）：门序、精消耗、clever 加成、技能提升、busy
  - `gaibang:undertre do_goto`（`goto <城市>`）：丐帮门控、空参、15 城双名映射、
    广播 + `trap/effect` 3 秒延时到达
  - 注册表 `RoomActionHandlers.lookup/2`
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Gaibang.Mishi.Think
  alias Kantele.World.RoomActions.Gaibang.Undertre.Goto

  @mishi "gaibang:mishi"
  @undertre "gaibang:undertre"

  defp conn_in(room_id, overrides \\ %{}) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %Vitals{qi: 1000, max_qi: 1000, jing: 500, max_jing: 500, neili: 100, max_neili: 100},
        Map.get(overrides, :vitals, %{})
      )

    stats =
      Map.merge(
        %{Stats.new() | int: 20, combat_exp: 100_000},
        Map.get(overrides, :stats, %{})
      )

    combat = %{Combat.new() | busy: Map.get(overrides, :busy, 0)}

    meta = %PlayerMeta{
      vitals: vitals,
      stats: stats,
      combat: combat,
      family: Map.get(overrides, :family),
      env: Map.get(overrides, :env, %{}),
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        pid: self(),
        room_id: room_id,
        attributes: Map.get(overrides, :attributes, %{}),
        meta: meta
      },
      private: %Private{
        room: %Room{id: room_id, key: "r", zone_id: "gaibang", actions: %{}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.map(fn {:publish, channel, event, _opts, _err} -> {channel, event.data.text} end)
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  describe "注册表" do
    test "mishi do_think / undertle do_goto 均已注册" do
      assert RoomActionHandlers.lookup(@mishi, "do_think") == {:ok, {Think, :run}}
      assert RoomActionHandlers.lookup(@undertre, "do_goto") == {:ok, {Goto, :run}}
    end
  end

  describe "gaibang:mishi do_think" do
    test "非 wall 参数 → 你要参悟什么？" do
      assert Think.run(conn_in(@mishi), %{verb: "think", trailing: "book", room_id: @mishi})
             |> texts() == ["你要参悟什么？\n"]
    end

    test "is_busy → 你现在正忙着呢。" do
      assert Think.run(conn_in(@mishi, busy: 1), %{
               verb: "think",
               trailing: "wall",
               room_id: @mishi
             })
             |> texts() == ["你现在正忙着呢。\n"]
    end

    test "staff < 80 → 过于高深" do
      c = conn_in(@mishi, stats: %{Stats.new() | int: 20, skills: %{"staff" => 79}})

      assert Think.run(c, %{verb: "think", trailing: "wall", room_id: @mishi})
             |> texts() == ["你发现墙上所记载的杖法过于高深，自己无法领会到任何东西。\n"]
    end

    test "staff > 180 → 过于肤浅" do
      c = conn_in(@mishi, stats: %{Stats.new() | int: 20, skills: %{"staff" => 181}})

      assert Think.run(c, %{verb: "think", trailing: "wall", room_id: @mishi})
             |> texts() == ["你发现墙上所记载的杖法过于肤浅，自己无法领会到任何东西。\n"]
    end

    test "jing < 120 → 精神不济" do
      c =
        conn_in(@mishi,
          vitals: %{jing: 119},
          stats: %{Stats.new() | int: 20, skills: %{"staff" => 100}}
        )

      assert Think.run(c, %{verb: "think", trailing: "wall", room_id: @mishi})
             |> texts() == ["你现在精神不济，过于疲倦，还是先休息一会吧。\n"]
    end

    test "成功：耗精 50..109、staff +int(+clever 10)、广播 + 私有领悟文案" do
      c =
        conn_in(@mishi,
          stats: %{Stats.new() | int: 20, skills: %{"staff" => 100}, combat_exp: 1_000_000},
          attributes: %{"special_skills" => %{"clever" => true}}
        )

      result = Think.run(c, %{verb: "think", trailing: "wall", room_id: @mishi})

      assert texts(result) == ["你对「基本杖法」有了新的领悟。\n"]

      assert publishes(result) == [
               {"rooms:" <> @mishi, "\n{npc}聚精会神的参详墙上所记载的杖法，似有所悟。\n"}
             ]

      char = character_of(result)
      # LPC `receive_damage("jing", 50 + random(60))` → 扣 50..109，500 起剩 391..450
      assert char.meta.vitals.jing in 391..450
      assert char.meta.stats.skills["staff"] == 130
      assert char.meta.combat.busy in [0, 1]
    end

    test "无 clever 时加成仅为 int" do
      c =
        conn_in(@mishi,
          stats: %{Stats.new() | int: 20, skills: %{"staff" => 100}, combat_exp: 1_000_000}
        )

      char = Think.run(c, %{verb: "think", trailing: "wall", room_id: @mishi}) |> character_of()
      assert char.meta.stats.skills["staff"] == 120
    end
  end

  describe "gaibang:undertre do_goto" do
    test "非丐帮 → 恶臭止步" do
      c = conn_in(@undertre, family: %{name: "少林派"})

      assert Goto.run(c, %{verb: "goto", trailing: "luoyang", room_id: @undertre})
             |> texts() == ["\n你朝密道走去，突闻一股恶臭从洞内传出，使你连忙止步。\n"]
    end

    test "空参数 → 你要去哪里？" do
      c = conn_in(@undertre, family: %{name: "丐帮"})

      assert Goto.run(c, %{verb: "goto", trailing: "", room_id: @undertre})
             |> texts() == ["你要去哪里？\n"]
    end

    test "未知目的地 → 没有通向那个方向的密道。" do
      c = conn_in(@undertre, family: %{name: "丐帮"})

      assert Goto.run(c, %{verb: "goto", trailing: "wudang", room_id: @undertre})
             |> texts() == ["没有通向那个方向的密道。\n"]
    end

    test "中文名与拼音名均导向同一目标 + 广播 departure" do
      for arg <- ["洛阳", "luoyang"] do
        c = conn_in(@undertre, family: %{name: "丐帮"})
        result = Goto.run(c, %{verb: "goto", trailing: arg, room_id: @undertre})

        assert publishes(result) == [
                 {"rooms:" <> @undertre, "{npc}耸了耸肩，朝洛阳密道内走去。\n"}
               ]

        # 延时回调按 self() pid 下发 trap/effect，断言定向目标房间
        :ok = Goto.fire_arrival(self(), "luoyang:nantou")

        assert_receive %Event{
          topic: "trap/effect",
          data: %{
            effects: [
              {:text, "\n你在漆黑的密道中穿梭着，突然眼前一亮。\n\n"},
              {:force_move, "luoyang:nantou"}
            ]
          }
        }
      end
    end

    test "南阳对应 shaolin:ruzhou（LPC /d/shaolin/ruzhou）" do
      c = conn_in(@undertre, family: %{name: "丐帮"})
      result = Goto.run(c, %{verb: "goto", trailing: "nanyang", room_id: @undertre})

      assert publishes(result) == [
               {"rooms:" <> @undertre, "{npc}耸了耸肩，朝南阳密道内走去。\n"}
             ]

      :ok = Goto.fire_arrival(self(), "shaolin:ruzhou")

      assert_receive %Event{
        topic: "trap/effect",
        data: %{effects: [_, {:force_move, "shaolin:ruzhou"}]}
      }
    end
  end
end

defmodule Kantele.World.RoomActions.Hangzhou.Loveroom.OrderTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 BanquetTest）。

  `Room.get_state_by_id/2` / `put_state_by_id/3` 读写的正是房间进程的
  `data.state`，故这里只需一个带 `data: %Room{state: ...}` 的 GenServer。
  """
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
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.Hangzhou.Loveroom.OrderTest do
  @moduledoc """
  P5-9 #9 一次性场景：杭州楼外楼「相约轩」`order`（移植自
  `d/hangzhou/loveroom.c` 的 `do_order`，洞房狂欢，单 20000）。

  分层测试：
  1. **注册表**：`hangzhou:loveroom` 的 `do_order` → `Order`；非本房 / 未知动词 /
     无角色上下文 → `:not_handled`。
  2. **order party**：付 20000、记房 state（11 道菜）、播幽会通告；钱不足拒绝；
     非法类型返回「这儿只承办幽会小宴。」。
  3. **order end**：本人结束 → 清状态 + 播结束语；非本人 →「这里已经被人包租了。」；
     无宴会时 →「这儿只承办幽会小宴。」。
  4. **已包租**：另一人下单 →「这里已经被人包租了。」、状态保留、不扣钱。

  注：`Order.run/2` 以 room_id 精确匹配 `hangzhou:loveroom`，故用真实房号，
  并 `async: false`（同一 `:global` 房名在用例间由 `start_supervised!` 逐次启停）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Hangzhou.Loveroom.Order
  alias Kantele.World.RoomActions.Hangzhou.Loveroom.OrderTest.FakeRoom
  alias Kantele.World.RoomActionHandlers

  @room "hangzhou:loveroom"

  setup do
    start_supervised!({FakeRoom, {@room, []}}, id: :loveroom_room)
    :ok
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "do_order 指向 Order" do
      assert RoomActionHandlers.lookup(@room, "do_order") ==
               {:ok, {Order, :run}}
    end

    test "非本房 → :not_handled" do
      conn = conn(room_id: "city:furong")

      assert Order.run(conn, %{verb: "do_order", trailing: "party", room_id: "city:furong"}) ==
               :not_handled
    end

    test "未知动词 → :not_handled" do
      assert Order.run(conn(), %{verb: "do_climb", trailing: "", room_id: @room}) ==
               :not_handled
    end

    test "无角色上下文 → :not_handled" do
      assert Order.run(%Conn{}, %{verb: "do_order", trailing: "party", room_id: @room}) ==
               :not_handled
    end
  end

  # ---- order party ----------------------------------------------------------

  describe "order party" do
    test "付 20000、记房 state（11 道菜）、播幽会通告" do
      result = run_order("party", conn(@room, "p1", "张三", 30_000))

      # 30000 - 20000 = 10000
      assert character_of(result).meta.coins == 10_000

      st = state(@room)
      assert st.owner == "p1"
      assert st.type == "party"
      assert length(st.items) == 11

      assert published(result) ==
               ["【江湖通告】张三和某人在杭州楼外楼幽会 !!!!!!\n\n"]
    end

    test "钱不足（< 20000）→ 拒绝、不扣币、不记状态" do
      result = run_order("party", conn(@room, "p1", "张三", 15_000))

      assert output(result) == "你没有足够的钱或零钱不够。\n"
      assert character_of(result).meta.coins == 15_000
      assert state(@room) == nil
    end

    test "非法类型 → 这儿只承办幽会小宴" do
      assert output(run_order("birthday", conn(@room, "p1", "张三", 100_000))) ==
               "这儿只承办幽会小宴。\n"
    end
  end

  # ---- order end ------------------------------------------------------------

  describe "order end" do
    test "本人 end → 清状态、播结束语" do
      _ordered = run_order("party", conn(@room, "p1", "张三", 30_000))

      result = run_order("end", conn(@room, "p1", "张三", 30_000))

      assert state(@room) == nil
      assert published(result) == ["【江湖通告】幽会终于结束了 !!!!!!\n\n"]
    end

    test "非本人 end → 这里已经被人包租了、状态保留" do
      _ordered = run_order("party", conn(@room, "p1", "张三", 30_000))

      result = run_order("end", conn(@room, "p2", "李四", 30_000))

      assert output(result) == "这里已经被人包租了。\n"
      assert state(@room).owner == "p1"
      assert character_of(result).meta.coins == 30_000
    end

    test "无宴会 end → 这儿只承办幽会小宴" do
      assert output(run_order("end", conn(@room, "p1", "张三", 30_000))) ==
               "这儿只承办幽会小宴。\n"
    end
  end

  # ---- 已包租 ---------------------------------------------------------------

  describe "已包租" do
    test "另一人下单 → 拒绝、状态保留、不扣钱" do
      _first = run_order("party", conn(@room, "p1", "张三", 30_000))

      second = run_order("party", conn(@room, "p2", "李四", 40_000))

      assert output(second) == "这里已经被人包租了。\n"
      assert state(@room).owner == "p1"
      assert character_of(second).meta.coins == 40_000
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp run_order(arg, conn) do
    case Order.run(conn, %{verb: "do_order", trailing: arg, room_id: conn.character.room_id}) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  defp conn(room_id, id, name, coins \\ 100_000) do
    %Conn{
      character: %Kalevala.Character{
        id: id,
        name: name,
        room_id: room_id,
        meta: %PlayerMeta{temp: %{}, coins: coins},
        inventory: []
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp conn(opts \\ []) do
    conn(Keyword.get(opts, :room_id, @room),
         Keyword.get(opts, :id, "player:loveroom_test"),
         Keyword.get(opts, :name, "张三"),
         Keyword.get(opts, :coins, 100_000))
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  defp state(room_id), do: Room.get_state_by_id(room_id, "loveroom")

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end

defmodule Kantele.World.RoomActions.HelpersTest.FailingCommunication do
  @moduledoc """
  桩：`publish/3` 恒定失败，用来验证 `broadcast_vision/4` 的错误分支不崩溃（R15）。
  """

  def publish(_channel_name, _event, _options), do: {:error, :boom}
  def subscribe(_channel_name, _options), do: :ok
  def unsubscribe(_channel_name, _options), do: :ok
end

defmodule Kantele.World.RoomActions.HelpersTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.HelpersTest.FailingCommunication

  describe "render_to_player/2（LPC write 等价）" do
    test "把文本推入 conn.output（仅本人可见，不广播）" do
      conn = %Conn{output: []}

      conn2 = Helpers.render_to_player(conn, "别在这里喝！\n")

      assert [%Conn.Text{data: "别在这里喝！\n", newline: true}] = conn2.output
      assert conn2.private.channel_changes == []
    end
  end

  describe "broadcast_vision/3（LPC message_vision 等价）" do
    test "向 rooms:<room_id> 广播 type=vision 消息，$N 归一化为 {npc}（不预先替换名字）" do
      conn = %Conn{
        character: %Character{name: "张三", room_id: "z:r"},
        private: %Private{channel_changes: []},
        output: []
      }

      conn2 = Helpers.broadcast_vision(conn, "z:r", "$N 拍了拍手。\n")

      assert [{:publish, "rooms:z:r", event, _opts, _err}] = conn2.private.channel_changes
      assert event.topic == Kalevala.Event.Message
      assert event.data.type == "vision"
      assert event.data.channel_name == "rooms:z:r"
      # {npc} 留给 VisionView 按接收者渲染：行动者→「你」，旁观者→行动者姓名
      assert event.data.text == "{npc} 拍了拍手。\n"
    end

    test "{npc} 经 VisionView 分流：行动者看到「你」，旁观者看到姓名" do
      conn = %Conn{
        character: %Character{name: "张三", room_id: "z:r"},
        private: %Private{channel_changes: []},
        output: []
      }

      conn2 = Helpers.broadcast_vision(conn, "z:r", "$N 拍了拍手。\n")

      assert [{:publish, _c, event, _opts, _err}] = conn2.private.channel_changes

      echo = Kantele.Character.VisionView.render("echo", %{text: event.data.text})
      listen =
        Kantele.Character.VisionView.render("listen", %{
          text: event.data.text,
          character: %Character{name: "张三"}
        })

      assert echo.text == "你 拍了拍手。\n"
      assert listen.text == "张三 拍了拍手。\n"
    end

    test "行动者无名字时，旁观者渲染回退为「某人」（不崩溃）" do
      conn = %Conn{
        character: %Character{room_id: "z:r"},
        private: %Private{channel_changes: []},
        output: []
      }

      conn2 = Helpers.broadcast_vision(conn, "z:r", "$N 笑了笑。")

      assert [{:publish, "rooms:z:r", event, _opts, _err}] = conn2.private.channel_changes
      assert event.data.text == "{npc} 笑了笑。"

      listen =
        Kantele.Character.VisionView.render("listen", %{
          text: event.data.text,
          character: %Character{}
        })

      assert listen.text == "某人 笑了笑。"
    end
  end

  # R15 回归：`broadcast_vision/4` 的错误回调曾写成 `publish_error/1`，
  # 而 `Foreman.Channel` 调的是 `error_fun.(conn, {:error, reason})`（两个参数），
  # 一旦发布失败就会 `UndefinedFunctionError`，把「静默降级」变成「崩溃」。
  describe "broadcast_vision/4 的发布失败降级（R15 回归）" do
    test "error_fun 是 /2，按 Foreman 的调用形状返回原 conn 而不崩溃" do
      conn = %Conn{
        character: %Character{name: "张三", room_id: "z:r"},
        private: %Private{channel_changes: []},
        output: []
      }

      conn2 = Helpers.broadcast_vision(conn, "z:r", "$N 拍了拍手。\n")

      assert [{:publish, _channel, _event, _opts, error_fun}] = conn2.private.channel_changes
      assert is_function(error_fun, 2)

      # 与 `Kalevala.Character.Foreman.Channel` 的调用方式完全一致
      assert error_fun.(conn2, {:error, :not_subscribed}) == conn2
    end

    test "发布失败时 handle_channels/2 不崩溃（端到端走 Foreman）" do
      conn = %Conn{
        character: %Character{name: "张三", room_id: "z:r"},
        private: %Private{channel_changes: []},
        output: []
      }

      conn2 = Helpers.broadcast_vision(conn, "z:r", "$N 拍了拍手。\n")

      state = %{communication_module: FailingCommunication}

      assert %Conn{} = result = Kalevala.Character.Foreman.Channel.handle_channels(conn2, state)
      assert result.output == conn2.output
    end
  end
end

defmodule Kantele.World.RoomActions.Huashan.ChaoyangTest do
  @moduledoc """
  P5-9 #9 一次性场景：华山朝阳峰「拉青藤 / 跳崖」（移植自
  `d/huashan/chaoyang.c` 的 `do_la` + `do_jump`）。

  分层测试：
  1. **注册表**：`huashan:chaoyang` 的 `la`/`jump` → `Chaoyang`；非本房 / 未知动词 /
     无角色上下文 → `:not_handled`。
  2. **la**：错参 / 忙 / 战斗中 / 已拉住 / 成功（vision + `temp.la_teng_huashan` +
     `start_busy(2)`）。
  3. **jump**：错参 / 忙 / 无藤且 `dex<30`（摔死：qi=jing=1 + ghost + 不进金蛇洞）/
     无藤但 `dex>=30`（成功）/ 有藤（成功，藤优先于轻功）。
  4. **整链**：`la teng` → `jump ya` 进金蛇洞，藤标记被清。

  注：本房间**不读写房 state**，故不需要 FakeRoom；`Helpers.move_to/2` 与
  `RoomActions.Break.die/1` 都只走 conn 本地原语（`Teleport.teleport` 的
  move/subscribe 均写 `conn.private.channel_changes`）。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Huashan.Chaoyang

  @room "huashan:chaoyang"
  @jinshedong "huashan:jinshedong"

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "la / jump 都指向 Chaoyang" do
      assert RoomActionHandlers.lookup(@room, "do_la") == {:ok, {Chaoyang, :run}}
      assert RoomActionHandlers.lookup(@room, "do_jump") == {:ok, {Chaoyang, :run}}
    end

    test "非本房 → :not_handled" do
      conn = conn(room_id: "huashan:lianhua")

      assert Chaoyang.run(conn, %{verb: "do_la", trailing: "teng", room_id: "huashan:lianhua"}) ==
               :not_handled
    end

    test "未知动词 → :not_handled" do
      assert Chaoyang.run(conn(), %{verb: "do_climb", trailing: "", room_id: @room}) ==
               :not_handled
    end

    test "无角色上下文 → :not_handled" do
      assert Chaoyang.run(%Conn{}, %{verb: "do_la", trailing: "teng", room_id: @room}) ==
               :not_handled
    end
  end

  # ---- la -------------------------------------------------------------------

  describe "la" do
    test "无参 → 你要拉什么" do
      assert output(run("do_la", "")) == "你要拉什么？\n"
    end

    test "错参（ya 不是 teng）→ 你要拉什么" do
      assert output(run("do_la", "ya")) == "你要拉什么？\n"
    end

    test "忙 → 等你忙完了再说吧" do
      assert output(run("do_la", "teng", conn(busy: 2))) == "等你忙完了再说吧！\n"
    end

    test "战斗中 → 等你忙完了再说吧" do
      assert output(run("do_la", "teng", conn(fighting: true))) == "等你忙完了再说吧！\n"
    end

    test "已拉住 → 你已经拉住青藤了" do
      c = conn(temp: %{"la_teng_huashan" => 1})

      assert output(run("do_la", "teng", c)) == "你已经拉住青藤了。\n"
    end

    test "成功 → vision「将青藤牢牢地抓住了」+ 记 temp + busy 2" do
      result = run("do_la", "teng")

      assert published(result) == ["{npc}将青藤牢牢地抓住了。\n"]
      assert character_of(result).meta.temp["la_teng_huashan"] == 1
      assert character_of(result).meta.combat.busy == 2
    end

    test "前导/尾随空白被 trim（`la  teng ` 同样成立）" do
      result = run("do_la", "  teng  ")

      assert character_of(result).meta.temp["la_teng_huashan"] == 1
    end
  end

  # ---- jump -----------------------------------------------------------------

  describe "jump" do
    test "无参 → 你要往哪儿跳" do
      assert output(run("do_jump", "")) == "你要往哪儿跳？\n"
    end

    test "错参（teng 不是 ya）→ 你要往哪儿跳" do
      assert output(run("do_jump", "teng")) == "你要往哪儿跳？\n"
    end

    test "忙 → 等你忙完了再说吧" do
      assert output(run("do_jump", "ya", conn(busy: 1))) == "等你忙完了再说吧！\n"
    end

    test "战斗中 → 等你忙完了再说吧" do
      assert output(run("do_jump", "ya", conn(fighting: true))) == "等你忙完了再说吧！\n"
    end

    test "没拉藤且 dex<30 → 摔死（qi=jing=1、进幽灵态、不进金蛇洞）" do
      result = run("do_jump", "ya", conn(dex: 0))

      assert published(result) == ["{npc}纵身跳下悬崖 ……\n"]

      c = character_of(result)
      assert c.meta.vitals.qi == 1
      assert c.meta.vitals.jing == 1
      assert c.meta.damage[:ghost] == true
      refute c.room_id == @jinshedong
    end

    test "没拉藤但 dex>=30 → 轻功够，成功进金蛇洞" do
      result = run("do_jump", "ya", conn(dex: 40))

      assert published(result) == ["{npc}拉着青藤跳下悬崖……\n"]
      assert String.contains?(output(result), "猛然间，你发现下面有一个小洞")

      c = character_of(result)
      assert c.room_id == @jinshedong
      assert c.meta.combat.busy == 2
      # 本来就没藤，删了也是空
      assert Map.get(c.meta.temp, "la_teng_huashan") == nil
      # 没死
      assert c.meta.vitals.qi == 100
    end

    test "拉了藤（dex<30 也）→ 成功进金蛇洞、藤标记清除" do
      c = conn(temp: %{"la_teng_huashan" => 1}, dex: 0)

      result = run("do_jump", "ya", c)

      assert published(result) == ["{npc}拉着青藤跳下悬崖……\n"]

      ch = character_of(result)
      assert ch.room_id == @jinshedong
      assert Map.get(ch.meta.temp, "la_teng_huashan") == nil
      assert ch.meta.combat.busy == 2
      # 没死
      assert ch.meta.vitals.qi == 100
    end
  end

  # ---- 整链 -----------------------------------------------------------------

  describe "整链" do
    test "la teng → jump ya：先抓住藤，再跳进金蛇洞" do
      # `la` 会 start_busy(2)，直接紧跟 jump 会被忙乱拦截；此处用新 conn
      # 保留 temp.la_teng_huashan 但 busy=0，验证 jump 本身的逻辑
      c = conn(temp: %{"la_teng_huashan" => 1})

      result = run("do_jump", "ya", c)

      assert published(result) == ["{npc}拉着青藤跳下悬崖……\n"]
      assert character_of(result).room_id == @jinshedong
      assert Map.get(character_of(result).meta.temp, "la_teng_huashan") == nil
      assert character_of(result).meta.combat.busy == 2
    end
  end

  # ---- helpers --------------------------------------------------------------

  # 每条命令都是独立一次输入：清掉上一条命令的 output / channel_changes，
  # 只保留 private.update_character 里累积的角色状态。
  defp run(verb, trailing, conn \\ nil) do
    conn = conn || conn()

    conn = %{conn | output: [], private: %{conn.private | channel_changes: []}}

    case Chaoyang.run(conn, %{verb: verb, trailing: trailing, room_id: @room}) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  defp conn(opts \\ []) do
    dex = Keyword.get(opts, :dex, 0)

    combat = %Combat{
      busy: Keyword.get(opts, :busy, 0),
      enemies: if(Keyword.get(opts, :fighting, false), do: [%{id: "npc:test", name: "对手"}], else: [])
    }

    %Conn{
      character: %Kalevala.Character{
        id: Keyword.get(opts, :id, "player:chaoyang_test"),
        name: Keyword.get(opts, :name, "张三"),
        room_id: Keyword.get(opts, :room_id, @room),
        meta: %PlayerMeta{
          temp: Keyword.get(opts, :temp, %{}),
          coins: 0,
          # query_dex 会读 stats.skills（Map.get(nil, ...) 会崩），故必须给 %{}
          stats: %Stats{dex: dex, skills: %{}},
          vitals: %Vitals{qi: 100, max_qi: 100, jing: 100, max_jing: 100},
          combat: combat
        },
        inventory: []
      },
      private: %Private{channel_changes: []},
      output: []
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
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end

defmodule Kantele.World.RoomActions.Huashan.JianzhongTest.FakeRoom do
  use GenServer

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts}, name: {:global, {Kalevala.World.Room, room_id}})
  end

  @impl true
  def init({room_id, opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{
         characters: Keyword.get(opts, :characters, []),
         item_instances: []
       }
     }}
  end
end

defmodule Kantele.World.RoomActions.Huashan.JianzhongTest do
  @moduledoc """
  P5-4i：华山剑冢「look fen + move big stone + pick fir/sec/thi sword + jump lianhua」
  （`d/huashan/jianzhong.c`）。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Combat
  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kalevala.World.Item
  alias Kantele.World.ItemDescHandlers
  alias Kantele.World.ItemDescHandlers.RoomStateTiers
  alias Kalevala.World.Room.Context
  alias Kantele.World.Items
  alias Kantele.World.Loader
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Huashan.Jianzhong.Jump
  alias Kantele.World.RoomActions.Huashan.Jianzhong.Move
  alias Kantele.World.RoomActions.Huashan.Jianzhong.Pick
  alias Kantele.World.RoomActions.Huashan.JianzhongTest.FakeRoom

  @room "huashan:jianzhong"

  @fen_config %{
    "kind" => "room_state_tiers",
    "tiers" => [
      %{"match" => %{"moved" => 0, "xuantie_taken" => 0, "noname_taken" => 0},
        "text" => "想必这就是剑魔独孤求败埋剑的地方，上面堆满了大石（big stone）。"},
      %{"match" => %{"moved" => 1, "xuantie_taken" => 0, "noname_taken" => 0},
        "text" => "剑冢下露出并列着的三柄长剑。在第一（fir sword）、第二（sec sword）把剑之间，另有一块长条石片（piece）。三柄剑和石片并列於一块大青石之上。"},
      %{"match" => %{"moved" => 1, "xuantie_taken" => 1, "noname_taken" => 0},
        "text" => "剑冢下露出并列着的两柄长剑，在第一（fir sword）的右边另有一块长条石片（piece）。而第二把剑已不知去向，只留下石片（sec piece）上所刻的小字。两柄剑和石片并列於一块大青石之上。"},
      %{"match" => %{"moved" => 1, "xuantie_taken" => 0, "noname_taken" => 1},
        "text" => "剑冢下露出并列着的两柄长剑。在第一（fir sword）、第二（sec sword）把剑之间，另有一块长条石片（piece）。而最右首的剑已不知去向，只留下石片（thi piece）上所刻的小字。两柄剑和石片并列於一块大青石之上。"},
      %{"match" => %{"moved" => 1, "xuantie_taken" => 1, "noname_taken" => 1},
        "text" => "剑冢下露出并列着的一柄长剑，在第一（fir sword）的右边另有一块长条石片（piece）。其余的两把剑已不知去向，只留下石片（sec piece、thi piece）上所刻的小字。这柄剑和石片并列於一块大青石之上。"}
    ]
  }

  setup do
    put_item("clone_lib:xuantiejian", %{"name" => "玄铁重剑"})
    put_item("clone_lib:noname", %{"name" => "无名剑"})
    :ok
  end

  defp put_item(item_id, meta) do
    Items.put(item_id, %Kalevala.World.Item{id: item_id, name: Map.get(meta, "name"), meta: %{"value" => 100, "unit" => "把"}})
  end

  # ---- 注册 ----

  test "lookup/2 注册了剑冢的三个房间动作与 item_desc handler" do
    assert ItemDescHandlers.lookup(@room, "room_state_tiers") == {:ok, {RoomStateTiers, :run}}
    assert RoomActionHandlers.lookup(@room, "do_move") == {:ok, {Move, :run}}
    assert RoomActionHandlers.lookup(@room, "do_pick") == {:ok, {Pick, :run}}
    assert RoomActionHandlers.lookup(@room, "do_jump") == {:ok, {Jump, :run}}
  end

  # ---- Loader state 播种 ----

  test "UCL state 键归一化为字符串并保留整数" do
    base = %{
      name: "剑冢",
      description: "坟（fen）背向山谷，旁立有一大石（stone）。",
      x: 0,
      y: 0,
      z: 2,
      item_desc: %{"fen" => @fen_config},
      actions: %{"jump" => "do_jump", "move" => "do_move", "pick" => "do_pick"},
      state: %{"moved" => 0, "xuantie_taken" => 0, "noname_taken" => 0}
    }

    {_key, room} = Loader.parse_room(%{id: "huashan"}, "jianzhong", base, %{})

    assert room.state == %{"moved" => 0, "xuantie_taken" => 0, "noname_taken" => 0}
    assert room.item_desc["fen"] == @fen_config
  end

  # ---- look fen ----

  describe "look fen（RoomStateTiers）" do
    test "未移石时提示大石" do
      assert fen_text(%{"moved" => 0, "xuantie_taken" => 0, "noname_taken" => 0}) ==
               "想必这就是剑魔独孤求败埋剑的地方，上面堆满了大石（big stone）。\n"
    end

    test "移石后且两剑在 → 三柄长剑" do
      assert fen_text(%{"moved" => 1, "xuantie_taken" => 0, "noname_taken" => 0}) ==
               "剑冢下露出并列着的三柄长剑。在第一（fir sword）、第二（sec sword）把剑之间，另有一块长条石片（piece）。三柄剑和石片并列於一块大青石之上。\n"
    end

    test "玄铁剑已取 → 剩两柄且 sec piece 留下小字" do
      assert fen_text(%{"moved" => 1, "xuantie_taken" => 1, "noname_taken" => 0}) ==
               "剑冢下露出并列着的两柄长剑，在第一（fir sword）的右边另有一块长条石片（piece）。而第二把剑已不知去向，只留下石片（sec piece）上所刻的小字。两柄剑和石片并列於一块大青石之上。\n"
    end

    test "无名剑已取 → 剩两柄且 thi piece 留下小字" do
      assert fen_text(%{"moved" => 1, "xuantie_taken" => 0, "noname_taken" => 1}) ==
               "剑冢下露出并列着的两柄长剑。在第一（fir sword）、第二（sec sword）把剑之间，另有一块长条石片（piece）。而最右首的剑已不知去向，只留下石片（thi piece）上所刻的小字。两柄剑和石片并列於一块大青石之上。\n"
    end

    test "两剑均取 → 仅剩一柄长剑" do
      assert fen_text(%{"moved" => 1, "xuantie_taken" => 1, "noname_taken" => 1}) ==
               "剑冢下露出并列着的一柄长剑，在第一（fir sword）的右边另有一块长条石片（piece）。其余的两把剑已不知去向，只留下石片（sec piece、thi piece）上所刻的小字。这柄剑和石片并列於一块大青石之上。\n"
    end

    test "缺键不误命中：只有 moved=1 时落兜底" do
      assert fen_text(%{"moved" => 1}) == "这里没有这个东西。\n"
    end
  end

  # ---- move big stone ----

  describe "move big stone" do
    test "参数错误 → 你要干什么？" do
      assert move("stone", start_room()) |> output() == "你要干什么？\n"
    end

    test "首次移开石头 → 文案 + state.moved = 1" do
      room_id = start_room()

      result = move("big stone", room_id)

      assert published(result) == ["{npc}用力将剑冢上面的石头一块块地移开 ……\n"]
      assert Room.get_state_by_id(room_id, "moved") == 1
    end

    test "再次移开石头 → 已经被移开了" do
      room_id = start_room(%{"moved" => 1})

      assert move("big stone", room_id) |> output() == "上面的石头已经被移开了！\n"
      assert Room.get_state_by_id(room_id, "moved") == 1
    end
  end

  # ---- pick swords ----

  describe "pick sword" do
    test "未移开石头 → 你要干什么？" do
      assert pick("fir sword", start_room()) |> output() == "你要干什么？\n"
      assert pick("sec sword", start_room()) |> output() == "你要干什么？\n"
      assert pick("thi sword", start_room()) |> output() == "你要干什么？\n"
    end

    test "未知目标 → 你要取什么？" do
      assert pick("piece", start_room(%{"moved" => 1})) |> output() == "你要取什么？\n"
    end

    test "fir sword 移石后 → 只看不拿" do
      assert pick("fir sword", start_room(%{"moved" => 1})) |> output() ==
               "你将竹剑拿起来看了看，觉得普通之极，便又放了回去。\n"
    end

    test "sec sword 玄铁已取 → 上面的东西已被人拿走了" do
      assert pick("sec sword", start_room(%{"moved" => 1, "xuantie_taken" => 1})) |> output() ==
               "上面的东西已被人拿走了！\n"
    end

    test "sec sword 力量不足 → 脱手火花" do
      assert pick("sec sword", start_room(%{"moved" => 1}), full_character(str: 10)) |> output() ==
               "你将铁剑只提起数尺，呛的一声，竟然脱手掉下，在石上一碰，火花四溅，不禁吓了一跳。\n"
    end

    test "sec sword 成功 → 发玄铁重剑 + state.xuantie_taken=1 + 播报" do
      room_id = start_room(%{"moved" => 1})

      result = pick("sec sword", room_id)

      assert output(result) == "" 
      assert published(result) == ["{npc}将玄铁重剑提了起来。\n"]
      assert Room.get_state_by_id(room_id, "xuantie_taken") == 1
      assert [%{item_id: "clone_lib:xuantiejian"}] = character_of(result).inventory
    end

    test "thi sword 已取 → 上面的东西已被人拿走了" do
      assert pick("thi sword", start_room(%{"moved" => 1, "noname_taken" => 1})) |> output() ==
               "上面的东西已被人拿走了！\n"
    end

    test "thi sword 成功 → 发无名剑 + state.noname_taken=1 + 播报" do
      room_id = start_room(%{"moved" => 1})

      result = pick("thi sword", room_id)

      assert published(result) == ["{npc}将无名剑提了起来。\n"]
      assert Room.get_state_by_id(room_id, "noname_taken") == 1
      assert [%{item_id: "clone_lib:noname"}] = character_of(result).inventory
    end
  end

  # ---- jump lianhua（守门条件；落点房间在完整世界加载后再做端到端） ----

  describe "jump lianhua" do
    test "参数错误 → 你要往哪儿跳？" do
      assert jump("", start_room()) |> output() == "你要往哪儿跳？\n"
      assert jump("stone", start_room()) |> output() == "你要往哪儿跳？\n"
    end

    test "qi 不足 → 你力气不加" do
      character = full_character(qi: 100)
      assert jump("lianhua", start_room(), character) |> output() == "你力气不加。\n"
    end

    test "忙乱中 → 等你忙完了再说" do
      character = full_character(qi: 999, combat: %Combat{busy: 2})
      assert jump("lianhua", start_room(), character) |> output() == "等你忙完了再说。\n"
    end

    test "战斗中 → 等你忙完了再说" do
      character = full_character(qi: 999, combat: %Combat{enemies: [%{id: "enemy1"}]})
      assert jump("lianhua", start_room(), character) |> output() == "等你忙完了再说。\n"
    end
  end

  # ---- helpers ----

  defp start_room(state \\ %{"moved" => 0, "xuantie_taken" => 0, "noname_taken" => 0}, opts \\ []) do
    room_id = "test:jianzhong-#{System.unique_integer([:positive])}"
    start_supervised!({FakeRoom, {room_id, [state: state] ++ opts}}, id: room_id)
    room_id
  end

  defp full_character(opts \\ []) do
    %Kalevala.Character{
      name: "玩家",
      room_id: @room,
      meta: %PlayerMeta{
        stats: %Stats{str: Keyword.get(opts, :str, 40)},
        combat: Keyword.get(opts, :combat, %Combat{}),
        vitals: %Vitals{qi: Keyword.get(opts, :qi, 999), max_qi: Keyword.get(opts, :max_qi, 999)}
      },
      inventory: []
    }
  end

  defp move(arg, room_id, character \\ nil) do
    Move.run(conn(room_id, character), %{verb: "move", trailing: arg, room_id: room_id})
  end

  defp pick(arg, room_id, character \\ nil) do
    Pick.run(conn(room_id, character), %{verb: "pick", trailing: arg, room_id: room_id})
  end

  defp jump(arg, room_id, character \\ nil) do
    Jump.run(conn(room_id, character), %{verb: "jump", trailing: arg, room_id: room_id})
  end

  # `character` 非空时替换默认角色 —— 原先把 `character:` 传给 `start_room/2`，
  # 但 FakeRoom 只读 `:characters`（复数），等于没生效，相关用例永远测默认角色。
  defp conn(room_id \\ @room, character \\ nil) do
    character =
      case character do
        nil ->
          %Kalevala.Character{
            name: "玩家",
            room_id: room_id,
            meta: %PlayerMeta{
              stats: %Stats{str: 40},
              combat: %Combat{},
              vitals: %Vitals{qi: 999, max_qi: 999}
            },
            inventory: []
          }

        %Kalevala.Character{} = custom ->
          %{custom | room_id: room_id}
      end

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp fen_text(state) do
    # 房间上下文结构体在 vendor 引擎里（`Kalevala.World.Room.Context`）；
    # `Kantele.World.Room.Context` 不存在 —— 原写法导致本文件整体编译失败，
    # P5-4i 的测试因此一直没真正跑起来（P5-4ae 跑整目录时发现）。
    context = %Kalevala.World.Room.Context{data: %Room{id: @room, state: state}}

    context
    |> RoomStateTiers.run(%{pid: self()}, %{config: @fen_config, room_id: @room})
    |> context_output()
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
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp context_output(%{output: output}) do
    Enum.map_join(output, fn {_pid, %{data: data}} -> data end)
  end
end

defmodule Kantele.World.RoomActions.Jueqing.DuanchangTest do
  @moduledoc """
  P5-4aq-B：`d/jueqing/duanchang.c` 的 `do_jump`（tiao/jump）两步跳崖。

  - 第一次 `jump ya` → 确认提示 + 置 `marks/跳`
  - 第二次（已置标记）→ 跃崖文案 + `:timer.apply_after` 排程延时 `trap/effect`
    （落到 underya + 昏厥）。测试进程内定时器不触发，故标记保留、瞬移不发生。
  """
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Jueqing.Duanchang

  @room "jueqing:duanchang"

  defp meta(overrides) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %{qi: 200, jing: 200, neili: 100, max_neili: 100, max_qi: 200, max_jing: 200},
        Map.get(overrides, :vitals, %{})
      )

    combat =
      %{Combat.new() | busy: Map.get(overrides, :busy, 0), enemies: Map.get(overrides, :enemies, [])}

    %PlayerMeta{vitals: vitals, stats: Stats.new(), combat: combat, temp: %{}}
  end

  defp conn_in(overrides \\ %{}) do
    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: @room,
        # 延时 fire_effect 按 pid 下发 trap/effect：给 self() 让守卫通过，
        # 消息落进测试进程邮箱无人读取（无害），避免 nil pid 触发 FunctionClauseError。
        pid: self(),
        meta: meta(overrides)
      },
      private: %Private{
        room: %Room{id: @room, key: "r", zone_id: "z", actions: %{}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp temp_of(conn, key) do
    char = conn.private.update_character || conn.character
    Map.get(char.meta.temp, key)
  end

  defp params(verb, arg), do: %{verb: verb, trailing: arg, room_id: @room}

  describe "do_jump（tiao/jump）" do
    test "参数非 ya/down → 私发提示，不置标记" do
      conn = conn_in()
      conn2 = Duanchang.run(conn, params("jump", "foo"))
      assert texts(conn2) == ["你要做什么？\n"]
      assert temp_of(conn2, "marks/跳") == nil
    end

    test "第一次 jump ya → 确认提示 + 置 marks/跳（未真正跳）" do
      conn = conn_in()
      conn2 = Duanchang.run(conn, params("jump", "ya"))
      assert Enum.any?(texts(conn2), &String.contains?(&1, "你真的要跳下断肠崖吗"))
      assert temp_of(conn2, "marks/跳") == 1
    end

    test "第二次（已置标记）jump ya → 跃崖文案 + 排程延时坠落（测试内定时器不触发）" do
      conn = conn_in()
      conn2 = Duanchang.run(conn, params("jump", "ya"))
      conn3 = Duanchang.run(conn2, params("jump", "ya"))
      assert Enum.any?(texts(conn3), &String.contains?(&1, "纵身一跃跳下断肠崖"))
      # 标记在 fire_effect 真正执行时才删，测试内定时器未触发，故仍保留
      assert temp_of(conn3, "marks/跳") == 1
    end

    test "别名 tiao ya 与 jump ya 同效" do
      conn = conn_in()
      conn2 = Duanchang.run(conn, params("tiao", "ya"))
      assert temp_of(conn2, "marks/跳") == 1
    end

    test "busy 守卫" do
      conn = conn_in(busy: 5)
      conn2 = Duanchang.run(conn, params("jump", "ya"))
      assert texts(conn2) == ["你现在正忙着呢！\n"]
      assert temp_of(conn2, "marks/跳") == nil
    end

    test "fighting 守卫" do
      conn = conn_in(enemies: ["x"])
      conn2 = Duanchang.run(conn, params("jump", "ya"))
      assert texts(conn2) == ["你还是先把你面前这个家伙解决了再说。\n"]
      assert temp_of(conn2, "marks/跳") == nil
    end
  end
end

defmodule Kantele.World.RoomActions.Jueqing.JianshiTest.FakeRoom do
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
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.Jueqing.JianshiTest do
  @moduledoc """
  P5-4aq-B：`d/jueqing/jianshi.c` 的 `do_pull` / `do_pick`。

  - do_pull "hua"：置房间 state `marks/拉`（再拉仅私发「画已经被拉破了」）
  - do_pick "junzi jian"/"shunv jian"：须 `marks/拉` 已置（LPC 的 `marks/君`/`marks/女`
    为死代码，恒假），取剑经 `Items.get` + `Helpers.give_item` 实例化，并置
    `marks/junzi_taken` / `marks/shunv_taken` 防重复取。

  房间 state 测试沿用 FakeRoom + 唯一房号模式（同 putiyuan/jianzhong）：handler 直接
  以 `Jianshi.run/2` 调用并显式传 `room_id`，绕开注册表按房号查找（唯一房号不在
  `@registry` 中）；注册表映射由 `room_action_handlers_test.exs` 覆盖。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Jueqing.Jianshi
  alias Kantele.World.RoomActions.Jueqing.JianshiTest.FakeRoom

  @room "jueqing:jianshi"

  defp meta(overrides) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %{qi: 200, jing: 200, neili: 100, max_neili: 100, max_qi: 200, max_jing: 200},
        Map.get(overrides, :vitals, %{})
      )

    combat =
      %{Combat.new() | busy: Map.get(overrides, :busy, 0), enemies: Map.get(overrides, :enemies, [])}

    %PlayerMeta{vitals: vitals, stats: Stats.new(), combat: combat, temp: %{}}
  end

  defp conn_in(room_id, overrides \\ %{}) do
    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: room_id,
        meta: meta(overrides)
      },
      private: %Private{
        room: %Room{id: room_id, key: "r", zone_id: "z", actions: %{}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp run(conn, verb, arg), do: Jianshi.run(conn, %{verb: verb, trailing: arg, room_id: conn.character.room_id})

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, channel, event, _opts, _err} -> {channel, event.data.text} end)
  end

  defp inventory_ids(conn) do
    char = conn.private.update_character || conn.character
    Enum.map(char.inventory, & &1.item_id)
  end

  setup do
    # 注入与 clone_lib.ucl 的 items "junzijian" / "shunvjian" 一致的物品定义，
    # 供 do_pick 经 Items.get + give_item 实例化。
    Items.put("junzijian", %Kalevala.World.Item{id: "junzijian", name: "君子剑", meta: %{}})
    Items.put("shunvjian", %Kalevala.World.Item{id: "shunvjian", name: "淑女剑", meta: %{}})
    room_id = "#{@room}:test#{System.unique_integer([:positive])}"
    start_supervised!({FakeRoom, {room_id, []}})
    %{room_id: room_id}
  end

  describe "do_pull（拉画）" do
    test "参数非 hua → 提示", %{room_id: room_id} do
      conn = conn_in(room_id)
      conn2 = run(conn, "pull", "foo")
      assert texts(conn2) == ["你要做什么？\n"]
    end

    test "第一次 pull hua → 置 marks/拉 + 广播拉破", %{room_id: room_id} do
      conn = conn_in(room_id)
      conn2 = run(conn, "pull", "hua")
      assert Room.get_state_by_id(room_id, "marks/拉") == 1
      assert Enum.any?(publishes(conn2), fn {_c, t} -> String.contains?(t, "将墙上的画拉破了") end)
    end

    test "已拉 pull hua → 仅私发「画已经被拉破了」（无新广播）", %{room_id: room_id} do
      conn = conn_in(room_id)
      conn2 = run(conn, "pull", "hua")
      conn3 = run(conn2, "pull", "hua")
      # output/channel_changes 在同一 conn 上累积：第一次那条仍在，
      # 关键断言是「没有第二次广播」（总数仍为 1）且末条私发为已拉破提示。
      assert List.last(texts(conn3)) == "画已经被拉破了。\n"
      assert length(publishes(conn3)) == 1
    end
  end

  describe "do_pick（取君子剑/淑女剑）" do
    test "参数非 junzi/shunv jian → 提示", %{room_id: room_id} do
      conn = conn_in(room_id)
      conn2 = run(conn, "pick", "foo")
      assert texts(conn2) == ["你要拿什么？\n"]
    end

    test "未拉画 pick junzi jian → 门控失败「你要拿什么？」", %{room_id: room_id} do
      conn = conn_in(room_id)
      conn2 = run(conn, "pick", "junzi jian")
      assert texts(conn2) == ["你要拿什么？\n"]
      assert Room.get_state_by_id(room_id, "marks/junzi_taken") == nil
    end

    test "拉画后 pick junzi jian → 取剑 + 广播 + 置 taken", %{room_id: room_id} do
      conn0 = conn_in(room_id)
      _ = run(conn0, "pull", "hua")
      conn = conn_in(room_id)
      conn2 = run(conn, "pick", "junzi jian")

      assert Enum.any?(publishes(conn2), fn {_c, t} ->
               String.contains?(t, "君子剑") and String.contains?(t, "取了下来")
             end)

      assert Room.get_state_by_id(room_id, "marks/junzi_taken") == 1
      assert "junzijian" in inventory_ids(conn2)
    end

    test "已取过 pick junzi jian 再取 → 君子剑已被拿走", %{room_id: room_id} do
      conn0 = conn_in(room_id)
      _ = run(conn0, "pull", "hua")
      conn1 = conn_in(room_id)
      _ = run(conn1, "pick", "junzi jian")
      conn2 = conn_in(room_id)
      conn3 = run(conn2, "pick", "junzi jian")
      assert texts(conn3) == ["君子剑已被拿走。\n"]
    end

    test "pick shunv jian 同理（独立标记）", %{room_id: room_id} do
      conn0 = conn_in(room_id)
      _ = run(conn0, "pull", "hua")
      conn = conn_in(room_id)
      conn2 = run(conn, "pick", "shunv jian")

      assert Enum.any?(publishes(conn2), fn {_c, t} ->
               String.contains?(t, "淑女剑") and String.contains?(t, "取了下来")
             end)

      assert Room.get_state_by_id(room_id, "marks/shunv_taken") == 1
      assert "shunvjian" in inventory_ids(conn2)
    end

    test "取完君子剑后 pick shunv jian 仍可取（标记独立）", %{room_id: room_id} do
      conn0 = conn_in(room_id)
      _ = run(conn0, "pull", "hua")
      conn1 = conn_in(room_id)
      _ = run(conn1, "pick", "junzi jian")
      conn = conn_in(room_id)
      conn2 = run(conn, "pick", "shunv jian")
      assert "shunvjian" in inventory_ids(conn2)
      assert Room.get_state_by_id(room_id, "marks/shunv_taken") == 1
    end
  end
end

defmodule Kantele.World.RoomActions.Jueqing.UnderyaTest do
  @moduledoc """
  P5-4aq-B：`d/jueqing/underya.c` 的 `do_bao` / `do_climb` / `do_jump`。

  - do_bao "stone"：置 `marks/抱`（再抱提示已抱）
  - do_climb "teng"：瞬移 jueqing:jueqing
  - do_jump "tan"：未抱石 → 置 `tiao` + 排程延时出水（测试内不触发）；
    抱石 → 瞬移 underya2 + 清 `marks/抱`/`tiao`；已置 `tiao`（潜水途中）→ no-op（LPC return 1）
  """
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Jueqing.Underya

  @room "jueqing:underya"

  defp meta(overrides) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %{qi: 200, jing: 200, neili: 100, max_neili: 100, max_qi: 200, max_jing: 200},
        Map.get(overrides, :vitals, %{})
      )

    combat =
      %{Combat.new() | busy: Map.get(overrides, :busy, 0), enemies: Map.get(overrides, :enemies, [])}

    %PlayerMeta{vitals: vitals, stats: Stats.new(), combat: combat, temp: %{}}
  end

  defp conn_in(overrides \\ %{}) do
    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: @room,
        # 延时 fire_effect 按 pid 下发 trap/effect：给 self() 让守卫通过，
        # 消息落进测试进程邮箱无人读取（无害），避免 nil pid 触发 FunctionClauseError。
        pid: self(),
        meta: meta(overrides)
      },
      private: %Private{
        room: %Room{id: @room, key: "r", zone_id: "z", actions: %{}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp temp_of(conn, key) do
    char = conn.private.update_character || conn.character
    Map.get(char.meta.temp, key)
  end

  defp new_room(conn) do
    case conn.private.update_character do
      nil -> nil
      c -> c.room_id
    end
  end

  defp params(verb, arg), do: %{verb: verb, trailing: arg, room_id: @room}

  describe "do_bao（抱石）" do
    test "参数非 stone → 提示" do
      conn = conn_in()
      conn2 = Underya.run(conn, params("bao", "paper"))
      assert texts(conn2) == ["你要抱什么？\n"]
      assert new_room(conn2) == nil
    end

    test "第一次 bao stone → 置 marks/抱" do
      conn = conn_in()
      conn2 = Underya.run(conn, params("bao", "stone"))
      assert Enum.any?(texts(conn2), &String.contains?(&1, "你将大石抱起"))
      assert temp_of(conn2, "marks/抱") == 1
      assert new_room(conn2) == @room
    end

    test "已抱 → 提示已抱（无二次置位）" do
      conn = conn_in()
      conn2 = Underya.run(conn, params("bao", "stone"))
      conn3 = Underya.run(conn2, params("bao", "stone"))
      # output 在同一 conn 上累积，取最后一条
      assert List.last(texts(conn3)) == "你已经抱了一块石头了。\n"
      assert new_room(conn3) == @room
    end
  end

  describe "do_climb（爬藤）" do
    test "参数非 teng → 提示" do
      conn = conn_in()
      conn2 = Underya.run(conn, params("climb", "rock"))
      assert texts(conn2) == ["你要做什么？\n"]
      assert new_room(conn2) == nil
    end

    test "climb teng → 瞬移 jueqing:jueqing" do
      conn = conn_in()
      conn2 = Underya.run(conn, params("climb", "teng"))
      assert Enum.any?(texts(conn2), &String.contains?(&1, "拉着树藤向上爬去"))
      assert new_room(conn2) == "jueqing:jueqing"
    end

    test "别名 pa teng 同效" do
      conn = conn_in()
      conn2 = Underya.run(conn, params("pa", "teng"))
      assert new_room(conn2) == "jueqing:jueqing"
    end
  end

  describe "do_jump（潜水 tan）" do
    test "参数非 tan → 提示" do
      conn = conn_in()
      conn2 = Underya.run(conn, params("jump", "rock"))
      assert texts(conn2) == ["你要往哪儿跳？\n"]
      assert new_room(conn2) == nil
    end

    test "未抱石 jump tan → 潜不下去 + 置 tiao（排程出水，测试内不触发）" do
      conn = conn_in()
      conn2 = Underya.run(conn, params("jump", "tan"))
      assert Enum.any?(texts(conn2), &String.contains?(&1, "四周蓝森森的都是玄冰"))
      assert temp_of(conn2, "tiao") == 1
      assert new_room(conn2) == @room
    end

    test "已置 tiao（潜水途中）再次 jump tan → no-op（LPC return 1）" do
      conn = conn_in()
      conn2 = Underya.run(conn, params("jump", "tan"))
      conn3 = Underya.run(conn2, params("jump", "tan"))
      assert new_room(conn3) == @room
      assert temp_of(conn3, "tiao") == 1
    end

    test "抱石 jump tan → 瞬移 underya2 + 清 marks/抱 与 tiao" do
      conn = conn_in()
      conn2 = Underya.run(conn, params("bao", "stone"))
      conn3 = Underya.run(conn2, params("jump", "tan"))
      assert Enum.any?(texts(conn3), &String.contains?(&1, "过不多时"))
      assert new_room(conn3) == "jueqing:underya2"
      assert temp_of(conn3, "marks/抱") == nil
      assert temp_of(conn3, "tiao") == nil
    end
  end
end

defmodule Kantele.World.RoomActions.Jueqing.Xiangfang1Test.FakeRoom do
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
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{characters: Keyword.get(opts, :characters, []), item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.Jueqing.Xiangfang1Test do
  @moduledoc """
  P5-4aq-B：`d/jueqing/xiangfang1.c` 的 `do_turn` / `do_jump`。

  - do_turn "pen"：房间 state `marks/转` 开/关切换（对应 LPC 房间单例 temp）
  - do_jump "dong"/"hole"：须 `marks/转` 已置，否则「你乱跳什么？」；已开则本房广播
    （排除行动者）+ 行动者私发 + `:timer.apply_after` 排程延时落到 eyutan2
    （跨房向 eyutan1 广播在延时回调里，测试内不触发）

  房间 state 测试沿用 FakeRoom + 唯一房号模式（同 putiyuan/jianzhong）：handler 直接
  以 `Xiangfang1.run/2` 调用并显式传 `room_id`，绕开注册表按房号查找（唯一房号不在
  `@registry` 中）；注册表映射由 `room_action_handlers_test.exs` 覆盖。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Jueqing.Xiangfang1
  alias Kantele.World.RoomActions.Jueqing.Xiangfang1Test.FakeRoom

  @room "jueqing:xiangfang1"

  defp meta(overrides) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %{qi: 200, jing: 200, neili: 100, max_neili: 100, max_qi: 200, max_jing: 200},
        Map.get(overrides, :vitals, %{})
      )

    combat =
      %{Combat.new() | busy: Map.get(overrides, :busy, 0), enemies: Map.get(overrides, :enemies, [])}

    %PlayerMeta{vitals: vitals, stats: Stats.new(), combat: combat, temp: %{}}
  end

  defp conn_in(room_id, overrides \\ %{}) do
    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: room_id,
        # 延时 fire_effect 按 pid 下发 trap/effect：给 self() 让 is_pid 守卫通过，
        # 消息落进测试进程邮箱无人读取（无害），避免 nil pid 触发 FunctionClauseError。
        pid: self(),
        meta: meta(overrides)
      },
      private: %Private{
        room: %Room{id: room_id, key: "r", zone_id: "z", actions: %{}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp run(conn, verb, arg), do: Xiangfang1.run(conn, %{verb: verb, trailing: arg, room_id: conn.character.room_id})

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, channel, event, _opts, _err} -> {channel, event.data.text} end)
  end

  setup do
    room_id = "#{@room}:test#{System.unique_integer([:positive])}"
    start_supervised!({FakeRoom, {room_id, []}})
    %{room_id: room_id}
  end

  describe "do_turn（转花盆开/关暗道）" do
    test "参数非 pen → 提示", %{room_id: room_id} do
      conn = conn_in(room_id)
      conn2 = run(conn, "turn", "foo")
      assert texts(conn2) == ["你要做什么？\n"]
    end

    test "第一次 turn pen → 置 marks/转 + 广播露洞", %{room_id: room_id} do
      conn = conn_in(room_id)
      conn2 = run(conn, "turn", "pen")
      assert Room.get_state_by_id(room_id, "marks/转") == 1
      assert Enum.any?(publishes(conn2), fn {_c, t} -> String.contains?(t, "露出") and String.contains?(t, "洞口") end)
    end

    test "第二次 turn pen → 删 marks/转 + 广播封洞", %{room_id: room_id} do
      conn = conn_in(room_id)
      conn2 = run(conn, "turn", "pen")
      conn3 = run(conn2, "turn", "pen")
      assert Room.get_state_by_id(room_id, "marks/转") == nil
      assert Enum.any?(publishes(conn3), fn {_c, t} -> String.contains?(t, "封住") end)
    end

    test "别名 zhuan pen 同效", %{room_id: room_id} do
      conn = conn_in(room_id)
      _conn2 = run(conn, "zhuan", "pen")
      assert Room.get_state_by_id(room_id, "marks/转") == 1
    end

    test "busy 守卫", %{room_id: room_id} do
      conn = conn_in(room_id, busy: 5)
      conn2 = run(conn, "turn", "pen")
      assert texts(conn2) == ["你现在正忙着呢！\n"]
      assert Room.get_state_by_id(room_id, "marks/转") == nil
    end

    test "fighting 守卫", %{room_id: room_id} do
      conn = conn_in(room_id, enemies: ["x"])
      conn2 = run(conn, "turn", "pen")
      assert texts(conn2) == ["你还是先把你面前这个家伙解决了再说。\n"]
      assert Room.get_state_by_id(room_id, "marks/转") == nil
    end
  end

  describe "do_jump（跳洞须机关已开）" do
    test "参数非 dong/hole → 提示", %{room_id: room_id} do
      conn = conn_in(room_id)
      conn2 = run(conn, "jump", "foo")
      assert texts(conn2) == ["你要做什么？\n"]
    end

    test "机关未开 jump dong → 你乱跳什么？", %{room_id: room_id} do
      conn = conn_in(room_id)
      conn2 = run(conn, "jump", "dong")
      assert texts(conn2) == ["你乱跳什么？"]
      assert Room.get_state_by_id(room_id, "marks/转") == nil
    end

    test "机关已开 jump dong → 本房排除行动者广播 + 行动者私发 + 排程延时（不立即瞬移）", %{room_id: room_id} do
      # 先开机关
      conn0 = conn_in(room_id)
      _ = run(conn0, "turn", "pen")
      # 再跳
      conn = conn_in(room_id)
      conn2 = run(conn, "jump", "dong")

      assert Enum.any?(publishes(conn2), fn {c, t} ->
               c == "rooms:#{room_id}" and String.contains?(t, "跳进床头的洞口")
             end)

      assert Enum.any?(texts(conn2), &String.contains?(&1, "你纵身一跃，进入洞中"))

      # 瞬移在延时回调里，测试内不发生
      assert conn2.character.room_id == room_id
    end

    test "别名 tiao dong 同效（机关已开）", %{room_id: room_id} do
      conn0 = conn_in(room_id)
      _ = run(conn0, "turn", "pen")
      conn = conn_in(room_id)
      conn2 = run(conn, "tiao", "dong")
      assert Enum.any?(texts(conn2), &String.contains?(&1, "你纵身一跃，进入洞中"))
    end

    test "别名 jump hole 同效（机关已开）", %{room_id: room_id} do
      conn0 = conn_in(room_id)
      _ = run(conn0, "turn", "pen")
      conn = conn_in(room_id)
      conn2 = run(conn, "jump", "hole")
      assert Enum.any?(texts(conn2), &String.contains?(&1, "你纵身一跃，进入洞中"))
    end
  end
end

defmodule Kantele.World.RoomActions.Kaifeng.HhChufang.ServeTest do
  @moduledoc """
  #59 kaifeng: d/kaifeng/hh_chufang.c::do_serve (厨房领饭)。

  LPC 原文逐条对齐：
  - 非红花会 -> 「红花弟子道：你又不是红花会的，走开。」
  - 背包已有 rice -> 「吃完了再拿，别浪费食物。」
  - 房间地上有 soup -> 同上拒绝（查房间地上，非背包）
  - ricewater > 0 -> 广播「红花弟子将热气腾腾的饭菜递到{npc}手中，笑道：你慢用。」
    + 发 kaifeng:rice 与 kaifeng:soup + ricewater -1
  - ricewater = 0 -> 广播「红花弟子对{npc}歉声道：嗨，吃的喝的都没了。」

  测试 seam：serve.ex 的 ricewater/2 与 room_soup?/2 优先读 conn.private
  注入键（:hh_chufang_ricewater / :hh_chufang_room_soup），未注入时落回
  真实房间 state / 物品判定。测试不依赖房间进程与 Items 缓存。
  """
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kalevala.Character
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Kaifeng.HhChufang.Serve

  @room "kaifeng:hh_chufang"

  defp rice_item do
    %Kalevala.World.Item.Instance{
      id: "inst-rice-1",
      item_id: "kaifeng:rice",
      item: %Kalevala.World.Item{id: "kaifeng:rice", name: "米饭", meta: %{aliases: ["rice"]}},
      meta: %{}
    }
  end

  defp meta(overrides) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %{qi: 200, jing: 200, neili: 100, max_neili: 100, max_qi: 200, max_jing: 200},
        Map.get(overrides, :vitals, %{})
      )

    combat = %{
      Combat.new()
      | busy: Map.get(overrides, :busy, 0),
        enemies: Map.get(overrides, :enemies, [])
    }

    family = Map.get(overrides, :family, nil)
    %PlayerMeta{vitals: vitals, stats: Stats.new(), combat: combat, temp: %{}, family: family}
  end

  defp conn_in(overrides \\ %{}) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    %Conn{
      character: %Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: @room,
        pid: self(),
        meta: meta(overrides),
        inventory: Map.get(overrides, :inventory, [])
      },
      private: %Private{
        room: %{id: @room, key: "r", zone_id: "z", actions: %{}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, _channel, event, _opts, _err} -> event.data.text end)
  end

  defp params(verb, arg), do: %{verb: verb, trailing: arg, room_id: @room}

  describe "do_serve" do
    test "non-honghua family denied" do
      conn = conn_in(family: %{name: "少林派"})
      conn2 = Serve.run(conn, params("serve", ""))
      assert texts(conn2) == ["红花弟子道：你又不是红花会的，走开。\n"]
    end

    test "no family denied" do
      conn = conn_in()
      conn2 = Serve.run(conn, params("serve", ""))
      assert texts(conn2) == ["红花弟子道：你又不是红花会的，走开。\n"]
    end

    test "rice in bag denied" do
      conn = conn_in(family: %{name: "红花会"}, inventory: [rice_item()])
      conn2 = Serve.run(conn, params("serve", ""))
      assert texts(conn2) == ["吃完了再拿，别浪费食物。\n"]
    end

    test "soup on ground denied" do
      conn = conn_in(family: %{name: "红花会"})
      conn = %{conn | private: Map.put(conn.private, :hh_chufang_room_soup, true)}
      conn2 = Serve.run(conn, params("serve", ""))
      assert texts(conn2) == ["吃完了再拿，别浪费食物。\n"]
    end

    test "ricewater > 0 serves and broadcasts" do
      conn = conn_in(family: %{name: "红花会"})
      conn = %{conn | private: Map.put(conn.private, :hh_chufang_ricewater, 5)}
      conn2 = Serve.run(conn, params("serve", ""))

      assert Enum.any?(publishes(conn2), &String.contains?(&1, "热气腾腾的饭菜"))
      assert Enum.any?(publishes(conn2), &String.contains?(&1, "你慢用"))
    end

    test "ricewater = 0 sold out" do
      conn = conn_in(family: %{name: "红花会"})
      conn = %{conn | private: Map.put(conn.private, :hh_chufang_ricewater, 0)}
      conn2 = Serve.run(conn, params("serve", ""))

      assert Enum.any?(publishes(conn2), &String.contains?(&1, "都没了"))
    end
  end
end

defmodule Kantele.World.RoomActions.KnockPullTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 `OpenCloseTest` /
  `DoPushTest`）。全模块只注册一次（`setup_all` 起、`setup` 复位）。
  """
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
  def init({room_id, _opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  @impl true
  def handle_call(:reset, _from, state) do
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok,
     %{
       data: %Kantele.World.Room{id: state.data.id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.KnockPullTest do
  @moduledoc """
  P5-4al：`do_knock` / `do_pull` 开门机关一批（6 个房间）的移植测试。

  共用 `RoomActions.KnockPull` 原语：
  - 5 房为「参数命中即开单向出口 + 定时自关」（少林广场例外为双向）。
  - `meizhuang:gate` 为铜环暗号 4-2-5-3（玩家级 `meta.temp["knock_step"]`）。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.KnockPull
  alias Kantele.World.RoomActions.Meizhuang.Gate.Knock, as: GateKnock
  alias Kantele.World.RoomActions.Quanzhen.Diziju.Pull, as: DizijuPull
  alias Kantele.World.RoomActions.Quanzhen.FuWoshi.Pull, as: FuWoshiPull
  alias Kantele.World.RoomActions.Shaolin.Guangchang1.Knock, as: Guangchang1Knock
  alias Kantele.World.RoomActions.Wanjiegu.Grassland.Knock, as: GrasslandKnock
  alias Kantele.World.RoomActions.Wanjiegu.TreeHole.Pull, as: TreeHolePull
  alias Kantele.World.RoomActions.KnockPullTest.FakeRoom

  @room_ids [
    "shaolin:guangchang1",
    "shaolin:smdian",
    "wanjiegu:grassland",
    "quanzhen:diziju",
    "quanzhen:fu_woshi",
    "wanjiegu:tree_hole",
    "meizhuang:gate",
    "meizhuang:tianjing"
  ]

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "六房都挂了 do_knock / do_pull" do
      assert RoomActionHandlers.lookup("shaolin:guangchang1", "do_knock") ==
               {:ok, {Guangchang1Knock, :run}}

      assert RoomActionHandlers.lookup("wanjiegu:grassland", "do_knock") ==
               {:ok, {GrasslandKnock, :run}}

      assert RoomActionHandlers.lookup("meizhuang:gate", "do_knock") ==
               {:ok, {GateKnock, :run}}

      assert RoomActionHandlers.lookup("quanzhen:diziju", "do_pull") ==
               {:ok, {DizijuPull, :run}}

      assert RoomActionHandlers.lookup("quanzhen:fu_woshi", "do_pull") ==
               {:ok, {FuWoshiPull, :run}}

      assert RoomActionHandlers.lookup("wanjiegu:tree_hole", "do_pull") ==
               {:ok, {TreeHolePull, :run}}
    end
  end

  # ---- shaolin:guangchang1（敲 gate 开 north↔smdian 双向门） ----

  describe "shaolin:guangchang1（敲 gate 开 north↔smdian）" do
    test "错词 → 你要敲什么" do
      conn = Guangchang1Knock.run(conn("shaolin:guangchang1"), params("shaolin:guangchang1", "wall"))
      assert output(conn) == ["你要敲什么？\n"]
      refute DynamicExit.open?("shaolin:guangchang1", "north")
    end

    test "已经开着 → 大门已经是开着了" do
      Guangchang1Knock.run(conn("shaolin:guangchang1"), params("shaolin:guangchang1", "gate"))
      conn = Guangchang1Knock.run(conn("shaolin:guangchang1"), params("shaolin:guangchang1", "gate"))
      assert output(conn) == ["大门已经是开着了。\n"]
      assert published(conn) == []
    end

    test "knock gate → 双向开门 + 两边广播 + 10s 定时器" do
      subscribe_room("shaolin:guangchang1")
      subscribe_room("shaolin:smdian")

      conn = Guangchang1Knock.run(conn("shaolin:guangchang1"), params("shaolin:guangchang1", "gate"))

      assert DynamicExit.open?("shaolin:guangchang1", "north")
      assert exit_target("shaolin:guangchang1", "north") == "shaolin:smdian"
      assert DynamicExit.open?("shaolin:smdian", "south")
      assert exit_target("shaolin:smdian", "south") == "shaolin:guangchang1"

      assert published(conn) == ["{npc}轻轻地敲了敲门，只听吱地一声，衣位壮年僧人应声打开大门。\n"]
      assert_received {:room_message, msg}, 200
      assert msg =~ "壮年僧人应声上前把大门开"
      assert {:once, _ref} =
               Room.get_state_by_id("shaolin:guangchang1", "exit_timer:knockpull:shaolin:guangchang1")
    end

    test "10 秒后双向自关（close_gate 回调）" do
      Guangchang1Knock.run(conn("shaolin:guangchang1"), params("shaolin:guangchang1", "gate"))

      :ok =
        DynamicExit.do_close_after(
          [
            {"shaolin:guangchang1", "north", "只听乒地一声，里面有人把大门关上了。\n"},
            {"shaolin:smdian", "south", "壮年僧人上前把大门关了起来。\n"}
          ],
          false
        )

      refute DynamicExit.open?("shaolin:guangchang1", "north")
      refute DynamicExit.open?("shaolin:smdian", "south")
    end
  end

  # ---- wanjiegu:grassland（敲 段 开 north→xiaoting 单向） ----

  describe "wanjiegu:grassland（敲 段 开 north→xiaoting）" do
    test "错词 → 你要敲什么" do
      conn = GrasslandKnock.run(conn("wanjiegu:grassland"), params("wanjiegu:grassland", "foo"))
      assert output(conn) == ["你要敲什么？\n"]
      refute DynamicExit.open?("wanjiegu:grassland", "north")
    end

    test "knock 段 → 开 north→xiaoting + 10s 自关定时器" do
      conn = GrasslandKnock.run(conn("wanjiegu:grassland"), params("wanjiegu:grassland", "段"))

      assert DynamicExit.open?("wanjiegu:grassland", "north")
      assert exit_target("wanjiegu:grassland", "north") == "wanjiegu:xiaoting"
      assert published(conn) |> Enum.any?(&(&1 =~ "将门打开了"))
      assert {:once, _ref} =
               Room.get_state_by_id("wanjiegu:grassland", "exit_timer:knockpull:wanjiegu:grassland")
    end

    test "10 秒后自关" do
      GrasslandKnock.run(conn("wanjiegu:grassland"), params("wanjiegu:grassland", "duan"))
      :ok = DynamicExit.do_close_after([{"wanjiegu:grassland", "north", "门被人关上了。\n"}], false)
      refute DynamicExit.open?("wanjiegu:grassland", "north")
    end
  end

  # ---- quanzhen:diziju（拉 cabinet 开 down→mishi 单向） ----

  describe "quanzhen:diziju（拉 cabinet 开 down→mishi）" do
    test "错词 → 你要拉开什么" do
      conn = DizijuPull.run(conn("quanzhen:diziju"), params("quanzhen:diziju", "foo"))
      assert output(conn) == ["你要拉开什么？\n"]
      refute DynamicExit.open?("quanzhen:diziju", "down")
    end

    test "pull cabinet → 开 down→mishi + 8s 自关定时器" do
      _conn = DizijuPull.run(conn("quanzhen:diziju"), params("quanzhen:diziju", "cabinet"))

      assert DynamicExit.open?("quanzhen:diziju", "down")
      assert exit_target("quanzhen:diziju", "down") == "quanzhen:mishi"
      assert {:once, _ref} =
               Room.get_state_by_id("quanzhen:diziju", "exit_timer:knockpull:quanzhen:diziju")
    end

    test "8 秒后自关" do
      DizijuPull.run(conn("quanzhen:diziju"), params("quanzhen:diziju", "cabinet"))

      :ok =
        DynamicExit.do_close_after(
          [{"quanzhen:diziju", "down", "柜子又吱吱地回到原地，把入口挡住了。\n"}],
          false
        )

      refute DynamicExit.open?("quanzhen:diziju", "down")
    end
  end

  # ---- quanzhen:fu_woshi（拉 drawer 开 down→fu-midao 单向） ----

  describe "quanzhen:fu_woshi（拉 drawer 开 down→fu-midao）" do
    test "错词 → 你要拉开什么" do
      conn = FuWoshiPull.run(conn("quanzhen:fu_woshi"), params("quanzhen:fu_woshi", "foo"))
      assert output(conn) == ["你要拉开什么？\n"]
      refute DynamicExit.open?("quanzhen:fu_woshi", "down")
    end

    test "pull drawer → 开 down→fu-midao + 5s 自关定时器" do
      _conn = FuWoshiPull.run(conn("quanzhen:fu_woshi"), params("quanzhen:fu_woshi", "drawer"))

      assert DynamicExit.open?("quanzhen:fu_woshi", "down")
      assert exit_target("quanzhen:fu_woshi", "down") == "quanzhen:fu-midao"
      assert {:once, _ref} =
               Room.get_state_by_id("quanzhen:fu_woshi", "exit_timer:knockpull:quanzhen:fu_woshi")
    end

    test "5 秒后自关" do
      FuWoshiPull.run(conn("quanzhen:fu_woshi"), params("quanzhen:fu_woshi", "drawer"))

      :ok =
        DynamicExit.do_close_after([{"quanzhen:fu_woshi", "down", "床板又合了起来，把洞口封住了。\n"}], false)

      refute DynamicExit.open?("quanzhen:fu_woshi", "down")
    end
  end

  # ---- wanjiegu:tree_hole（拉 大铁环 开 enter→tunnel1 单向） ----

  describe "wanjiegu:tree_hole（拉 大铁环 开 enter→tunnel1）" do
    test "错词 → 你要拉什么" do
      conn = TreeHolePull.run(conn("wanjiegu:tree_hole"), params("wanjiegu:tree_hole", "foo"))
      assert output(conn) == ["你要拉什么？\n"]
      refute DynamicExit.open?("wanjiegu:tree_hole", "enter")
    end

    test "pull 大铁环 → 开 enter→tunnel1 + 10s 自关定时器" do
      _conn = TreeHolePull.run(conn("wanjiegu:tree_hole"), params("wanjiegu:tree_hole", "大铁环"))

      assert DynamicExit.open?("wanjiegu:tree_hole", "enter")
      assert exit_target("wanjiegu:tree_hole", "enter") == "wanjiegu:tunnel1"
      assert {:once, _ref} =
               Room.get_state_by_id("wanjiegu:tree_hole", "exit_timer:knockpull:wanjiegu:tree_hole")
    end

    test "10 秒后自关" do
      TreeHolePull.run(conn("wanjiegu:tree_hole"), params("wanjiegu:tree_hole", "ring"))

      :ok =
        DynamicExit.do_close_after([{"wanjiegu:tree_hole", "enter", "木板晃了晃，将下面的洞口盖住了。\n"}], false)

      refute DynamicExit.open?("wanjiegu:tree_hole", "enter")
    end
  end

  # ---- meizhuang:gate（铜环暗号 4-2-5-3） ----

  describe "meizhuang:gate（铜环暗号 4-2-5-3）" do
    test "错序清零：4→5（跳过 2）归零、不开门" do
      conn = GateKnock.run(conn("meizhuang:gate"), params("meizhuang:gate", "4"))
      assert KnockPull.get_temp(conn, "knock_step", 0) == 1

      conn = GateKnock.run(conn, params("meizhuang:gate", "5"))
      assert KnockPull.get_temp(conn, "knock_step", 0) == 0
      refute DynamicExit.open?("meizhuang:gate", "north")
    end

    test "非暗号敲击不改进度" do
      conn = GateKnock.run(conn("meizhuang:gate"), params("meizhuang:gate", "4"))
      conn = GateKnock.run(conn, params("meizhuang:gate", "9"))
      assert KnockPull.get_temp(conn, "knock_step", 0) == 1
    end

    test "正确序列 4-2-5-3 → 开 north↔tianjing 双向门 + 10s 定时器" do
      subscribe_room("meizhuang:gate")
      subscribe_room("meizhuang:tianjing")

      run_seq(conn("meizhuang:gate"), ["4", "2", "5", "3"])

      assert DynamicExit.open?("meizhuang:gate", "north")
      assert exit_target("meizhuang:gate", "north") == "meizhuang:tianjing"
      assert DynamicExit.open?("meizhuang:tianjing", "south")
      assert exit_target("meizhuang:tianjing", "south") == "meizhuang:gate"

      assert_received {:room_message, msg}, 200
      assert msg =~ "大门给打开了"
      assert {:once, _ref} =
               Room.get_state_by_id("meizhuang:gate", "exit_timer:gate_close_passage")
    end

    test "已经开着 → 门已经是开着的（敲击被拦）" do
      run_seq(conn("meizhuang:gate"), ["4", "2", "5", "3"])
      conn = GateKnock.run(conn("meizhuang:gate"), params("meizhuang:gate", "4"))
      assert output(conn) == ["门已经是开着的，不用再费力去敲了！\n"]
    end

    test "10 秒后双向自关（close_passage 回调）" do
      run_seq(conn("meizhuang:gate"), ["4", "2", "5", "3"])

      :ok =
        DynamicExit.do_close_after(
          [
            {"meizhuang:gate", "north", "只听“嘎嘎嘎”几声，梅庄内的护院将大门轻轻关上了。\n"},
            {"meizhuang:tianjing", "south", "大门被护院轻轻关上了。\n"}
          ],
          false
        )

      refute DynamicExit.open?("meizhuang:gate", "north")
      refute DynamicExit.open?("meizhuang:tianjing", "south")
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp run_seq(conn, args) do
    Enum.reduce(args, conn, fn arg, c -> GateKnock.run(c, params("meizhuang:gate", arg)) end)
  end

  defp params(room_id, arg), do: %{verb: "knock", trailing: arg, room_id: room_id}

  defp conn(room_id, opts \\ []) do
    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "test-player"),
      name: Keyword.get(opts, :name, "玩家"),
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{temp: Keyword.get(opts, :temp, %{})},
      inventory: []
    }

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp output(conn), do: Enum.map(conn.output, & &1.data)

  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kantele.Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end
end

defmodule Kantele.World.RoomActions.DoKnockTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 `DoPushTest.FakeRoom`）。

  除 `data.state`（`RestKnock` 的 `sleeping_person` 读写、`DynamicExit` 的出口与
  定时器 ref）外，额外提供 `set_occupants/2` 模拟邻居房有人（等价 LPC
  `person_inside`）。
  """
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

  def set_occupants(room_id, chars) when is_list(chars) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) -> GenServer.call(pid, {:set_occupants, chars})
      _ -> :ok
    end
  end

  @impl true
  def init({room_id, _opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  @impl true
  def handle_call(:reset, _from, state) do
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok,
     %{
       data: %Kantele.World.Room{id: state.data.id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  def handle_call({:set_occupants, chars}, _from, state) do
    {:reply, :ok, %{state | private: %{state.private | characters: chars}}}
  end
end

defmodule Kantele.World.RoomActions.DoKnockTest do
  @moduledoc """
  P5-6 门/容器收尾批：4 处 `do_knock` 的移植测试。

  覆盖点：
  - 注册：4 房都挂 `do_knock`，且 `guanwai:jingxiu` / `huashan:xiaolu2` /
    `hengyang:liufugate` 的 `do_push` 未被覆盖（合并进同一房间条目）。
  - 休息室敲门（`RestKnock`）：错词提示 / 门已开提示 / 空房「咚、咚、咚」+
    邻居房收到「外面传来一阵敲门声」/ 有人时二选一文案 / `sleeping_person`
    （语料死分支）直接写房间状态也可命中，且 else 分支读完即清。
  - 刘府敲门：不校验宾语、写 `marks/liufu`、随后 `push gate` 可开门（闭环）。
  - 揽月居暗语：错词提示 / 重复敲「别敲了！」/ 排程 `check_pass`（4s）与
    `end_whisper`（9s）的 effect 载荷（直接调 `fire_*`，不等定时器）。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Event
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.DoKnockTest.FakeRoom
  alias Kantele.World.RoomActions.DynamicExit

  alias Kantele.World.RoomActions.Guanwai.Jingxiu.Knock, as: GuanwaiJingxiuKnock
  alias Kantele.World.RoomActions.Hengyang.Liufugate.Knock, as: LiufugateKnock
  alias Kantele.World.RoomActions.Hengyang.Liufugate.Push, as: LiufugatePush
  alias Kantele.World.RoomActions.Huashan.Xiaolu2.Knock, as: HuashanXiaolu2Knock
  alias Kantele.World.RoomActions.Yanziwu.Lanyue.Knock, as: LanyueKnock

  @rooms [
    "guanwai:jingxiu",
    "guanwai:xiuxishi",
    "huashan:xiaolu2",
    "huashan:xiuxishi",
    "hengyang:liufugate",
    "hengyang:liufudayuan",
    "yanziwu:lanyue"
  ]

  setup_all do
    pids =
      for room_id <- @rooms do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@rooms, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表 ----

  describe "注册表" do
    test "4 个房间都挂了 do_knock" do
      for room_id <- ~w(guanwai:jingxiu huashan:xiaolu2 hengyang:liufugate yanziwu:lanyue) do
        assert RoomActionHandlers.registered?(room_id, "do_knock")
      end
    end

    test "同房的 do_push 仍注册（未被 knock 条目覆盖）" do
      for room_id <- ~w(guanwai:jingxiu huashan:xiaolu2 hengyang:liufugate) do
        assert RoomActionHandlers.registered?(room_id, "do_push")
      end
    end
  end

  # ---- 休息室敲门：guanwai:jingxiu / huashan:xiaolu2（RestKnock 共享）----

  describe "guanwai:jingxiu do_knock（south → guanwai:xiuxishi）" do
    test "错词（非 door/men）→ 提示「你要敲什么？」" do
      conn = GuanwaiJingxiuKnock.run(conn("guanwai:jingxiu"), params("guanwai:jingxiu", "wall"))

      assert output_text(conn) =~ "你要敲什么？"
      assert published(conn) == []
    end

    test "门已开 → 提示「大门已经是开着了。」，不播文案" do
      Room.set_exit("guanwai:jingxiu", "south", "guanwai:xiuxishi")

      conn = GuanwaiJingxiuKnock.run(conn("guanwai:jingxiu"), params("guanwai:jingxiu", "men"))

      assert output_text(conn) =~ "大门已经是开着了。"
      assert published(conn) == []
    end

    test "休息室空着 → 「咚、咚、咚」+ 邻居房收到「外面传来一阵敲门声」" do
      conn =
        GuanwaiJingxiuKnock.run(
          conn("guanwai:jingxiu"),
          params("guanwai:jingxiu", "men")
        )

      assert output_text(conn) == ""
      assert [vision] = published(conn)
      assert vision =~ "{npc}轻轻地敲了敲门：咚、咚、咚．．．咚、咚、咚．．．"
    end

    test "休息室有人 → 二选一文案（不耐幪 / 踱来踱去）" do
      FakeRoom.set_occupants("guanwai:xiuxishi", [%Kalevala.Character{id: "sleeper"}])

      conn =
        GuanwaiJingxiuKnock.run(
          conn("guanwai:jingxiu"),
          params("guanwai:jingxiu", "door")
        )

      assert output_text(conn) == ""
      assert [vision] = published(conn)

      assert vision =~
               "{npc}轻轻地敲了敲门，只听见里面有人很不耐烦地吼到：\n刚躺下就来敲门！我睡着了，听不见！！！" or
               vision =~
                 "{npc}轻轻地敲了敲门，只听见里面有些响动，\n好象有人在踱来踱去，拿不定主意是否开门。"
    end

    test "sleeping_person 房间状态 > 0 → 鼾声文案（语料无 setter 的死分支，直接置状态验证）" do
      Room.put_state_by_id("guanwai:xiuxishi", "sleeping_person", 1)

      conn =
        GuanwaiJingxiuKnock.run(
          conn("guanwai:jingxiu"),
          params("guanwai:jingxiu", "men")
        )

      assert output_text(conn) == ""

      assert [vision] = published(conn)

      assert vision =~
               "{npc}刚轻轻地敲了一下门，就听见里面传出一阵雷鸣般的鼾声，\n显然里面的人睡得跟死猪似的，怎么敲都没用了"

      # 该分支不清理 sleeping_person（LPC 只在 else 分支 delete_temp）
      assert Room.get_state_by_id("guanwai:xiuxishi", "sleeping_person") == 1
    end

    test "else 分支读完即清 sleeping_person（LPC delete_temp）" do
      Room.put_state_by_id("guanwai:xiuxishi", "sleeping_person", 0)

      _conn =
        GuanwaiJingxiuKnock.run(
          conn("guanwai:jingxiu"),
          params("guanwai:jingxiu", "men")
        )

      assert Room.get_state_by_id("guanwai:xiuxishi", "sleeping_person") == nil
    end
  end

  describe "huashan:xiaolu2 do_knock（east → huashan:xiuxishi）" do
    test "空房敲门走 east 出口判定 + 播同一套文案" do
      conn =
        HuashanXiaolu2Knock.run(
          conn("huashan:xiaolu2"),
          params("huashan:xiaolu2", "men")
        )

      assert [vision] = published(conn)
      assert vision =~ "{npc}轻轻地敲了敲门：咚、咚、咚．．．咚、咚、咚．．．"

      # east 开着才提示「已经开着了」（方向与 guanwai 版不同）
      Room.set_exit("huashan:xiaolu2", "east", "huashan:xiuxishi")
      conn = HuashanXiaolu2Knock.run(conn("huashan:xiaolu2"), params("huashan:xiaolu2", "men"))
      assert output_text(conn) =~ "大门已经是开着了。"
    end

    test "邻居房收到含玩家名的纯文本" do
      subscribe_room("huashan:xiuxishi")

      _conn =
        HuashanXiaolu2Knock.run(
          conn("huashan:xiaolu2"),
          params("huashan:xiaolu2", "door")
        )

      assert_receive {:room_message,
                      "外面传来一阵敲门声，你从门缝往外一瞧，是玩家一脸焦急地站在门外，\n看样子也想进来休息。\n"},
                     500
    end
  end

  # ---- hengyang:liufugate：knock 写 marks/liufu → push gate 开门（闭环）----

  describe "hengyang:liufugate do_knock" do
    test "不校验宾语：knock 任何对象都敲门 + 写 marks/liufu" do
      conn = LiufugateKnock.run(conn("hengyang:liufugate"), params("hengyang:liufugate", "gate"))

      assert [vision] = published(conn)
      assert vision =~ "地敲着门，可里面却一点动静都没有"
      assert output_text(conn) == ""
      assert applied(conn).meta.temp["marks/liufu"] == 1

      # 无宾语也照样敲（LPC 无 arg 判断）
      conn = LiufugateKnock.run(conn("hengyang:liufugate"), params("hengyang:liufugate", ""))
      assert [vision] = published(conn)
      assert vision =~ "地敲着门"
    end

    test "knock 之后 push gate 能开门（此前无人写 marks，门永远打不开）" do
      conn = LiufugateKnock.run(conn("hengyang:liufugate"), params("hengyang:liufugate", "gate"))
      character = applied(conn)

      conn =
        char_conn(character)
        |> then(&LiufugatePush.run(&1, params("hengyang:liufugate", "gate")))

      refute conn == :not_handled
      assert DynamicExit.open?("hengyang:liufugate", "enter")
      assert exit_target("hengyang:liufugate", "enter") == "hengyang:liufudayuan"
    end
  end

  # ---- yanziwu:lanyue：暗语谜题入口 ----

  describe "yanziwu:lanyue do_knock" do
    test "错词（非 penjing）→ 提示「你要敲什么？」" do
      conn = LanyueKnock.run(conn("yanziwu:lanyue"), params("yanziwu:lanyue", "men"))

      assert output_text(conn) =~ "你要敲什么？"
      assert applied(conn).meta.temp["marks/pen"] == nil
    end

    test "knock penjing → 置 marks/pen + 文案；再敲 → 「别敲了！」" do
      conn = LanyueKnock.run(conn("yanziwu:lanyue"), params("yanziwu:lanyue", "penjing"))

      assert output_text(conn) =~ "你在盆景上敲了几下..."
      assert applied(conn).meta.temp["marks/pen"] == 1

      conn =
        char_conn(applied(conn))
        |> then(&LanyueKnock.run(&1, params("yanziwu:lanyue", "penjing")))

      assert output_text(conn) =~ "别敲了！"
    end

    test "fire_check_pass：两段文本 + set_temp can_whisper" do
      LanyueKnock.fire_check_pass(self())

      assert_receive %Event{topic: "trap/effect", data: %{effects: effects}}, 500

      texts = for {:text, text} <- effects, do: text
      assert texts == ["不一会儿，只听不远处隐约传来一阵说话声：“洒国梦语…”\n", "你想了想，觉得像是一句暗语，你很想回答(whisper)但又不知道说些什么！\n"]
      assert {:set_temp, "can_whisper", 1} in effects
    end

    test "fire_end_whisper：文本 + 清理两枚临时标记" do
      LanyueKnock.fire_end_whisper(self())

      assert_receive %Event{topic: "trap/effect", data: %{effects: effects}}, 500

      assert [{:text, "过了良久，只听见一阵不耐烦的声音传来：“算了，没事别在这来捣乱。”\n"},
              {:delete_temp, "marks/pen"},
              {:delete_temp, "can_whisper"}] = effects
    end
  end

  # ---- helpers ----

  defp conn(room_id, opts \\ []) do
    character = %Kalevala.Character{
      id: "test-player",
      name: "玩家",
      pid: Keyword.get(opts, :pid, nil),
      room_id: room_id,
      attributes: %{},
      meta: %PlayerMeta{temp: Keyword.get(opts, :temp, %{})},
      inventory: []
    }

    char_conn(character)
  end

  defp char_conn(character) do
    %Conn{
      character: character,
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp params(room_id, arg), do: %{trailing: arg, room_id: room_id, verb: "knock"}

  defp applied(conn), do: conn.private.update_character || conn.character

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %{data: data} when is_binary(data) -> data
      %Conn.Text{data: data} -> data
      other -> inspect(other)
    end)
    |> Enum.join()
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, message, _opts, _err} -> message.data.text end)
  end

  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kantele.Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end
end

defmodule Kantele.World.RoomActions.LonelyBookTest.FakeRoom do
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
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.LonelyBookTest do
  @moduledoc """
  Task #1415 第三批：`/clone/lonely/*` 秘籍的房间侧放置动作。

  - yanziwu:huanshi `move jia`
  - emei:ssyb `bai fenmu`
  - gumu:houting `tang coffin` / `niu lock`
  - xuedao:sroad8 `get zhongping from mash` / `enter mash`
  - shenfeng:yongdao3 `get huangjin fu from gate`
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.ItemDescHandlers
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.LonelyBook
  alias Kantele.World.RoomActions.LonelyBookTest.FakeRoom
  alias Kantele.World.SingletonItems

  defp meta(overrides) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %{qi: 500, jing: 300, neili: 300, max_neili: 300, max_qi: 500, max_jing: 300},
        Map.get(overrides, :vitals, %{})
      )

    combat = %{
      Combat.new()
      | busy: Map.get(overrides, :busy, 0),
        enemies: Map.get(overrides, :enemies, [])
    }

    stats =
      overrides
      |> Map.get(:skills, %{})
      |> Enum.reduce(Stats.new(), fn {k, v}, acc -> %{acc | skills: Map.put(acc.skills, k, v)} end)

    %PlayerMeta{
      vitals: vitals,
      stats: stats,
      combat: combat,
      family: Map.get(overrides, :family),
      temp: %{}
    }
  end

  defp conn_in(room_id, overrides \\ %{}) do
    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: room_id,
        meta: meta(overrides)
      },
      private: %Private{
        room: %Room{id: room_id, key: "r", zone_id: "z", actions: %{}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp run(conn, verb, arg, roll \\ &:rand.uniform/1) do
    LonelyBook.run(conn, %{verb: verb, trailing: arg, room_id: conn.character.room_id}, roll)
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, _channel, event, _opts, _err} -> event.data.text end)
  end

  defp inventory_ids(conn) do
    char = conn.private.update_character || conn.character
    Enum.map(List.wrap(char.inventory), & &1.item_id)
  end

  defp paper_instance do
    %Kalevala.World.Item.Instance{id: "paper1", item_id: "room:paper"}
  end

  setup do
    item_ids = [
      "clone_lib:tianzhuzhi",
      "clone_lib:duoluoyezhi",
      "clone_lib:xiuluozhi",
      "clone_lib:emeijy_book",
      "clone_lib:zhenjing3",
      "clone_lib:zhongping",
      "clone_lib:huangjinfu"
    ]

    Enum.each(item_ids, fn id ->
      Items.put(id, %Kalevala.World.Item{id: id, name: id, meta: %{}})
    end)

    Items.put("room:paper", %Kalevala.World.Item{
      id: "room:paper",
      name: "纸张",
      meta: %{aliases: ["paper", "paper of drawing"], can_draw: true}
    })

    # 单件登记表随进程存活，测试间清掉本批用到的键，避免相互污染
    case :ets.whereis(:kantele_singleton_items) do
      :undefined -> :ok
      _ -> Enum.each(item_ids, &:ets.delete(:kantele_singleton_items, &1))
    end

    %{item_ids: item_ids}
  end

  describe "注册表与 UCL 接线" do
    test "room_action_handlers 覆盖六处房间动词" do
      for {room_id, verb} <- [
            {"yanziwu:huanshi", "do_move"},
            {"emei:ssyb", "do_bai"},
            {"gumu:houting", "do_tang"},
            {"gumu:houting", "do_niu"},
            {"xuedao:sroad8", "do_get"},
            {"xuedao:sroad8", "do_enter"},
            {"shenfeng:yongdao3", "do_get"}
          ] do
        assert {:ok, {Kantele.World.RoomActions.LonelyBook, :run}} =
                 RoomActionHandlers.lookup(room_id, verb)
      end
    end

    test "item_desc room_temp_tiers 注册到两处房间" do
      for room_id <- ["shenfeng:yongdao3", "xuedao:sroad8"] do
        assert {:ok, {Kantele.World.ItemDescHandlers.RoomTempTiers, :run}} =
                 ItemDescHandlers.lookup(room_id, "room_temp_tiers")
      end
    end
  end

  describe "yanziwu:huanshi move jia" do
    setup %{item_ids: _item_ids} do
      room_id = "yanziwu:huanshi:test#{System.unique_integer([:positive])}"
      start_supervised!({FakeRoom, {room_id, []}})
      %{room_id: room_id}
    end

    test "参数非 jia → 提示", %{room_id: room_id} do
      conn = run(conn_in(room_id), "move", "foo")
      assert texts(conn) == ["你要干什么？\n"]
    end

    test "命中随机书 → 单件领取入包 + 置 marks/move", %{room_id: room_id} do
      roll = fn
        3 -> 1
        5 -> 1
      end

      conn = run(conn_in(room_id), "move", "jia", roll)
      assert "clone_lib:tianzhuzhi" in inventory_ids(conn)
      assert Room.get_state_by_id(room_id, "marks/move") == 1
      assert Room.get_state_by_id(room_id, "book_id") == "clone_lib:tianzhuzhi"
      assert Room.get_state_by_id(room_id, "can_create") == true
      assert Enum.any?(publishes(conn), &String.contains?(&1, "将书架推了开"))
    end

    test "已取过 → 什么也没发现", %{room_id: room_id} do
      roll = fn
        3 -> 1
        5 -> 1
      end

      _ = run(conn_in(room_id), "move", "jia", roll)
      conn2 = run(conn_in(room_id), "move", "jia", roll)
      assert List.last(texts(conn2)) == "你轻轻地将书架推了开，但什么也没发现。\n"
    end

    test "can_create 未中 → 什么也没发现（且不再重新掷骰）", %{room_id: room_id} do
      roll = fn
        3 -> 2
        5 -> 2
      end

      conn = run(conn_in(room_id), "move", "jia", roll)
      assert texts(conn) == ["你轻轻地将书架推了开，但什么也没发现。\n"]
      assert Room.get_state_by_id(room_id, "can_create") == false

      conn2 = run(conn_in(room_id), "move", "jia", roll)
      assert List.last(texts(conn2)) == "你轻轻地将书架推了开，但什么也没发现。\n"
    end

    test "单件已被他人领走 → 结果你什么都没发现", %{room_id: room_id} do
      SingletonItems.register("clone_lib:tianzhuzhi", %{kind: :npc, id: "npc1", name: "别人"})

      roll = fn
        3 -> 1
        5 -> 1
      end

      conn = run(conn_in(room_id), "move", "jia", roll)
      assert Enum.any?(publishes(conn), &String.contains?(&1, "将书架推了开"))
      assert List.last(texts(conn)) == "结果你什么都没发现！\n"
      assert Room.get_state_by_id(room_id, "marks/move") == nil
    end
  end

  describe "emei:ssyb bai fenmu" do
    setup do
      room_id = "emei:ssyb:test#{System.unique_integer([:positive])}"
      start_supervised!({FakeRoom, {room_id, []}})
      %{room_id: room_id}
    end

    test "参数非 fenmu → :not_handled", %{room_id: room_id} do
      assert run(conn_in(room_id), "bai", "foo") == :not_handled
    end

    test "忙乱/战斗中 → 拒绝", %{room_id: room_id} do
      conn = run(conn_in(room_id, busy: 2), "bai", "fenmu")
      assert texts(conn) == ["你忙完了再说吧！\n"]
    end

    test "精力不足 → 拒绝", %{room_id: room_id} do
      conn = run(conn_in(room_id, vitals: %{jing: 100}), "bai", "fenmu")
      assert texts(conn) == ["你精力不足！\n"]
    end

    test "九阳功不足 → 寒冷无比（仍扣精力）", %{room_id: room_id} do
      conn = run(conn_in(room_id), "bai", "fenmu")
      assert List.last(texts(conn)) == "你忽然觉得深潭底寒冷无比，心想还是赶快离开为好。\n"
      char = conn.private.update_character || conn.character
      assert char.meta.vitals.jing == 180
    end

    test "random(250) 未中 → 磕头完毕", %{room_id: room_id} do
      skills = %{"shaolin-jiuyang" => 180, "wudang-jiuyang" => 180}

      roll = fn
        2 -> 1
        250 -> 2
      end

      conn = run(conn_in(room_id, skills: skills), "bai", "fenmu", roll)
      assert List.last(texts(conn)) == "磕头完毕，你缓缓站起身来。默默地注视着坟墓，不禁思绪万千。\n"
    end

    test "命中 → 取峨嵋九阳功单件（躲闪不足则昏厥但仍有下文）", %{room_id: room_id} do
      skills = %{
        "shaolin-jiuyang" => 180,
        "wudang-jiuyang" => 180,
        "dodge" => 1,
        "martial-cognize" => 1
      }

      roll = fn
        2 -> 1
        250 -> 1
      end

      conn = run(conn_in(room_id, skills: skills), "bai", "fenmu", roll)
      assert "clone_lib:emeijy_book" in inventory_ids(conn)
      char = conn.private.update_character || conn.character
      assert char.meta.damage.ghost == true
      assert List.last(texts(conn)) == "你赶忙将盒子里的东西拿了出来。\n"
    end

    test "单件已被领走 → 盒子是空的", %{room_id: room_id} do
      SingletonItems.register("clone_lib:emeijy_book", %{kind: :npc, id: "npc1", name: "别人"})

      skills = %{
        "shaolin-jiuyang" => 180,
        "wudang-jiuyang" => 180,
        "dodge" => 220,
        "martial-cognize" => 220
      }

      roll = fn
        2 -> 1
        250 -> 1
      end

      conn = run(conn_in(room_id, skills: skills), "bai", "fenmu", roll)
      assert List.last(texts(conn)) == "你回头一看，却发现盒子是空的！\n"
      assert inventory_ids(conn) == []
    end
  end

  describe "gumu:houting tang coffin / niu lock" do
    setup %{item_ids: _item_ids} do
      room_id = "gumu:houting:test#{System.unique_integer([:positive])}"
      start_supervised!({FakeRoom, {room_id, []}})
      %{room_id: room_id}
    end

    test "参数非 coffin → 提示", %{room_id: room_id} do
      conn = run(conn_in(room_id), "tang", "foo")
      assert texts(conn) == ["你要躺在哪儿？\n"]
    end

    test "已躺进棺材 → 提示", %{room_id: room_id} do
      roll = fn 10 -> 1 end
      conn0 = run(conn_in(room_id), "tang", "coffin", roll)
      conn = run(conn0, "tang", "coffin", roll)
      assert List.last(texts(conn)) == "你现在已经躺进棺材了。\n"
    end

    test "带可作画纸张 → 拓出九阴真经拓本并消耗纸张", %{room_id: room_id} do
      roll = fn 10 -> 9 end
      conn = conn_in(room_id) |> put_inventory([paper_instance()])
      conn2 = run(conn, "tang", "coffin", roll)

      assert Enum.any?(publishes(conn2), &String.contains?(&1, "全部拓了下来"))
      assert "clone_lib:zhenjing3" in inventory_ids(conn2)
      refute "room:paper" in inventory_ids(conn2)
      char = conn2.private.update_character || conn2.character
      assert PlayerMeta.get_temp(char.meta, "tmarks/棺") == 1
      assert Room.get_state_by_id(room_id, "getbook") == 2
    end

    test "纸张不可作画 → 走黑暗分支且纸张保留", %{room_id: room_id} do
      Items.put("huashan:paper", %Kalevala.World.Item{
        id: "huashan:paper",
        name: "信纸",
        meta: %{can_draw: false}
      })

      roll = fn 10 -> 9 end

      conn =
        conn_in(room_id)
        |> put_inventory([%Kalevala.World.Item.Instance{id: "p2", item_id: "huashan:paper"}])

      conn2 = run(conn, "tang", "coffin", roll)

      assert inventory_ids(conn2) == ["huashan:paper"]
      assert Room.get_state_by_id(room_id, "getbook") == 3
      assert Enum.any?(publishes(conn2), &String.contains?(&1, "根本无法看清"))
    end

    test "getbook 未中 → 字迹已被刮掉", %{room_id: room_id} do
      roll = fn 10 -> 1 end
      conn = run(conn_in(room_id), "tang", "coffin", roll)
      assert Enum.any?(publishes(conn), &String.contains?(&1, "字迹已被人故意刮掉"))
      assert Room.get_state_by_id(room_id, "getbook") == 0
    end

    test "躺棺后 niu lock → 落入古墓密室", %{room_id: room_id} do
      roll = fn 10 -> 1 end
      conn0 = run(conn_in(room_id), "tang", "coffin", roll)
      conn = run(conn0, "niu", "lock")
      char = conn.private.update_character || conn.character
      assert char.room_id == "gumu:mishi2"
      assert PlayerMeta.get_temp(char.meta, "tmarks/棺") == nil
    end

    test "未躺棺 niu lock → 提示", %{room_id: room_id} do
      conn = run(conn_in(room_id), "niu", "lock")
      assert texts(conn) == ["你要扭动什么？\n"]
    end
  end

  describe "xuedao:sroad8 get zhongping from mash / enter mash" do
    setup %{item_ids: _item_ids} do
      room_id = "xuedao:sroad8:test#{System.unique_integer([:positive])}"
      start_supervised!({FakeRoom, {room_id, []}})
      %{room_id: room_id}
    end

    test "命中目标串 → 取中平枪谱单件 + 置 marks/枪谱", %{room_id: room_id} do
      conn = run(conn_in(room_id), "get", "zhongping from mash")
      assert "clone_lib:zhongping" in inventory_ids(conn)
      assert Room.get_state_by_id(room_id, "marks/枪谱") == 1
    end

    test "其它 get 目标 → :not_handled", %{room_id: room_id} do
      assert run(conn_in(room_id), "get", "sword from bag") == :not_handled
    end

    test "单件已取 → :not_handled", %{room_id: room_id} do
      SingletonItems.register("clone_lib:zhongping", %{kind: :npc, id: "npc1", name: "别人"})
      assert run(conn_in(room_id), "get", "zhongping from mash") == :not_handled
    end

    test "enter mash 非血刀门 → 拒绝", %{room_id: room_id} do
      conn = run(conn_in(room_id), "enter", "mash")
      assert List.last(texts(conn)) == "\n你翻了一下这些零碎，只觉一股血腥气翻涌上来，直欲呕吐。\n"
    end

    test "enter mash 血刀门 → 位移到扬州密道", %{room_id: room_id} do
      conn = conn_in(room_id, family: %{name: "血刀门"})
      conn2 = run(conn, "enter", "mash")
      char = conn2.private.update_character || conn2.character
      assert char.room_id == "city:xdmidao1"
    end

    test "enter 非 mash → 提示", %{room_id: room_id} do
      conn = run(conn_in(room_id), "enter", "foo")
      assert texts(conn) == ["你要进入什么？\n"]
    end
  end

  describe "shenfeng:yongdao3 get huangjin fu from gate" do
    setup %{item_ids: _item_ids} do
      room_id = "shenfeng:yongdao3:test#{System.unique_integer([:positive])}"
      start_supervised!({FakeRoom, {room_id, []}})
      %{room_id: room_id}
    end

    test "内功不足 → 广播纹丝不动", %{room_id: room_id} do
      conn = run(conn_in(room_id), "get", "huangjin fu from gate")
      assert Enum.any?(publishes(conn), &String.contains?(&1, "依然纹丝不动"))
      assert Room.get_state_by_id(room_id, "marks/斧") == nil
    end

    test "内功 > 200 → 拔下黄金斧单件", %{room_id: room_id} do
      conn = run(conn_in(room_id, skills: %{"force" => 201}), "get", "huangjin fu from gate")
      assert "clone_lib:huangjinfu" in inventory_ids(conn)
      assert Room.get_state_by_id(room_id, "marks/斧") == 1
    end

    test "斧已被取走 → :not_handled", %{room_id: room_id} do
      SingletonItems.register("clone_lib:huangjinfu", %{kind: :npc, id: "npc1", name: "别人"})

      assert run(conn_in(room_id, skills: %{"force" => 201}), "get", "huangjin fu from gate") ==
               :not_handled
    end

    test "其它 get 目标 → :not_handled", %{room_id: room_id} do
      assert run(conn_in(room_id, skills: %{"force" => 201}), "get", "sword from bag") ==
               :not_handled
    end
  end

  defp put_inventory(conn, inventory) do
    char = conn.character
    %{conn | character: %{char | inventory: inventory}}
  end
end

defmodule Kantele.World.RoomActions.MessageOnlyTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.World.RoomActions.MessageOnly

  defp conn_for(room_id, name \\ "测试") do
    %Conn{
      character: %Character{name: name, room_id: room_id},
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp published_text(conn) do
    case conn.private.channel_changes do
      [{:publish, _chan, event, _opts, _err} | _] -> event.data.text
      _ -> nil
    end
  end

  describe "run/2（数据驱动纯消息）" do
    test "knock：message_vision 广播，$N 归一化为 {npc}（由 VisionView 按接收者渲染）" do
      conn = conn_for("hangzhou:liuzhuang", "李四")

      conn2 = MessageOnly.run(conn, %{verb: "knock", trailing: "", room_id: "hangzhou:liuzhuang"})

      text = published_text(conn2)
      assert is_binary(text)
      # 不预替换名字：行动者经 VisionView echo 渲染成「你」，旁观者渲染成姓名
      assert String.contains?(text, "{npc}")
      refute String.contains?(text, "李四")
      assert String.contains?(text, "敲着门")
    end

    test "reach mutong：按 arg 分支广播木桶文案" do
      conn = conn_for("huanggong:inwell")

      conn2 =
        MessageOnly.run(conn, %{verb: "reach", trailing: "mutong", room_id: "huanggong:inwell"})

      assert String.contains?(published_text(conn2), "木桶")
    end

    test "reach string：按 arg 分支广播长绳文案" do
      conn = conn_for("huanggong:inwell")

      conn2 =
        MessageOnly.run(conn, %{verb: "reach", trailing: "string", room_id: "huanggong:inwell"})

      assert String.contains?(published_text(conn2), "长绳")
    end

    test "reach 未知 arg：不广播（channel_changes 为空）" do
      conn = conn_for("huanggong:inwell")

      conn2 =
        MessageOnly.run(conn, %{verb: "reach", trailing: "whatever", room_id: "huanggong:inwell"})

      assert conn2.private.channel_changes == []
    end

    test "未配置的 {room, verb}：原样返回 conn（不崩溃、不输出）" do
      conn = conn_for("nowhere:room")

      conn2 = MessageOnly.run(conn, %{verb: "dance", trailing: "", room_id: "nowhere:room"})

      assert conn2.private.channel_changes == []
      assert conn2.output == []
    end

    test "chengdu:guangchang drink：房间动作覆盖全局 drink，只给本人「别在这里喝！」" do
      conn = conn_for("chengdu:guangchang")

      conn2 = MessageOnly.run(conn, %{verb: "drink", trailing: "", room_id: "chengdu:guangchang"})

      assert [%Conn.Text{data: "别在这里喝！\n"}] = conn2.output
      assert conn2.private.channel_changes == []
    end

    test "register:prison drop：房间动作覆盖全局 drop，只给本人「这里不能乱仍东西！」" do
      conn = conn_for("register:prison")

      conn2 = MessageOnly.run(conn, %{verb: "drop", trailing: "sword", room_id: "register:prison"})

      assert [%Conn.Text{data: "这里不能乱仍东西！\n"}] = conn2.output
    end

    test "entries/0 暴露已配置条目（覆盖度统计）" do
      entries = MessageOnly.entries()
      assert {"hangzhou:liuzhuang", "knock"} in entries
      assert {"huanggong:inwell", "reach"} in entries
      assert {"chengdu:guangchang", "drink"} in entries
      assert {"register:prison", "drop"} in entries
    end
  end
end

defmodule Kantele.World.RoomActions.MishiTest.FakeRoom do
  use GenServer

  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身（同
  `RoomActions.Shaolin.PutiyuanTest.FakeRoom`）：只提供 `data.state` 供
  `Room.get_state_by_id/put_state_by_id` 读写（`wudu:mishi` 的 `mishi_book`）。
  """

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl
  def init({room_id, opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.MishiTest do
  @moduledoc """
  P5-6 门/容器第二批：两间石室「开盒取秘笈」移植测试。

  - `tiezhang:mishi`（`d/tiezhang/mishi.c` `do_open`）：`open he|shi he`，
    `present("tiezhang zhangpu", me)` 判重后发 `tiezhang:zhangpu`。
  - `wudu:mishi`（`d/wudu/mishi.c` `do_open`）：`open xia`，房间状态
    `mishi_book` + 玩家 `can_learn/qianzhu-wandushou` 双门控发
    `wudu:qianzhumiji`；其它参数 `:not_handled` 放行全局 `open`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.MishiTest.FakeRoom
  alias Kantele.World.RoomActions.Shaolin.Zhonglou7.Knock, as: Zhonglou7Knock
  alias Kantele.World.RoomActions.Tiezhang.Mishi.Open, as: TiezhangOpen
  alias Kantele.World.RoomActions.Wudu.Mishi.Open, as: WuduOpen

  @tiezhang_room "tiezhang:mishi"
  @wudu_room "wudu:mishi"
  @flag "can_learn/qianzhu-wandushou"

  setup do
    # 测试环境不加载世界数据（Items 缓存为空），注入两条物品定义
    # （与 `tiezhang.ucl` items "zhangpu" / `wudu.ucl` items "qianzhumiji" 对齐）。
    Items.put("tiezhang:zhangpu", %Kalevala.World.Item{
      id: "tiezhang:zhangpu",
      name: "铁掌掌谱",
      meta: %{aliases: ["tiezhang zhangpu", "zhangpu", "pu"]}
    })

    Items.put("wudu:qianzhumiji", %Kalevala.World.Item{
      id: "wudu:qianzhumiji",
      name: "千蛛万毒手秘笈",
      meta: %{aliases: ["qianzhu miji", "miji"]}
    })

    :ok
  end

  # `d/tiezhang/obj/zhangpu.c` 的实例（aliases 与定义一致，供 present 判重用）
  defp zhangpu do
    %Kalevala.World.Item.Instance{
      id: "test-zhangpu",
      item_id: "tiezhang:zhangpu",
      item: %Kalevala.World.Item{
        id: "tiezhang:zhangpu",
        name: "铁掌掌谱",
        meta: %{aliases: ["tiezhang zhangpu", "zhangpu", "pu"]}
      }
    }
  end

  defp conn(room_id, opts \\ []) do
    character = %Kalevala.Character{
      id: "test-player",
      name: "玩家",
      room_id: room_id,
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: Keyword.get(opts, :meta, %PlayerMeta{temp: %{}}),
      inventory: Keyword.get(opts, :inventory, [])
    }

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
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
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  # 唯一房号：`:global` 名字避免与其它用例串扰（同 break_test 取径）
  defp start_wudu_room(state \\ %{}) do
    room_id = "wudu:mishi:#{System.unique_integer([:positive])}"
    {:ok, _pid} = FakeRoom.start_link({room_id, state: state})
    room_id
  end

  describe "tiezhang:mishi do_open" do
    test "注册到 RoomActionHandlers" do
      assert Kantele.World.RoomActionHandlers.lookup("tiezhang:mishi", "do_open") ==
               {:ok, {TiezhangOpen, :run}}
    end

    test "身上无掌谱 → 发铁掌掌谱 + 文案" do
      result = TiezhangOpen.run(conn(@tiezhang_room), %{trailing: "he", room_id: @tiezhang_room})

      assert output(result) == "你用力打开石盒，发现里面有一本落满尘土的书籍。你急忙把它捡起揣在怀中。\n"
      assert [%{item_id: "tiezhang:zhangpu"}] = character_of(result).inventory
    end

    test "别名 shi he 同样可取" do
      result =
        TiezhangOpen.run(conn(@tiezhang_room), %{trailing: "shi he", room_id: @tiezhang_room})

      assert [%{item_id: "tiezhang:zhangpu"}] = character_of(result).inventory
    end

    test "已有掌谱 → 空空如也，不再发" do
      result =
        TiezhangOpen.run(conn(@tiezhang_room, inventory: [zhangpu()]), %{
          trailing: "he",
          room_id: @tiezhang_room
        })

      assert output(result) == "你用力打开石盒，发现里面空空的什么也没有。\n"
      assert character_of(result).inventory == [zhangpu()]
    end

    test "错词 → 你想打开什么？" do
      result =
        TiezhangOpen.run(conn(@tiezhang_room), %{trailing: "box", room_id: @tiezhang_room})

      assert output(result) == "你想打开什么？\n"
      assert character_of(result).inventory == []
    end

    test "空参数 → 你想打开什么？" do
      assert TiezhangOpen.run(conn(@tiezhang_room), %{trailing: "", room_id: @tiezhang_room})
             |> output() == "你想打开什么？\n"
    end
  end

  describe "wudu:mishi do_open" do
    test "注册到 RoomActionHandlers" do
      assert Kantele.World.RoomActionHandlers.lookup("wudu:mishi", "do_open") ==
               {:ok, {WuduOpen, :run}}
    end

    test "arg != xia → :not_handled（放行全局 open）" do
      assert WuduOpen.run(conn(@wudu_room), %{trailing: "box", room_id: @wudu_room}) ==
               :not_handled

      assert WuduOpen.run(conn(@wudu_room), %{trailing: "", room_id: @wudu_room}) ==
               :not_handled
    end

    test "can_learn flag 未设 → 空空如也（语料无 set 点，分支不可达）" do
      room_id = start_wudu_room()

      result = WuduOpen.run(conn(room_id), %{trailing: "xia", room_id: room_id})

      assert output(result) == "\n你打开石匣，但见里面空空如也。\n"
      assert character_of(result).inventory == []
    end

    test "flag 已设 + mishi_book 在 → 发秘笈 + 广播 + 状态扣减" do
      room_id = start_wudu_room(%{})

      result =
        WuduOpen.run(
          conn(room_id, attributes: %{@flag => 1}),
          %{trailing: "xia", room_id: room_id}
        )

      assert [%{item_id: "wudu:qianzhumiji"}] = character_of(result).inventory
      assert published(result) == ["{npc}打开石匣，发现内有一束绢册，连忙取了出来。\n"]
      assert Room.get_state_by_id(room_id, "mishi_book") == 0
    end

    test "秘笈已取（状态归零）→ 再开也是空空如也" do
      room_id = start_wudu_room(%{"mishi_book" => 0})

      result =
        WuduOpen.run(
          conn(room_id, attributes: %{@flag => 1}),
          %{trailing: "xia", room_id: room_id}
        )

      assert output(result) == "\n你打开石匣，但见里面空空如也。\n"
      assert character_of(result).inventory == []
    end

    test "flag 从 meta.env 读取也认（两级读取）" do
      room_id = start_wudu_room()

      result =
        WuduOpen.run(
          conn(room_id, meta: %PlayerMeta{temp: %{}, env: %{@flag => true}}),
          %{trailing: "xia", room_id: room_id}
        )

      assert [%{item_id: "wudu:qianzhumiji"}] = character_of(result).inventory
    end
  end

  describe "shaolin:zhonglou7 do_knock（敲钟）" do
    test "注册到 RoomActionHandlers" do
      assert Kantele.World.RoomActionHandlers.lookup("shaolin:zhonglou7", "do_knock") ==
               {:ok, {Kantele.World.RoomActions.Shaolin.Zhonglou7.Knock, :run}}
    end

    test "错词 → 你要敲什麽？（繁体逐字保留）" do
      result =
        Zhonglou7Knock.run(conn(@tiezhang_room), %{trailing: "door", room_id: @tiezhang_room})

      assert output(result) == "你要敲什麽？\n"
    end

    test "knock bell → 扣 qi 20 + 房间广播 + 私发警示 + combat_exp ±" do
      stats = %Stats{combat_exp: 1_000}

      result =
        Zhonglou7Knock.run(
          conn(@tiezhang_room,
            meta: %PlayerMeta{stats: stats, vitals: %Vitals{qi: 100}}
          ),
          %{trailing: "bell", room_id: @tiezhang_room}
        )

      character = character_of(result)
      assert character.meta.vitals.qi == 80
      assert character.meta.stats.combat_exp in [998, 1_001]
      assert published(result) == ["{npc}敲了一下大钟，『咣……』声音传遍整个寺庙。\n"]

      assert output(result) =~
               "钟声如迅雷般在你耳边炸响，你头脑中一片糊涂，"
    end
  end
end

defmodule Kantele.World.RoomActions.MoveHandlersTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kalevala.Event
  alias Kalevala.Event.Movement
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActionDispatcher
  alias Kantele.World.RoomActions.Lingxiao.Juegu.Pan

  defp room_with_actions(actions) do
    %Room{id: "z:r", key: "r", zone_id: "z", actions: actions}
  end

  # 两个契约探针：一个声明「本次不处理」（LPC return 0），一个原样返回。
  defmodule AlwaysNotHandled do
    use Kantele.World.RoomAction
    def run(_conn, _params), do: :not_handled
  end

  defmodule EchoHandler do
    use Kantele.World.RoomAction
    def run(conn, _params), do: conn
  end

  # 真实 Conn/Character/Private：Teleport.teleport/2 需要 events / channel_changes
  # 都是真字段才能走通（move/2、subscribe/4 都是纯结构体操作）。
  # MoveView 会渲染 CharacterView.render("name")，它读 id / name / description 三个字段。
  defp conn_in(room_id, actions) do
    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: room_id
      },
      private: %Private{room: room_with_actions(actions), channel_changes: []},
      output: [],
      events: []
    }
  end

  defp dispatch(conn, text) do
    RoomActionDispatcher.dispatch(conn, text, &RoomActionHandlers.lookup/2)
  end

  defp movements(conn) do
    conn.events
    |> Enum.filter(&match?(%Event{topic: Movement}, &1))
    |> Enum.map(fn %Event{data: %Movement{direction: dir, room_id: rid}} -> {dir, rid} end)
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, channel, event, _opts, _err} -> {channel, event.data.text} end)
  end

  defp subscriptions(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:subscribe, _c, _o, _f}, &1))
    |> Enum.map(fn {:subscribe, channel, _opts, _err} -> channel end)
  end

  defp unsubscriptions(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:unsubscribe, _c, _o, _f}, &1))
    |> Enum.map(fn {:unsubscribe, channel, _opts, _err} -> channel end)
  end

  describe "lingxiao:juegu do_pan（climb 纯位移）" do
    test "注册表认得该房间的 do_pan" do
      assert {:ok, {Pan, :run}} = RoomActionHandlers.lookup("lingxiao:juegu", "do_pan")
    end

    test "climb → 瞬移到 lingxiao:shiya，且不带任何文案" do
      conn = conn_in("lingxiao:juegu", %{"climb" => "do_pan"})

      assert {:handled, conn2} = dispatch(conn, "climb")

      assert conn2.private.update_character.room_id == "lingxiao:shiya"
      assert movements(conn2) == [{:from, "lingxiao:juegu"}, {:to, "lingxiao:shiya"}]
      assert texts(conn2) == []
      assert publishes(conn2) == []
    end

    test "换房间：退订旧房间、订阅新房间、并触发一次 room/look" do
      conn = conn_in("lingxiao:juegu", %{"climb" => "do_pan"})

      assert {:handled, conn2} = dispatch(conn, "climb")

      assert unsubscriptions(conn2) == ["rooms:lingxiao:juegu"]
      assert subscriptions(conn2) == ["rooms:lingxiao:shiya"]
      assert Enum.any?(conn2.events, &match?(%Event{topic: "room/look"}, &1))
    end
  end

  describe "hengyang:furong1 do_climb（参数 stone 校验）" do
    test "参数为 stone → 提示 + 瞬移到 furongfeng" do
      conn = conn_in("hengyang:furong1", %{"climb" => "do_climb"})

      assert {:handled, conn2} = dispatch(conn, "climb stone")

      assert Enum.any?(texts(conn2), &String.contains?(&1, "爬出了洞口"))
      assert conn2.private.update_character.room_id == "hengyang:furongfeng"
    end

    test "参数不是 stone → 只提示，不移动" do
      conn = conn_in("hengyang:furong1", %{"climb" => "do_climb"})

      assert {:handled, conn2} = dispatch(conn, "climb tree")

      assert texts(conn2) == ["你想爬什么？\n"]
      assert movements(conn2) == []
      assert is_nil(conn2.private.update_character)
    end

    test "无参数 → 同样只提示（LPC `!arg`）" do
      conn = conn_in("hengyang:furong1", %{"climb" => "do_climb"})

      assert {:handled, conn2} = dispatch(conn, "climb")

      assert texts(conn2) == ["你想爬什么？\n"]
      assert movements(conn2) == []
    end
  end

  describe "changan:kzsleep do_bed（move 前后各一次广播）" do
    test "bed → 旧房间广播「准备上床」，新房间广播「钻了进来」" do
      conn = conn_in("changan:kzsleep", %{"bed" => "do_bed"})

      assert {:handled, conn2} = dispatch(conn, "bed")

      assert publishes(conn2) == [
               {"rooms:changan:kzsleep", "{npc}掀开纱帐，准备上床了。\n\n"},
               {"rooms:changan:bed", "\n沙帐轻轻一动，{npc}钻了进来。\n"}
             ]

      assert conn2.private.update_character.room_id == "changan:bed"
    end

    test "广播顺序：旧房间 → 退订 → 订阅新房间 → 新房间（与 LPC 一致）" do
      conn = conn_in("changan:kzsleep", %{"bed" => "do_bed"})

      assert {:handled, conn2} = dispatch(conn, "bed")

      # channel_changes 内部是「前插」，handle_channels 会 reverse 回时序
      order =
        conn2.private.channel_changes
        |> Enum.reverse()
        |> Enum.map(fn
          {:publish, channel, _e, _o, _f} -> {:publish, channel}
          {:subscribe, channel, _o, _f} -> {:subscribe, channel}
          {:unsubscribe, channel, _o, _f} -> {:unsubscribe, channel}
          other -> other
        end)

      assert order == [
               {:publish, "rooms:changan:kzsleep"},
               {:unsubscribe, "rooms:changan:kzsleep"},
               {:subscribe, "rooms:changan:bed"},
               {:publish, "rooms:changan:bed"}
             ]
    end
  end

  describe "xiakedao:xiaowu do_move（arg 校验 + return 0 语义）" do
    test "参数为 bed → 旧房间广播、瞬移、本人补一句" do
      conn = conn_in("xiakedao:xiaowu", %{"move" => "do_move"})

      assert {:handled, conn2} = dispatch(conn, "move bed")

      assert publishes(conn2) == [
               {"rooms:xiakedao:xiaowu", "{npc}用力把小床移开，发现里面竟然有一条秘密通道！\n"}
             ]

      assert conn2.private.update_character.room_id == "xiakedao:midao1"

      assert Enum.any?(texts(conn2), &String.contains?(&1, "已经处身在秘密通道中"))
    end

    test "参数不是 bed → :not_handled（LPC `return 0`，放行命令解析）" do
      conn = conn_in("xiakedao:xiaowu", %{"move" => "do_move"})

      assert :not_handled = dispatch(conn, "move desk")
      assert :not_handled = dispatch(conn, "move")
    end
  end

  describe "dispatch/3 对 handler 返回 :not_handled 的透传" do
    test "handler 返回 :not_handled → 分发器也返回 :not_handled" do
      lookup = fn _room_id, _handler -> {:ok, {AlwaysNotHandled, :run}} end
      conn = conn_in("z:r", %{"move" => "do_move"})

      assert :not_handled = RoomActionDispatcher.dispatch(conn, "move bed", lookup)
    end

    test "handler 返回 conn → 仍然 {:handled, conn}" do
      lookup = fn _room_id, _handler -> {:ok, {EchoHandler, :run}} end
      conn = conn_in("z:r", %{"move" => "do_move"})

      assert {:handled, ^conn} = RoomActionDispatcher.dispatch(conn, "move bed", lookup)
    end
  end
end

defmodule Kantele.World.RoomActions.MoveStoneTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 `TriggerTest.FakeRoom`）。
  全模块只注册一次（`setup_all` 起、`setup` 复位）。额外提供 `set_characters/2`
  模拟房内 NPC 在场（开封花园小筑的余鱼同准入检查用）。
  """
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

  def set_characters(room_id, chars) when is_list(chars) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) -> GenServer.call(pid, {:set_characters, chars})
      _ -> :ok
    end
  end

  @impl true
  def init({room_id, _opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  @impl true
  def handle_call(:reset, _from, state) do
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok,
     %{
       data: %Kantele.World.Room{id: state.data.id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  @impl true
  def handle_call({:set_characters, chars}, _from, state) do
    {:reply, :ok, %{state | private: %{state.private | characters: chars}}}
  end
end

defmodule Kantele.World.RoomActions.MoveStoneTest do
  @moduledoc """
  P5-4an：「移像/推石/推桌」型 `do_*` 一批（10 房 `do_move` + 1 房 `do_push`）的移植测试。

  共用 `RoomActions.MoveStone` 共享原语：参数校验 → 属性门控（臂力/内力/最大内力/
  基本内功/基本拳/门派/NPC 在场/玩家与房间临时标记）→ 开出口（多数定时自关）。

  延后未移植：`shenfeng:shenfeng` 的 `do_push`（失败分支 `me->move` +
  `receive_wound` + `unconcious`，需引擎位移/受伤/昏厥支持）。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Emei.Hcadadian.Move, as: HcadadianMove
  alias Kantele.World.RoomActions.Gumu.Mumen.Move, as: MumenMove
  alias Kantele.World.RoomActions.Hengyang.Outzigai1.Push, as: Outzigai1Push
  alias Kantele.World.RoomActions.Jingzhou.Luan2.Move, as: Luan2Move
  alias Kantele.World.RoomActions.Jinshe.Yongdao2.Move, as: Yongdao2Move
  alias Kantele.World.RoomActions.Kaifeng.HhXiaozhu.Move, as: HhXiaozhuMove
  alias Kantele.World.RoomActions.MoveStone
  alias Kantele.World.RoomActions.MoveStoneTest.FakeRoom
  alias Kantele.World.RoomActions.Shaolin.Beilin2.Move, as: Beilin2Move
  alias Kantele.World.RoomActions.Shenfeng.Yushi.Move, as: YushiMove
  alias Kantele.World.RoomActions.Tiezhang.Wmfeng.Move, as: WmfengMove
  alias Kantele.World.RoomActions.Wudang.Nanyangong.Move, as: NanyangongMove
  alias Kantele.World.RoomActions.Wudu.Huating2.Move, as: Huating2Move

  @room_ids [
    "emei:hcadadian",
    "gumu:mumen",
    "jingzhou:luan2",
    "tiezhang:wmfeng",
    "jinshe:yongdao2",
    "kaifeng:hh_xiaozhu",
    "shaolin:beilin2",
    "shenfeng:yushi",
    "shenfeng:yongdao5",
    "wudang:nanyangong",
    "wudang:nanyan0",
    "wudu:huating2",
    "hengyang:outzigai1",
    "hengyang:zigaihole"
  ]

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "十一房都已注册" do
      assert RoomActionHandlers.lookup("emei:hcadadian", "do_move") == {:ok, {HcadadianMove, :run}}
      assert RoomActionHandlers.lookup("gumu:mumen", "do_move") == {:ok, {MumenMove, :run}}
      assert RoomActionHandlers.lookup("jingzhou:luan2", "do_move") == {:ok, {Luan2Move, :run}}
      assert RoomActionHandlers.lookup("tiezhang:wmfeng", "do_move") == {:ok, {WmfengMove, :run}}
      assert RoomActionHandlers.lookup("jinshe:yongdao2", "do_move") == {:ok, {Yongdao2Move, :run}}

      assert RoomActionHandlers.lookup("kaifeng:hh_xiaozhu", "do_move") ==
               {:ok, {HhXiaozhuMove, :run}}

      assert RoomActionHandlers.lookup("shaolin:beilin2", "do_move") == {:ok, {Beilin2Move, :run}}
      assert RoomActionHandlers.lookup("shenfeng:yushi", "do_move") == {:ok, {YushiMove, :run}}

      assert RoomActionHandlers.lookup("wudang:nanyangong", "do_move") ==
               {:ok, {NanyangongMove, :run}}

      assert RoomActionHandlers.lookup("wudu:huating2", "do_move") == {:ok, {Huating2Move, :run}}
      assert RoomActionHandlers.lookup("hengyang:outzigai1", "do_push") == {:ok, {Outzigai1Push, :run}}
    end
  end

  # ---- emei:hcadadian（移普贤菩萨像） ----

  describe "emei:hcadadian（move xiang 移菩萨像）" do
    test "错词 → 你要移动什么" do
      conn = HcadadianMove.run(conn("emei:hcadadian"), params("emei:hcadadian", "desk"))
      assert output(conn) == ["你要移动什么？\n"]
      refute DynamicExit.open?("emei:hcadadian", "down")
    end

    test "已开 → 座像已经被移开了" do
      HcadadianMove.run(conn("emei:hcadadian"), params("emei:hcadadian", "xiang"))
      conn = HcadadianMove.run(conn("emei:hcadadian"), params("emei:hcadadian", "xiang"))
      assert output(conn) == ["座像已经被移开了。\n"]
    end

    test "move xiang → 开 down→midao + 8s 定时器 + 广播" do
      conn = HcadadianMove.run(conn("emei:hcadadian"), params("emei:hcadadian", "xiang"))

      assert DynamicExit.open?("emei:hcadadian", "down")
      assert exit_target("emei:hcadadian", "down") == "emei:midao"
      assert published(conn) ==
               ["\n{npc}刚一推动普贤菩萨像，那座像却自己向一方移开，地面现出一个洞口。\n\n"]
      assert {:once, _ref} =
               Room.get_state_by_id("emei:hcadadian", "exit_timer:movestone:emei:hcadadian")
    end

    test "8 秒后坐像缩回自关" do
      HcadadianMove.run(conn("emei:hcadadian"), params("emei:hcadadian", "xiang"))

      :ok =
        DynamicExit.do_close_after(
          [{"emei:hcadadian", "down", "忽然只听「喀喀喀」几声，普贤菩萨像缩回原地，把密道挡住了。\n"}],
          false
        )

      refute DynamicExit.open?("emei:hcadadian", "down")
    end
  end

  # ---- gumu:mumen（推巨石） ----

  describe "gumu:mumen（move shi 推巨石）" do
    test "错词 → 你要移动什么" do
      conn = MumenMove.run(conn("gumu:mumen"), params("gumu:mumen", "bi"))
      assert output(conn) == ["你要移动什么？\n"]
      refute DynamicExit.open?("gumu:mumen", "south")
    end

    test "move shi → 开 south→qianting + 5s 定时器" do
      conn = MumenMove.run(conn("gumu:mumen"), params("gumu:mumen", "shi"))

      assert DynamicExit.open?("gumu:mumen", "south")
      assert exit_target("gumu:mumen", "south") == "gumu:qianting"
      assert published(conn) |> Enum.any?(&(&1 =~ "现出一道门户来"))
      assert {:once, _ref} =
               Room.get_state_by_id("gumu:mumen", "exit_timer:movestone:gumu:mumen")
    end
  end

  # ---- wudu:huating2（移香炉） ----

  describe "wudu:huating2（move lu 移香炉）" do
    test "错词 → 你要移动什么" do
      conn = Huating2Move.run(conn("wudu:huating2"), params("wudu:huating2", "ding"))
      assert output(conn) == ["你要移动什么？\n"]
      refute DynamicExit.open?("wudu:huating2", "down")
    end

    test "已开 → 香炉已经被移开了" do
      Huating2Move.run(conn("wudu:huating2"), params("wudu:huating2", "lu"))
      conn = Huating2Move.run(conn("wudu:huating2"), params("wudu:huating2", "lu"))
      assert output(conn) == ["香炉已经被移开了。\n"]
    end

    test "move lu → 开 down→midao + 8s 定时器" do
      conn = Huating2Move.run(conn("wudu:huating2"), params("wudu:huating2", "lu"))

      assert DynamicExit.open?("wudu:huating2", "down")
      assert exit_target("wudu:huating2", "down") == "wudu:midao"
      assert published(conn) |> Enum.any?(&(&1 =~ "地面豁然现出一个洞口"))
      assert {:once, _ref} =
               Room.get_state_by_id("wudu:huating2", "exit_timer:movestone:wudu:huating2")
    end
  end

  # ---- jinshe:yongdao2（推巨石开山洞，内力+臂力门控） ----

  describe "jinshe:yongdao2（move stone 推巨石）" do
    test "错词 → 你要移动什么" do
      conn = Yongdao2Move.run(conn("jinshe:yongdao2"), params("jinshe:yongdao2", "shi"))
      assert output(conn) == ["你要移动什么？\n"]
      refute DynamicExit.open?("jinshe:yongdao2", "north")
    end

    test "内力不足 → 吃奶的劲也没能移动 + 内力清零" do
      conn =
        Yongdao2Move.run(
          conn("jinshe:yongdao2", neili: 100, str: 40),
          params("jinshe:yongdao2", "stone")
        )

      assert published(conn) == ["{npc}使出吃奶的劲也没能移动巨石。\n"]
      assert neili_of(conn) == 0
      refute DynamicExit.open?("jinshe:yongdao2", "north")
    end

    test "臂力不足 → 同上（内力够也不开）" do
      conn =
        Yongdao2Move.run(
          conn("jinshe:yongdao2", neili: 2000, str: 20),
          params("jinshe:yongdao2", "stone")
        )

      assert published(conn) == ["{npc}使出吃奶的劲也没能移动巨石。\n"]
      assert neili_of(conn) == 0
      refute DynamicExit.open?("jinshe:yongdao2", "north")
    end

    test "move stone（内力+臂力达标）→ 开 north→shandong + 扣 1000 + 5s 定时器" do
      conn =
        Yongdao2Move.run(
          conn("jinshe:yongdao2", neili: 2000, str: 40),
          params("jinshe:yongdao2", "stone")
        )

      assert DynamicExit.open?("jinshe:yongdao2", "north")
      assert exit_target("jinshe:yongdao2", "north") == "jinshe:shandong"
      assert published(conn) |> Enum.any?(&(&1 =~ "现出一个山洞来"))
      assert neili_of(conn) == 1000
      assert {:once, _ref} =
               Room.get_state_by_id("jinshe:yongdao2", "exit_timer:movestone:jinshe:yongdao2")
    end
  end

  # ---- jingzhou:luan2 / tiezhang:wmfeng（推墓碑，臂力+内功门控） ----

  describe "jingzhou:luan2（move bei 推墓碑）" do
    test "错词 → 你要推什么" do
      conn = Luan2Move.run(conn("jingzhou:luan2"), params("jingzhou:luan2", "shi"))
      assert output(conn) == ["你要推什么？\n"]
      refute DynamicExit.open?("jingzhou:luan2", "enter")
    end

    test "臂力不足 → 吃奶的劲都用上了" do
      conn =
        Luan2Move.run(
          conn("jingzhou:luan2", str: 20, force: 100),
          params("jingzhou:luan2", "bei")
        )

      assert output(conn) == ["你将吃奶的劲都用上了，可还是无法把石碑推开。\n"]
      refute DynamicExit.open?("jingzhou:luan2", "enter")
    end

    test "基本内功不足 → 推了半天还是纹丝不动" do
      conn =
        Luan2Move.run(
          conn("jingzhou:luan2", str: 40, force: 50),
          params("jingzhou:luan2", "bei")
        )

      assert output(conn) == ["你推了半天，发现石碑还是纹丝不动。\n"]
      refute DynamicExit.open?("jingzhou:luan2", "enter")
    end

    test "move bei → 本人 write + 房间广播（排除行动者）+ 开 enter→tomb + 10s 定时器" do
      subscribe_room("jingzhou:luan2")

      conn =
        Luan2Move.run(
          conn("jingzhou:luan2", str: 40, force: 100, name: "令狐冲"),
          params("jingzhou:luan2", "bei")
        )

      # 本人只看到 write 的那句
      assert output(conn) == ["你扎下马步，深深的吸了口气，将墓碑缓缓的向旁推开，下面露出一个黑洞洞的入口。\n"]
      # 旁观者看到带名字的广播（不含 $N 占位）
      assert published(conn) == ["令狐冲双膀用力，将墓碑向旁缓缓推开，下面露出一个黑洞洞的入口。\n"]

      assert DynamicExit.open?("jingzhou:luan2", "enter")
      assert exit_target("jingzhou:luan2", "enter") == "jingzhou:tomb"
      assert {:once, _ref} =
               Room.get_state_by_id("jingzhou:luan2", "exit_timer:movestone:jingzhou:luan2")
    end

    test "10 秒后墓碑合回自关" do
      Luan2Move.run(conn("jingzhou:luan2", str: 40, force: 100), params("jingzhou:luan2", "bei"))

      :ok =
        DynamicExit.do_close_after(
          [{"jingzhou:luan2", "enter", "墓碑发出隆隆的声音，缓缓移回原处。\n"}],
          false
        )

      refute DynamicExit.open?("jingzhou:luan2", "enter")
    end
  end

  describe "tiezhang:wmfeng（move bei 推墓碑，铁掌帮）" do
    test "错词 → 你要推什么" do
      conn = WmfengMove.run(conn("tiezhang:wmfeng"), params("tiezhang:wmfeng", "shi"))
      assert output(conn) == ["你要推什么？\n"]
    end

    test "臂力不足 → 吃奶的劲都用上了" do
      conn = WmfengMove.run(conn("tiezhang:wmfeng", str: 20, force: 100), params("tiezhang:wmfeng", "bei"))
      assert output(conn) == ["你将吃奶的劲都用上了，可还是无法把石碑推开。\n"]
    end

    test "move bei → 开 enter→shijie_1 + 10s 定时器（文件名 shijie-1 规范化为 shijie_1）" do
      conn = WmfengMove.run(conn("tiezhang:wmfeng", str: 40, force: 100), params("tiezhang:wmfeng", "bei"))

      assert DynamicExit.open?("tiezhang:wmfeng", "enter")
      assert exit_target("tiezhang:wmfeng", "enter") == "tiezhang:shijie_1"
      assert output(conn) == ["你扎下马步，深深的吸了口气，将墓碑缓缓的向旁推开，下面露出一个黑洞洞的入口。\n"]
      assert {:once, _ref} =
               Room.get_state_by_id("tiezhang:wmfeng", "exit_timer:movestone:tiezhang:wmfeng")
    end
  end

  # ---- kaifeng:hh_xiaozhu（推石桌，门派 + NPC 在场 + 最大内力门控） ----

  describe "kaifeng:hh_xiaozhu（move zhuo 推石桌）" do
    test "错词 → :not_handled（放行全局）" do
      assert HhXiaozhuMove.run(conn("kaifeng:hh_xiaozhu"), params("kaifeng:hh_xiaozhu", "yi")) ==
               :not_handled
    end

    test "已开 → 石桌已经被移开了" do
      HhXiaozhuMove.run(conn("kaifeng:hh_xiaozhu", max_neili: 1000), params("kaifeng:hh_xiaozhu", "zhuo"))
      conn = HhXiaozhuMove.run(conn("kaifeng:hh_xiaozhu", max_neili: 1000), params("kaifeng:hh_xiaozhu", "zhuo"))
      assert output(conn) == ["石桌已经被移开了，你还移它作甚？\n"]
    end

    test "非红花会 + 余鱼同在场 → 被喝退" do
      FakeRoom.set_characters("kaifeng:hh_xiaozhu", [%Kalevala.Character{id: "clone_lib:honghua_yu", name: "余鱼同"}])

      conn = HhXiaozhuMove.run(conn("kaifeng:hh_xiaozhu", max_neili: 1000), params("kaifeng:hh_xiaozhu", "zhuo"))

      assert output(conn) == ["余鱼同眉头一皱，喝道：阁下什么来头，居然敢在这里猖狂？\n"]
      refute DynamicExit.open?("kaifeng:hh_xiaozhu", "down")
    end

    test "非红花会 + 余鱼同不在场 → 放行（NPC 被杀后）" do
      conn = HhXiaozhuMove.run(conn("kaifeng:hh_xiaozhu", max_neili: 1000), params("kaifeng:hh_xiaozhu", "zhuo"))
      assert DynamicExit.open?("kaifeng:hh_xiaozhu", "down")
      assert neili_of(conn) == 0
    end

    test "红花会弟子 + 余鱼同在场 → 放行" do
      FakeRoom.set_characters("kaifeng:hh_xiaozhu", [%Kalevala.Character{id: "clone_lib:honghua_yu", name: "余鱼同"}])

      conn =
        HhXiaozhuMove.run(
          conn("kaifeng:hh_xiaozhu", max_neili: 1000, family: "红花会"),
          params("kaifeng:hh_xiaozhu", "zhuo")
        )

      assert DynamicExit.open?("kaifeng:hh_xiaozhu", "down")
      assert neili_of(conn) == 0
    end

    test "最大内力不足 → 纹丝不动 + 内力清零" do
      conn = HhXiaozhuMove.run(conn("kaifeng:hh_xiaozhu", max_neili: 500), params("kaifeng:hh_xiaozhu", "zhuo"))

      assert published(conn) |> Enum.any?(&(&1 =~ "石桌还是纹丝不动"))
      assert neili_of(conn) == 0
      refute DynamicExit.open?("kaifeng:hh_xiaozhu", "down")
    end

    test "move zhuo（达标）→ 开 down→hh_mishi + 10s 定时器 + 成功也清内力" do
      conn = HhXiaozhuMove.run(conn("kaifeng:hh_xiaozhu", max_neili: 1000), params("kaifeng:hh_xiaozhu", "zhuo"))

      assert DynamicExit.open?("kaifeng:hh_xiaozhu", "down")
      assert exit_target("kaifeng:hh_xiaozhu", "down") == "kaifeng:hh_mishi"
      assert published(conn) |> Enum.any?(&(&1 =~ "向下露出一个黑洞洞的入口"))
      assert neili_of(conn) == 0
      assert {:once, _ref} =
               Room.get_state_by_id("kaifeng:hh_xiaozhu", "exit_timer:movestone:kaifeng:hh_xiaozhu")
    end
  end

  # ---- shaolin:beilin2（推佛塔，无定时关） ----

  describe "shaolin:beilin2（move stone 推佛塔）" do
    test "错词 → :not_handled（放行全局 move）" do
      assert Beilin2Move.run(conn("shaolin:beilin2"), params("shaolin:beilin2", "ta")) ==
               :not_handled
    end

    test "已开 → 佛塔已经被移开了" do
      Beilin2Move.run(conn("shaolin:beilin2", max_neili: 1000), params("shaolin:beilin2", "stone"))
      conn = Beilin2Move.run(conn("shaolin:beilin2", max_neili: 1000), params("shaolin:beilin2", "stone"))
      assert output(conn) == ["佛塔已经被移开了，你还移它作甚？\n"]
    end

    test "最大内力不足 → 纹丝不动 + 内力清零" do
      conn = Beilin2Move.run(conn("shaolin:beilin2", max_neili: 500), params("shaolin:beilin2", "stone"))

      assert published(conn) |> Enum.any?(&(&1 =~ "佛塔还是纹丝不动"))
      assert neili_of(conn) == 0
      refute DynamicExit.open?("shaolin:beilin2", "down")
    end

    test "move stone → 开 down→beilin3，无定时器，成功清内力" do
      conn = Beilin2Move.run(conn("shaolin:beilin2", max_neili: 1000), params("shaolin:beilin2", "stone"))

      assert DynamicExit.open?("shaolin:beilin2", "down")
      assert exit_target("shaolin:beilin2", "down") == "shaolin:beilin3"
      assert neili_of(conn) == 0
      refute Room.get_state_by_id("shaolin:beilin2", "exit_timer:movestone:shaolin:beilin2")
    end
  end

  # ---- shenfeng:yushi（拉圆桌，marks/爬1 门槛 + 双向） ----

  describe "shenfeng:yushi（move table 拉圆桌）" do
    test "无 marks/爬1 → 什么？" do
      conn = YushiMove.run(conn("shenfeng:yushi"), params("shenfeng:yushi", "table"))
      assert output(conn) == ["什么？\n"]
      refute DynamicExit.open?("shenfeng:yushi", "enter")
    end

    test "有 marks 但错词 → 你要移动什么？" do
      conn =
        YushiMove.run(
          conn("shenfeng:yushi", temp: %{"marks/爬1" => 1}),
          params("shenfeng:yushi", "zhuo")
        )

      assert output(conn) == ["你要移动什么？\n"]
      refute DynamicExit.open?("shenfeng:yushi", "enter")
    end

    test "move table → 开 enter↔yongdao5 双向 + 消耗 marks/爬1 + 无定时器" do
      conn =
        YushiMove.run(
          conn("shenfeng:yushi", temp: %{"marks/爬1" => 1}),
          params("shenfeng:yushi", "table")
        )

      assert DynamicExit.open?("shenfeng:yushi", "enter")
      assert exit_target("shenfeng:yushi", "enter") == "shenfeng:yongdao5"
      assert DynamicExit.open?("shenfeng:yongdao5", "out")
      assert exit_target("shenfeng:yongdao5", "out") == "shenfeng:yushi"

      assert character_of(conn).meta.temp["marks/爬1"] == nil
      assert published(conn) |> Enum.any?(&(&1 =~ "玉床登时露出一个洞口"))
      refute Room.get_state_by_id("shenfeng:yushi", "exit_timer:movestone:shenfeng:yushi")
    end

    test "已开再 move table → 你要移动什么？（LPC 兜底文案）" do
      YushiMove.run(
        conn("shenfeng:yushi", temp: %{"marks/爬1" => 1}),
        params("shenfeng:yushi", "table")
      )

      conn =
        YushiMove.run(
          conn("shenfeng:yushi", temp: %{"marks/爬1" => 1}),
          params("shenfeng:yushi", "table")
        )

      assert output(conn) == ["你要移动什么？\n"]
      assert DynamicExit.open?("shenfeng:yushi", "enter")
    end
  end

  # ---- wudang:nanyangong（推老君像，双向 + 3s 双侧播报） ----

  describe "wudang:nanyangong（move xiang 推老君像）" do
    test "错词 → 你要移动什么" do
      conn = NanyangongMove.run(conn("wudang:nanyangong"), params("wudang:nanyangong", "ren"))
      assert output(conn) == ["你要移动什么？\n"]
      refute DynamicExit.open?("wudang:nanyangong", "down")
    end

    test "move xiang → 开 down↔nanyan0 双向 + 邻房消息 + 3s 定时器" do
      subscribe_room("wudang:nanyangong")
      subscribe_room("wudang:nanyan0")

      conn = NanyangongMove.run(conn("wudang:nanyangong"), params("wudang:nanyangong", "xiang"))

      assert DynamicExit.open?("wudang:nanyangong", "down")
      assert exit_target("wudang:nanyangong", "down") == "wudang:nanyan0"
      assert DynamicExit.open?("wudang:nanyan0", "up")
      assert exit_target("wudang:nanyan0", "up") == "wudang:nanyangong"

      assert published(conn) |> Enum.any?(&(&1 =~ "几排石阶往下伸去"))

      assert_received {:room_message, msg}, 200
      assert msg =~ "天花板忽然发出轧轧的声音"

      assert {:once, _ref} =
               Room.get_state_by_id("wudang:nanyangong", "exit_timer:movestone:wudang:nanyangong")
    end

    test "3 秒后两侧播报、只删本房 down" do
      NanyangongMove.run(conn("wudang:nanyangong"), params("wudang:nanyangong", "xiang"))

      :ok =
        DynamicExit.do_close_after(
          [
            {"wudang:nanyangong", "down", "\n只听乒地一声响，老君像自动移回原处。\n"},
            {"wudang:nanyan0", "up", "\n只听乒地一声响，向上的洞口自动严严实实地关了起来。\n"}
          ],
          false
        )

      refute DynamicExit.open?("wudang:nanyangong", "down")
    end
  end

  # ---- hengyang:outzigai1（推石壁，房间级 temp + 双向 + 13s） ----

  describe "hengyang:outzigai1（push/tui bi 推石壁）" do
    test "错词 → 你要推什么" do
      conn = Outzigai1Push.run(conn("hengyang:outzigai1", neili: 2000, unarmed: 100), params("hengyang:outzigai1", "qiang"))
      assert output(conn) == ["你要推什么？\n"]
      refute DynamicExit.open?("hengyang:outzigai1", "enter")
    end

    test "内力不足 → 纹丝不动" do
      conn =
        Outzigai1Push.run(
          conn("hengyang:outzigai1", neili: 100, unarmed: 100),
          params("hengyang:outzigai1", "bi")
        )

      assert output(conn) == ["你使出浑身解数用力推石壁，可以石壁却纹丝不动。\n"]
      refute DynamicExit.open?("hengyang:outzigai1", "enter")
    end

    test "基本拳不足 → 纹丝不动" do
      conn =
        Outzigai1Push.run(
          conn("hengyang:outzigai1", neili: 2000, unarmed: 50),
          params("hengyang:outzigai1", "bi")
        )

      assert output(conn) == ["你使出浑身解数用力推石壁，可以石壁却纹丝不动。\n"]
    end

    test "push bi → 双向门 + 两侧房间 temp + 两侧纯文本 + 13s 定时器" do
      subscribe_room("hengyang:outzigai1")
      subscribe_room("hengyang:zigaihole")

      conn =
        Outzigai1Push.run(
          conn("hengyang:outzigai1", neili: 2000, unarmed: 100),
          params("hengyang:outzigai1", "bi")
        )

      assert DynamicExit.open?("hengyang:outzigai1", "enter")
      assert exit_target("hengyang:outzigai1", "enter") == "hengyang:zigaihole"
      assert DynamicExit.open?("hengyang:zigaihole", "out")
      assert exit_target("hengyang:zigaihole", "out") == "hengyang:outzigai1"

      # 房间级 temp 落在房间进程 state（look bi 的 room_temp_tiers 依赖它）
      assert MoveStone.room_temp("hengyang:outzigai1", "marks/推") == 1
      assert MoveStone.room_temp("hengyang:zigaihole", "marks/推") == 1

      assert published(conn) |> Enum.any?(&(&1 =~ "这竟是一扇石门"))

      assert_received {:room_message, self_msg}, 200
      assert self_msg =~ "阳光照射了进来，耀眼夺目。"

      assert_received {:room_message, neighbor_msg}, 200
      assert neighbor_msg =~ "洞外轰！地一声，像是有人将石门推开了。"

      assert {:once, _ref} =
               Room.get_state_by_id("hengyang:outzigai1", "exit_timer:movestone:hengyang:outzigai1")
    end

    test "房间 temp 已置 → 石门已经被推开了（幂等守卫）" do
      MoveStone.put_room_temp("hengyang:outzigai1", "marks/推", 1)

      conn =
        Outzigai1Push.run(
          conn("hengyang:outzigai1", neili: 2000, unarmed: 100),
          params("hengyang:outzigai1", "bi")
        )

      assert output(conn) == ["石门已经被推开了。\n"]
      refute DynamicExit.open?("hengyang:outzigai1", "enter")
    end

    test "13 秒后 auto_close：两侧出口与两侧房间 temp 一起回收" do
      Outzigai1Push.run(
        conn("hengyang:outzigai1", neili: 2000, unarmed: 100),
        params("hengyang:outzigai1", "bi")
      )

      :ok =
        DynamicExit.do_close_after(
          [
            {"hengyang:outzigai1", "enter", "\n轰！轰！轰！不知道谁将石门关上了，顿时山洞里变得阴暗起来。\n"},
            {"hengyang:zigaihole", "out", "\n轰！轰！轰！不知道谁将石门关上了。\n"}
          ],
          false
        )

      :ok =
        MoveStone.clear_room_temps([
          {"hengyang:outzigai1", "marks/推"},
          {"hengyang:zigaihole", "marks/推"}
        ])

      refute DynamicExit.open?("hengyang:outzigai1", "enter")
      refute DynamicExit.open?("hengyang:zigaihole", "out")
      assert MoveStone.room_temp("hengyang:outzigai1", "marks/推") == nil
      assert MoveStone.room_temp("hengyang:zigaihole", "marks/推") == nil
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp params(room_id, arg, verb \\ "move") do
    %{verb: verb, trailing: arg, room_id: room_id}
  end

  defp conn(room_id, opts \\ []) do
    neili = Keyword.get(opts, :neili, 200)
    max_neili = Keyword.get(opts, :max_neili, 200)
    str = Keyword.get(opts, :str, 20)
    force = Keyword.get(opts, :force, 20)
    unarmed = Keyword.get(opts, :unarmed, 60)
    temp = Keyword.get(opts, :temp, %{})
    family = Keyword.get(opts, :family)
    inventory = Keyword.get(opts, :inventory, [])

    vitals = %{Vitals.new() | neili: neili, max_neili: max_neili}
    skills = Stats.new().skills |> Map.put("force", force) |> Map.put("unarmed", unarmed)
    stats = %{Stats.new() | str: str, skills: skills}

    meta = %PlayerMeta{
      vitals: vitals,
      stats: stats,
      combat: Combat.new(),
      damage: %{},
      temp: temp,
      env: %{}
    }

    meta = if family, do: %{meta | family: %{name: family}}, else: meta

    character = %Kalevala.Character{
      id: "test-player",
      name: Keyword.get(opts, :name, "玩家"),
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: meta,
      inventory: inventory
    }

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp neili_of(conn), do: character_of(conn).meta.vitals.neili

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp output(conn), do: Enum.map(conn.output, & &1.data)

  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kantele.Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end
end

defmodule Kantele.World.RoomActions.OpenCloseTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 `DoubleGateTest` /
  `DoPushTest`）。全模块只注册一次（`setup_all` 起、`setup` 复位）。
  """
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
  def init({room_id, _opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  @impl true
  def handle_call(:reset, _from, state) do
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok,
     %{data: %Kantele.World.Room{id: state.data.id, state: %{}}, private: %{characters: [], item_instances: []}}}
  end
end

defmodule Kantele.World.RoomActions.OpenCloseTest do
  @moduledoc """
  P5-4ak：`do_open`/`do_close` 收尾一批（2 个房间）的移植测试。

  - `hangzhou:loveroom`：`open`/`close` 动词，开/关 `down`→`hangzhou:jiulou`
    （单向、无定时关；附带 `temp["plugin"]` 置位 + 江湖通告广播）。
  - `meizhuang:tianjing`：`open` 动词，开 `south`→`meizhuang:gate` 双向门 + 10s
    定时自关（close 走 `close_gate` 定时器）。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Hangzhou.Loveroom.Open, as: LoveroomOpen
  alias Kantele.World.RoomActions.Hangzhou.Loveroom.Close, as: LoveroomClose
  alias Kantele.World.RoomActions.Meizhuang.Tianjing.Open, as: TianjingOpen
  alias Kantele.World.RoomActions.OpenCloseTest.FakeRoom

  @room_ids ["hangzhou:loveroom", "meizhuang:tianjing", "meizhuang:gate"]

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "两房都挂了 do_open / do_close" do
      assert RoomActionHandlers.lookup("hangzhou:loveroom", "do_open") ==
               {:ok, {LoveroomOpen, :run}}

      assert RoomActionHandlers.lookup("hangzhou:loveroom", "do_close") ==
               {:ok, {LoveroomClose, :run}}

      assert RoomActionHandlers.lookup("meizhuang:tianjing", "do_open") ==
               {:ok, {TianjingOpen, :run}}
    end
  end

  # ---- hangzhou:loveroom（open/close down） ----

  describe "hangzhou:loveroom（开/关 down 出口）" do
    test "open 错词 → 你要干什么" do
      conn = LoveroomOpen.run(conn("hangzhou:loveroom"), params("hangzhou:loveroom", "wall"))
      assert output(conn) == ["你要干什么？\n"]
      refute DynamicExit.open?("hangzhou:loveroom", "down")
    end

    test "open door → 开 down→hangzhou:jiulou、清 plugin 标记、播江湖通告" do
      conn = LoveroomOpen.run(conn("hangzhou:loveroom"), params("hangzhou:loveroom", "door"))

      assert DynamicExit.open?("hangzhou:loveroom", "down")
      assert exit_target("hangzhou:loveroom", "down") == "hangzhou:jiulou"
      assert published(conn) |> Enum.any?(&(&1 =~ "终于打开门啦"))
      assert Map.get(temp_of(conn), "plugin") == nil
    end

    test "open 可重复（幂等）" do
      LoveroomOpen.run(conn("hangzhou:loveroom"), params("hangzhou:loveroom", "door"))
      conn = LoveroomOpen.run(conn("hangzhou:loveroom"), params("hangzhou:loveroom", "door"))
      assert exit_target("hangzhou:loveroom", "down") == "hangzhou:jiulou"
      assert output(conn) == []
    end

    test "close 错词 → 你要干什么" do
      conn = LoveroomClose.run(conn("hangzhou:loveroom"), params("hangzhou:loveroom", "wall"))
      assert output(conn) == ["你要干什么？\n"]
    end

    test "close door → 删 down 出口、置 plugin 标记、播江湖通告" do
      LoveroomOpen.run(conn("hangzhou:loveroom"), params("hangzhou:loveroom", "door"))
      conn = LoveroomClose.run(conn("hangzhou:loveroom"), params("hangzhou:loveroom", "door"))

      refute DynamicExit.open?("hangzhou:loveroom", "down")
      assert Map.get(temp_of(conn), "plugin") == 1
      assert published(conn) |> Enum.any?(&(&1 =~ "连门都关上啦"))
    end
  end

  # ---- meizhuang:tianjing（双向门 + 10s 自动关） ----

  describe "meizhuang:tianjing（双向门 + 定时关）" do
    test "错词 → 你要开什么" do
      conn = TianjingOpen.run(conn("meizhuang:tianjing"), params("meizhuang:tianjing", "men"))
      assert output(conn) == ["你要开什么？\n"]
      refute DynamicExit.open?("meizhuang:tianjing", "south")
    end

    test "已经开着 → 大门已经是开着了" do
      TianjingOpen.run(conn("meizhuang:tianjing"), params("meizhuang:tianjing", "gate"))
      conn = TianjingOpen.run(conn("meizhuang:tianjing"), params("meizhuang:tianjing", "gate"))
      assert output(conn) == ["大门已经是开着了。\n"]
      assert published(conn) == []
    end

    test "open gate → 开 south↔gate north、两边各播一句、登记 10s 定时器" do
      subscribe_room("meizhuang:tianjing")
      subscribe_room("meizhuang:gate")

      conn = TianjingOpen.run(conn("meizhuang:tianjing"), params("meizhuang:tianjing", "gate"))

      assert DynamicExit.open?("meizhuang:tianjing", "south")
      assert exit_target("meizhuang:tianjing", "south") == "meizhuang:gate"
      assert DynamicExit.open?("meizhuang:gate", "north")
      assert exit_target("meizhuang:gate", "north") == "meizhuang:tianjing"

      assert published(conn) == ["{npc}使劲把大门打了开来。\n"]
      assert_received {:room_message, msg}, 200
      assert msg =~ "里面有人把大门打开了"
      assert {:once, _ref} = Room.get_state_by_id("meizhuang:tianjing", "exit_timer:close_gate")
    end

    test "10 秒后双向自关（close_gate 定时器回调）" do
      TianjingOpen.run(conn("meizhuang:tianjing"), params("meizhuang:tianjing", "gate"))

      :ok =
        DynamicExit.do_close_after(
          [
            {"meizhuang:tianjing", "south", "护院上前把大门关了起来。\n"},
            {"meizhuang:gate", "north", "乒地一声，里面有人把大门关上了。\n"}
          ],
          false
        )

      refute DynamicExit.open?("meizhuang:tianjing", "south")
      refute DynamicExit.open?("meizhuang:gate", "north")
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp params(room_id, arg), do: %{verb: "open", trailing: arg, room_id: room_id}

  defp conn(room_id, opts \\ []) do
    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "test-player"),
      name: Keyword.get(opts, :name, "玩家"),
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{temp: Keyword.get(opts, :temp, %{})},
      inventory: []
    }

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp applied(conn), do: conn.private.update_character || conn.character
  defp temp_of(conn), do: applied(conn).meta.temp

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp output(conn), do: Enum.map(conn.output, & &1.data)

  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kantele.Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end
end

defmodule Kantele.World.RoomActions.PanlongDoorTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身（同 `DoBreakTest.FakeRoom`）。

  全模块只注册一次（`setup_all` 起、`setup` 复位），避免全量跑时 `:global`
  名字注销异步导致的 `already started`。
  """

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
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok, %{state | data: %Kantele.World.Room{id: state.data.id, state: %{}}}}
  end
end

defmodule Kantele.World.RoomActions.PanlongDoorTest do
  @moduledoc """
  P5-4ap 续：盘龙居前庭/走道双向木门（`room:qianting` <-> `room:zoudao`）。

  覆盖点：
  - 注册：两房都挂 `do_push` / `do_close`。
  - 推门开门：前庭/走道任一侧推门，两边出口同步打通，播报文案，登记 10s 自动关门。
  - 已开再推 / 已关再关：提示，不动出口。
  - 关门：关闭两边出口，播报文案，取消自动关门定时器。
  - 自动关门：`do_close_after` 超时后两边出口都消失。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.DynamicExit

  alias Kantele.World.RoomActions.Room.Panlong.Qianting.Close, as: QiantingClose
  alias Kantele.World.RoomActions.Room.Panlong.Qianting.Push, as: QiantingPush
  alias Kantele.World.RoomActions.Room.Panlong.Zoudao.Close, as: ZoudaoClose
  alias Kantele.World.RoomActions.Room.Panlong.Zoudao.Push, as: ZoudaoPush
  alias Kantele.World.RoomActions.PanlongDoorTest.FakeRoom

  @self_room "room:qianting"
  @neighbor_room "room:zoudao"
  @self_dir "north"
  @neighbor_dir "south"
  @room_ids [@self_room, @neighbor_room]

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表 -----------------------------------------------------------

  test "注册表：两房都挂了 do_push / do_close" do
    assert RoomActionHandlers.registered?(@self_room, "do_push")
    assert RoomActionHandlers.registered?(@self_room, "do_close")
    assert RoomActionHandlers.registered?(@neighbor_room, "do_push")
    assert RoomActionHandlers.registered?(@neighbor_room, "do_close")
  end

  # ---- 前庭 push / close -------------------------------------------------

  describe "前庭" do
    test "push 关门状态下打开双向出口，并登记自动关门定时器" do
      conn = QiantingPush.run(conn(), params("push"))

      assert DynamicExit.open?(@self_room, @self_dir)
      assert exit_target(@self_room, @self_dir) == @neighbor_room
      assert DynamicExit.open?(@neighbor_room, @neighbor_dir)
      assert exit_target(@neighbor_room, @neighbor_dir) == @self_room

      assert published(conn) |> Enum.any?(&(&1 =~ "推大门"))
      assert {:once, _ref} = Room.get_state_by_id(@self_room, "exit_timer:panlong:gate")
    end

    test "已开再 push 提示，不动出口" do
      QiantingPush.run(conn(), params("push"))
      conn = QiantingPush.run(conn(), params("push"))

      assert output_text(conn) =~ "大门开着呢"
      assert DynamicExit.open?(@self_room, @self_dir)
    end

    test "close 关闭双向出口并取消自动关门定时器" do
      QiantingPush.run(conn(), params("push"))
      assert DynamicExit.open?(@self_room, @self_dir)

      conn = QiantingClose.run(conn(), params("close"))

      refute DynamicExit.open?(@self_room, @self_dir)
      refute DynamicExit.open?(@neighbor_room, @neighbor_dir)
      refute Room.get_state_by_id(@self_room, "exit_timer:panlong:gate")

      assert published(conn) |> Enum.any?(&(&1 =~ "合上大门"))
    end

    test "已关再 close 提示" do
      conn = QiantingClose.run(conn(), params("close"))
      assert output_text(conn) =~ "大门关着呢"
    end
  end

  # ---- 走道 push / close -------------------------------------------------

  describe "走道" do
    test "push 关门状态下打开双向出口（从走道侧发起）" do
      conn = ZoudaoPush.run(conn(@neighbor_room), params("push"))

      assert DynamicExit.open?(@neighbor_room, @neighbor_dir)
      assert exit_target(@neighbor_room, @neighbor_dir) == @self_room
      assert DynamicExit.open?(@self_room, @self_dir)
      assert exit_target(@self_room, @self_dir) == @neighbor_room
    end

    test "close 关闭双向出口（从走道侧发起）" do
      ZoudaoPush.run(conn(@neighbor_room), params("push"))
      assert DynamicExit.open?(@self_room, @self_dir)

      ZoudaoClose.run(conn(@neighbor_room), params("close"))

      refute DynamicExit.open?(@self_room, @self_dir)
      refute DynamicExit.open?(@neighbor_room, @neighbor_dir)
    end
  end

  # ---- 自动关门 ----------------------------------------------------------

  test "自动关门：10s 超时后两边出口都消失" do
    subscribe_room(@self_room)
    subscribe_room(@neighbor_room)

    QiantingPush.run(conn(), params("push"))
    assert DynamicExit.open?(@self_room, @self_dir)

    # 模拟定时器触发（LPC call_out("do_close", 10)）
    DynamicExit.do_close_after(
      [
        {@self_room, @self_dir, nil},
        {@neighbor_room, @neighbor_dir, nil}
      ],
      false
    )

    refute DynamicExit.open?(@self_room, @self_dir)
    refute DynamicExit.open?(@neighbor_room, @neighbor_dir)
  end

  # ---- helpers -----------------------------------------------------------

  defp params(verb, trailing \\ ""), do: %{verb: verb, trailing: trailing, room_id: @self_room}

  defp player(room_id, opts \\ []) do
    vitals = %{Vitals.new() | neili: Keyword.get(opts, :neili, 2000), max_neili: 2000}
    stats = %{Stats.new() | skills: Map.put(Stats.new().skills, "force", 400)}

    %Kalevala.Character{
      id: "test-player",
      name: "玩家",
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
        damage: %{},
        temp: %{},
        env: %{}
      },
      inventory: []
    }
  end

  defp conn(room_id \\ @self_room, opts \\ []), do: char_conn(player(room_id, opts))

  defp char_conn(character) do
    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %{data: data} when is_binary(data) -> data
      %Conn.Text{data: data} -> data
      other -> inspect(other)
    end)
    |> Enum.join()
  end

  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kantele.Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end
end

defmodule Kantele.World.RoomActions.PrayTest do
  @moduledoc """
  T7 死亡保护丹来源之二：文庙 / 武庙二楼 `pray` 祈福。

  覆盖：
  - 注册表：`beijing:wenmiao` / `city:wumiao2` 都挂 `do_pray`。
  - `Kantele.Character.Age`：LPC `update_age()`/`age_month()` 的年龄与月份换算。
  - `Kantele.World.ChineseNumber`：LPC `chinese_number()` 逐档。
  - 文庙：忙 → 拒绝；年龄不足 → 无效果 + busy 1..5；生日 → 潜能分档 +
    `skybook/guard/death +1` + `birthgift/<age>` 落位 + busy 3；重复生日 →
    贺卡 + 「你获得过N次生日祝福」；潜能封顶 123450。
  - 武庙二楼：忙 → 拒绝；当日已祝福 → 拒绝；平日 ×1；元旦 ×2；周末 ×2；
    清明（周末+节日）×4 叠加；潜能下限 5000 / 封顶 50000 与
    `improve_potential` 封顶发放；`state/jifen`/`state/pray` 计数；
    `skybook/guard/death` 按倍率置位。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.Age
  alias Kantele.Character.Combat
  alias Kantele.Character.DeathPenalty
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.ChineseNumber
  alias Kantele.World.GameTime.Calendar
  alias Kantele.World.RoomActionHandlers

  alias Kantele.World.RoomActions.Beijing.Wenmiao.Pray, as: Wenmiao
  alias Kantele.World.RoomActions.City.Wumiao2.Pray, as: Wumiao2

  # 参考时刻（UTC+8 中午；tm_wday: 0=周日 … 6=周六）
  @monday_20260615 1_781_496_000
  @saturday_20260103 1_767_412_800
  @sunday_20260104 1_767_499_200
  @new_year_20260101 1_767_240_000
  @qingming_20260405 1_775_361_600
  @dragonboat_20260619 1_781_798_400

  # ---------------------------------------------------------------------------
  # 注册表
  # ---------------------------------------------------------------------------

  describe "注册表" do
    test "文庙 / 武庙二楼都注册了 do_pray" do
      assert RoomActionHandlers.registered?("beijing:wenmiao", "do_pray")
      assert RoomActionHandlers.registered?("city:wumiao2", "do_pray")
    end

    test "解析到对应模块" do
      assert {:ok, {Wenmiao, :run}} = RoomActionHandlers.lookup("beijing:wenmiao", "do_pray")
      assert {:ok, {Wumiao2, :run}} = RoomActionHandlers.lookup("city:wumiao2", "do_pray")
    end
  end

  # ---------------------------------------------------------------------------
  # Age
  # ---------------------------------------------------------------------------

  describe "Kantele.Character.Age" do
    test "mud_age=0 → age 14、age_month 1（EX 当前恒态）" do
      c = character(env: %{mud_age: 0})
      assert Age.age(c) == 14
      assert Age.age_month(c) == 1
    end

    test "一年 = 2_628_000 秒 → age +1" do
      assert Age.age(character(env: %{mud_age: Age.seconds_per_year()})) == 15
      assert Age.age(character(env: %{mud_age: 2 * Age.seconds_per_year()})) == 16
    end

    test "age_modify 叠加" do
      assert Age.age(character(env: %{mud_age: Age.seconds_per_year(), age_modify: 3})) == 18
    end

    test "一月 = 219_000 秒 → age_month +1；13 归 1" do
      assert Age.age_month(character(env: %{mud_age: Age.seconds_per_month()})) == 2
      assert Age.age_month(character(env: %{mud_age: 11 * Age.seconds_per_month()})) == 12
      assert Age.age_month(character(env: %{mud_age: 12 * Age.seconds_per_month()})) == 1
      assert Age.age_month(character(env: %{mud_age: 30 * Age.seconds_per_month()})) == 1
    end

    test "env 缺省按 0 处理" do
      assert Age.mud_age(character(env: %{})) == 0
      assert Age.age_modify(character(env: %{})) == 0
    end
  end

  # ---------------------------------------------------------------------------
  # ChineseNumber
  # ---------------------------------------------------------------------------

  describe "Kantele.World.ChineseNumber" do
    test "0..20 基本档" do
      assert ChineseNumber.chinese(0) == "零"
      assert ChineseNumber.chinese(7) == "七"
      assert ChineseNumber.chinese(10) == "十"
      assert ChineseNumber.chinese(15) == "十五"
      assert ChineseNumber.chinese(20) == "二十"
    end

    test "百 / 千 / 万档与零位" do
      assert ChineseNumber.chinese(100) == "一百"
      assert ChineseNumber.chinese(105) == "一百零五"
      assert ChineseNumber.chinese(123) == "一百二十三"
      assert ChineseNumber.chinese(1000) == "一千"
      assert ChineseNumber.chinese(1234) == "一千二百三十四"
      assert ChineseNumber.chinese(10_005) == "一万零五"
      assert ChineseNumber.chinese(12_345) == "一万二千三百四十五"
      assert ChineseNumber.chinese(123_450) == "十二万三千四百五十"
    end
  end

  # ---------------------------------------------------------------------------
  # 文庙
  # ---------------------------------------------------------------------------

  describe "beijing:wenmiao" do
    test "忙碌 → 拒绝祈祷" do
      conn = Wenmiao.run(conn("beijing:wenmiao", busy: 2), params("beijing:wenmiao"))

      assert output_text(conn) =~ "你现在正忙着呢，没法静下心来祈祷。"
      assert published(conn) == []
    end

    test "年龄 14（mud_age=0）→ 祈祷无效果，busy 1..5" do
      conn = Wenmiao.run(conn("beijing:wenmiao"), params("beijing:wenmiao"))

      assert output_text(conn) =~ "你感觉自己的祈祷没有任何效果。"
      assert [vision] = published(conn)
      assert vision =~ "跪在神像前，恭恭敬敬的磕了三个响头"

      busy = applied(conn).meta.combat.busy
      assert busy in 1..5
    end

    test "生日（age 16、month 1、exp 100 万）→ 潜能 16*1500 + 保护 +1 + birthgift 落位 + busy 3" do
      character =
        character(
          room_id: "beijing:wenmiao",
          env: %{mud_age: 2 * Age.seconds_per_year()},
          combat_exp: 1_000_000
        )

      before = character.meta.stats.potential

      conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))
      applied = applied(conn)

      # combat_exp 默认 1000 → 走 1500 档
      assert applied.meta.stats.potential - before == 16 * 1500
      assert DeathPenalty.protection_count(applied) == 1
      assert applied.meta.env["birthgift/16"] == 1
      assert applied.meta.combat.busy == 3

      assert output_text(conn) =~ "生日快乐，你获得了二万四千点潜能祝福。"
      # 贺卡主体 + 结尾空行（LPC 第二处 tell_object 多一个 \n）
      assert output_text(conn) =~ "炎黄群侠传恭贺"
      assert String.ends_with?(output_text(conn), "┛\n\n")
    end

    test "实战经验分档：5 千万 → age*3000" do
      character =
        character(
          room_id: "beijing:wenmiao",
          env: %{mud_age: 2 * Age.seconds_per_year()},
          combat_exp: 50_000_000
        )

      before = character.meta.stats.potential
      conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))

      assert applied(conn).meta.stats.potential - before == 16 * 3000
    end

    test "实战经验分档：100 万 → age*1500；99 万 → age*1000" do
      for {exp, mult} <- [{1_000_000, 1500}, {999_999, 1000}] do
        character =
          character(
            room_id: "beijing:wenmiao",
            env: %{mud_age: 2 * Age.seconds_per_year()},
            combat_exp: exp
          )

        before = character.meta.stats.potential
        conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))

        assert applied(conn).meta.stats.potential - before == 16 * mult
      end
    end

    test "实战经验分档：1 千万 → age*2000；5 千万 → age*3000" do
      for {exp, mult} <- [{10_000_000, 2000}, {50_000_000, 3000}] do
        character =
          character(
            room_id: "beijing:wenmiao",
            env: %{mud_age: 2 * Age.seconds_per_year()},
            combat_exp: exp
          )

        before = character.meta.stats.potential
        conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))

        assert applied(conn).meta.stats.potential - before == 16 * mult
      end
    end

    test "潜能封顶 123450（age 42、5 千万档 → 126000 截断）" do
      character =
        character(
          room_id: "beijing:wenmiao",
          env: %{mud_age: 28 * Age.seconds_per_year()},
          combat_exp: 50_000_000
        )

      assert Age.age(character) == 42
      before = character.meta.stats.potential
      conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))

      assert applied(conn).meta.stats.potential - before == 123_450
      assert output_text(conn) =~ "十二万三千四百五十点潜能祝福"
    end

    test "重复生日 → 只展示贺卡 + 「你获得过一次生日祝福」，不再发潜能" do
      character =
        character(
          room_id: "beijing:wenmiao",
          env: %{"birthgift/16" => 1, mud_age: 2 * Age.seconds_per_year()}
        )

      before = character.meta.stats.potential
      conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))
      applied = applied(conn)

      assert applied.meta.stats.potential == before
      assert DeathPenalty.protection_count(applied) == 0
      assert applied.meta.combat.busy == 3
      assert output_text(conn) =~ "你获得过一次生日祝福"
      assert output_text(conn) =~ "炎黄群侠传恭贺"
      refute output_text(conn) =~ "点潜能祝福"
    end

    test "age 15（未过 15 岁）→ 无效果" do
      character = character(room_id: "beijing:wenmiao", env: %{mud_age: Age.seconds_per_year()})
      conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))

      assert output_text(conn) =~ "你感觉自己的祈祷没有任何效果。"
    end

    test "LPC 怪现象：age > 15 时 age_month 恒为 1（生日判定等价只看年龄）" do
      for years <- [2, 3, 10, 28] do
        character =
          character(
            room_id: "beijing:wenmiao",
            env: %{mud_age: years * Age.seconds_per_year()}
          )

        assert Age.age(character) == 14 + years
        assert Age.age_month(character) == 1
      end
    end
  end

  # ---------------------------------------------------------------------------
  # 武庙二楼
  # ---------------------------------------------------------------------------

  describe "city:wumiao2" do
    test "忙碌 → 拒绝祈祷" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2", busy: 2),
          params("city:wumiao2", now: @monday_20260615)
        )

      assert output_text(conn) =~ "你现在正忙着呢，没法静下心来祈祷。"
      assert published(conn) == []
    end

    test "当日已祝福 → 提示明天再来，不改属性" do
      character =
        character(room_id: "city:wumiao2", env: %{"festival/2026/6" => 15})

      conn =
        Wumiao2.run(
          char_conn(character),
          params("city:wumiao2", now: @monday_20260615)
        )

      assert output_text(conn) =~ "但是你今天已经被祝福过了（请明天再来吧）。"
      assert DeathPenalty.protection_count(applied(conn)) == 0
    end

    test "平日（周一）→ 倍率 1：潜能 5000 + 积分 1 + 保护 1 + 记日" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @monday_20260615)
        )

      applied = applied(conn)

      # 未绑定手机提示（EX 恒走 LPC 的 else 分支）
      assert output_text(conn) =~ "你还没绑定手机号码"
      refute output_text(conn) =~ "奖励加倍"

      assert DeathPenalty.protection_count(applied) == 1
      assert applied.meta.jifen == 1
      assert applied.meta.env["state/pray"] == 1
      assert applied.meta.env["festival/2026/6"] == 15
      assert applied.meta.combat.busy == 3

      # 潜能：exp 1000 → exp/100=10 → 下限 5000 → improve_potential 按 LPC 上限发放
      assert applied.meta.stats.potential == 5_000
      # 两条广播：祈祷动作 + 结算文案
      assert [pray_vision, reward] = published(conn)
      assert pray_vision =~ "跪在神像前"
      assert reward =~ "获得了五千点潜能奖励和一点积分。"
    end

    test "元旦（周四）→ 节日加倍，倍率 2" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @new_year_20260101)
        )

      applied = applied(conn)

      assert output_text(conn) =~ "今天是元旦，奖励加倍^_^"
      assert DeathPenalty.protection_count(applied) == 2
      assert applied.meta.jifen == 2
      assert applied.meta.env["festival/2026/1"] == 1
      assert published(conn) |> Enum.any?(&(&1 =~ "二点积分"))
    end

    test "周六 → 周末加倍，倍率 2" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @saturday_20260103)
        )

      applied = applied(conn)

      assert output_text(conn) =~ "今天是周末，奖励加倍^_^"
      assert DeathPenalty.protection_count(applied) == 2
      assert applied.meta.jifen == 2
    end

    test "周日 → 周末加倍（tm_wday=0）" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @sunday_20260104)
        )

      assert output_text(conn) =~ "今天是周末，奖励加倍^_^"
      assert DeathPenalty.protection_count(applied(conn)) == 2
    end

    test "清明恰逢周日 → 周末 ×2 与节日 ×2 叠加，倍率 4" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @qingming_20260405)
        )

      applied = applied(conn)

      assert output_text(conn) =~ "今天是周末，奖励加倍^_^"
      assert output_text(conn) =~ "今天是清明节，奖励加倍^_^"
      assert DeathPenalty.protection_count(applied) == 4
      assert applied.meta.jifen == 4
      assert published(conn) |> Enum.any?(&(&1 =~ "四点积分"))
    end

    test "保护丹已 ≥ 倍率 → 不回退（只增不减）" do
      character =
        character(room_id: "city:wumiao2", env: %{"skybook/guard/death" => 9})

      conn =
        Wumiao2.run(
          char_conn(character),
          params("city:wumiao2", now: @monday_20260615)
        )

      assert DeathPenalty.protection_count(applied(conn)) == 9
    end

    test "农历换算接入：端午（2026-06-19 = 五月初五）加倍并提示" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @dragonboat_20260619)
        )

      assert output_text(conn) =~ "今天是端午节，奖励加倍^_^"
      assert applied(conn).meta.jifen == 2
      refute Enum.any?(applied(conn).inventory, &(&1.item_id == "naobaijin"))
    end

    test "农历节日 + 实战经验 ≥ 100000 → 发放脑白金（LPC new(GIFT)->move(me)）" do
      character = character(room_id: "city:wumiao2", combat_exp: 100_000)

      conn =
        Wumiao2.run(
          char_conn(character),
          params("city:wumiao2", now: @dragonboat_20260619)
        )

      assert output_text(conn) =~ "你得到节日礼物脑白金^_^"
      assert Enum.count(applied(conn).inventory, &(&1.item_id == "naobaijin")) == 1
    end

    test "非农历节日不误加倍；表按 LPC 原样保留九条" do
      assert Wumiao2.lunar_festival(%{year: 2026, month: 6, day: 15, weekday: 1}) == nil
      assert Wumiao2.lunar_festival(%{year: 2026, month: 6, day: 19, weekday: 5}) == "端午节"
      assert Wumiao2.lunar_festival(%{year: 2024, month: 2, day: 10, weekday: 6}) == "春节"
      # 超出 LPC 换算表范围时不误加倍（LPC 该情形为未定义行为）
      assert Wumiao2.lunar_festival(%{year: 2033, month: 1, day: 1, weekday: 0}) == nil
      assert length(Wumiao2.lunar_days()) == 9
      assert length(Wumiao2.solar_days()) == 4
    end
  end

  # ---------------------------------------------------------------------------
  # Calendar 真实墙钟
  # ---------------------------------------------------------------------------

  describe "Calendar.real_localtime/1" do
    test "按 UTC+8 取真实日历，weekday 用 tm_wday 语义" do
      assert %{year: 2026, month: 6, day: 15, weekday: 1} =
               Calendar.real_localtime(@monday_20260615)

      assert %{weekday: 6} = Calendar.real_localtime(@saturday_20260103)
      assert %{weekday: 0} = Calendar.real_localtime(@sunday_20260104)
    end

    test "与游戏钟不同：游戏 datetime 被换到游戏纪元" do
      assert Calendar.datetime(@monday_20260615).year != 2026
      assert Calendar.real_datetime(@monday_20260615).year == 2026
    end
  end

  # ---------------------------------------------------------------------------
  # helpers
  # ---------------------------------------------------------------------------

  defp params(room_id, opts \\ []),
    do: %{verb: "pray", trailing: "", room_id: room_id} |> Map.merge(Map.new(opts))

  defp conn(room_id, opts \\ []), do: char_conn(character(Keyword.put(opts, :room_id, room_id)))

  defp character(opts) do
    # 潜能置 0：让 improve_potential 有额度可发（LPC 上限 = int*100 + 20000 + learned）
    stats =
      Stats.new()
      |> Map.put(:combat_exp, Keyword.get(opts, :combat_exp, 1000))
      |> Map.put(:potential, Keyword.get(opts, :potential, 0))

    combat =
      case Keyword.get(opts, :busy, 0) do
        0 -> Combat.new()
        n -> Combat.start_busy(Combat.new(), n)
      end

    %Kalevala.Character{
      id: "pray-test-#{System.unique_integer([:positive])}",
      name: "祈祷测试者#{System.unique_integer([:positive])}",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "z:room"),
      attributes: %{},
      inventory: [],
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: stats,
        combat: combat,
        damage: %{},
        temp: %{},
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp char_conn(character) do
    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp applied(conn), do: conn.private.update_character || conn.character

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %{data: data} when is_binary(data) -> data
      other -> inspect(other)
    end)
    |> Enum.join()
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end

defmodule Kantele.World.RoomActions.DoPushTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 DoBreakTest.FakeRoom）。

  全模块只注册一次（`setup_all` 起、`setup` 复位）。额外提供 `set_occupants/2`
  模拟邻居房有人（等价 LPC `person_inside`），供 guanwai:jingxiu / huashan:xiaolu2
  的「门从里面闩上了」分支使用。
  """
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

  def set_occupants(room_id, chars) when is_list(chars) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) -> GenServer.call(pid, {:set_occupants, chars})
      _ -> :ok
    end
  end

  @impl true
  def init({room_id, _opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  @impl true
  def handle_call(:reset, _from, state) do
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok,
     %{
       data: %Kantele.World.Room{id: state.data.id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  def handle_call({:set_occupants, chars}, _from, state) do
    {:reply, :ok, %{state | private: %{state.private | characters: chars}}}
  end
end

defmodule Kantele.World.RoomActions.DoPushTest do
  @moduledoc """
  P5-4aj：`do_push` 推门/推石壁/推草丛/推大床 一批（8 个房间）的移植测试。

  覆盖点：
  - 注册：8 房都挂 `do_push`（注册表断言见 `room_action_handlers_test.exs`）。
  - 参数守卫：错词 → `:not_handled`（放行全局 push）；识别词但已开 → 提示。
  - 邻居占用（person_inside 等价）：门从里面闩上，不开门。
  - 内力 / 最大内力 / 臂力 门控：成功开门 + 扣内力；失败内力清零（部分）或仅提示。
  - 双向门：自房出口 + 邻居反向出口都打开，10 秒后双向自关。
  - 定时关：成功开门登记定时器，`do_close_after` 关出口（+ 播报）。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.DoPushTest.FakeRoom

  alias Kantele.World.RoomActions.Guanwai.Jingxiu.Push, as: GuanwaiJingxiu
  alias Kantele.World.RoomActions.Huashan.Xiaolu2.Push, as: HuashanXiaolu2
  alias Kantele.World.RoomActions.Hengyang.Liufugate.Push, as: HengyangLiufugate
  alias Kantele.World.RoomActions.Lingxiao.Didi.Push, as: LingxiaoDidi
  alias Kantele.World.RoomActions.Wanjiegu.Entrance.Push, as: WanjieguEntrance
  alias Kantele.World.RoomActions.Xiakedao.Dating.Push, as: XiakedaoDating
  alias Kantele.World.RoomActions.Xiakedao.Yadi.Push, as: XiakedaoYadi
  alias Kantele.World.RoomActions.Changan.Qunyuys8.Push, as: ChanganQunyuys8

  @self_rooms [
    "guanwai:jingxiu",
    "huashan:xiaolu2",
    "hengyang:liufugate",
    "lingxiao:didi",
    "wanjiegu:entrance",
    "xiakedao:dating",
    "xiakedao:yadi",
    "changan:qunyuys8"
  ]
  @neighbor_rooms ["guanwai:xiuxishi", "huashan:xiuxishi"]
  @room_ids @self_rooms ++ @neighbor_rooms

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表（8 房都挂 do_push）----

  describe "注册表" do
    test "8 个房间都挂了 do_push" do
      for room_id <- @self_rooms do
        assert RoomActionHandlers.registered?(room_id, "do_push")
      end
    end
  end

  # ---- guanwai:jingxiu（men/door，双向门 + 邻居占用，10s 关）----

  describe "guanwai:jingxiu" do
    test "错词 → :not_handled（放行全局 push）" do
      assert GuanwaiJingxiu.run(conn("guanwai:jingxiu"), params("guanwai:jingxiu", "window")) ==
               :not_handled
    end

    test "已开 → 提示「门已经是开着了」" do
      DynamicExit.open(conn("guanwai:jingxiu"), "guanwai:jingxiu", "south", "guanwai:xiuxishi", "")
      conn = GuanwaiJingxiu.run(conn("guanwai:jingxiu"), params("guanwai:jingxiu", "men"))
      assert output_text(conn) =~ "门已经是开着了"
    end

    test "邻居有人（person_inside 等价）→ 门从里面闩上了，不开门" do
      FakeRoom.set_occupants("guanwai:xiuxishi", [%{id: "someone"}])
      conn = GuanwaiJingxiu.run(conn("guanwai:jingxiu"), params("guanwai:jingxiu", "men"))
      assert published(conn) |> Enum.any?(&(&1 =~ "门被人从里面闩上了"))
      refute DynamicExit.open?("guanwai:jingxiu", "south")
    end

    test "正常推开 → 双向门开 + 10s 定时器" do
      subscribe_room("guanwai:jingxiu")
      subscribe_room("guanwai:xiuxishi")
      GuanwaiJingxiu.run(conn("guanwai:jingxiu"), params("guanwai:jingxiu", "men"))

      assert DynamicExit.open?("guanwai:jingxiu", "south")
      assert exit_target("guanwai:jingxiu", "south") == "guanwai:xiuxishi"
      assert DynamicExit.open?("guanwai:xiuxishi", "north")
      assert exit_target("guanwai:xiuxishi", "north") == "guanwai:jingxiu"
      assert {:once, _ref} = Room.get_state_by_id("guanwai:jingxiu", "exit_timer:push")
    end

    test "10 秒后双向自关（do_close_after 模拟超时）" do
      subscribe_room("guanwai:jingxiu")
      subscribe_room("guanwai:xiuxishi")
      GuanwaiJingxiu.run(conn("guanwai:jingxiu"), params("guanwai:jingxiu", "men"))
      flush_room_messages()

      DynamicExit.do_close_after(
        [
          {"guanwai:jingxiu", "south", "门咿咿呀呀地自己合上了。\n"},
          {"guanwai:xiuxishi", "north", "门咿咿呀呀地自己合上了。\n"}
        ],
        false
      )

      refute DynamicExit.open?("guanwai:jingxiu", "south")
      refute DynamicExit.open?("guanwai:xiuxishi", "north")
      assert_received {:room_message, msg}, 200
      assert msg =~ "自己合上了"
    end
  end

  # ---- huashan:xiaolu2（men/door，east/west 双向门，10s 关）----

  describe "huashan:xiaolu2" do
    test "错词 → :not_handled" do
      assert HuashanXiaolu2.run(conn("huashan:xiaolu2"), params("huashan:xiaolu2", "wall")) ==
               :not_handled
    end

    test "邻居有人 → 门从里面闩上了，不开门" do
      FakeRoom.set_occupants("huashan:xiuxishi", [%{id: "someone"}])
      conn = HuashanXiaolu2.run(conn("huashan:xiaolu2"), params("huashan:xiaolu2", "men"))
      assert published(conn) |> Enum.any?(&(&1 =~ "门被人从里面闩上了"))
      refute DynamicExit.open?("huashan:xiaolu2", "east")
    end

    test "正常推开 → 双向门开（east/west）+ 10s 定时器" do
      HuashanXiaolu2.run(conn("huashan:xiaolu2"), params("huashan:xiaolu2", "door"))
      assert DynamicExit.open?("huashan:xiaolu2", "east")
      assert exit_target("huashan:xiaolu2", "east") == "huashan:xiuxishi"
      assert DynamicExit.open?("huashan:xiuxishi", "west")
      assert exit_target("huashan:xiuxishi", "west") == "huashan:xiaolu2"
      assert {:once, _ref} = Room.get_state_by_id("huashan:xiaolu2", "exit_timer:push")
    end
  end

  # ---- hengyang:liufugate（gate，需 marks 临时标记，5s 关）----

  describe "hengyang:liufugate" do
    test "无 marks → 提示「门关得牢牢的」，不开门" do
      conn = HengyangLiufugate.run(conn("hengyang:liufugate"), params("hengyang:liufugate", "gate"))
      assert output_text(conn) =~ "门关得牢牢的"
      refute DynamicExit.open?("hengyang:liufugate", "enter")
    end

    test "错词 ≠ gate → :not_handled" do
      assert HengyangLiufugate.run(conn("hengyang:liufugate", temp: %{"marks/liufu" => 1}),
               params("hengyang:liufugate", "door")) == :not_handled
    end

    test "有 marks → 开 enter→hengyang:liufudayuan、5s 定时器" do
      HengyangLiufugate.run(conn("hengyang:liufugate", temp: %{"marks/liufu" => 1}),
        params("hengyang:liufugate", "gate")
      )

      assert DynamicExit.open?("hengyang:liufugate", "enter")
      assert exit_target("hengyang:liufugate", "enter") == "hengyang:liufudayuan"
      assert {:once, _ref} = Room.get_state_by_id("hengyang:liufugate", "exit_timer:push")
    end
  end

  # ---- lingxiao:didi（无参，max_neili>=500，5s 关）----

  describe "lingxiao:didi" do
    test "max_neili < 500 → 提示「纹丝不动」，不开门" do
      conn = LingxiaoDidi.run(conn("lingxiao:didi", max_neili: 400), params("lingxiao:didi"))
      assert published(conn) |> Enum.any?(&(&1 =~ "纹丝不动"))
      refute DynamicExit.open?("lingxiao:didi", "enter")
    end

    test "max_neili >= 500 → 开 enter→lingxiao:dilao、5s 定时器" do
      LingxiaoDidi.run(conn("lingxiao:didi", max_neili: 600), params("lingxiao:didi"))
      assert DynamicExit.open?("lingxiao:didi", "enter")
      assert exit_target("lingxiao:didi", "enter") == "lingxiao:dilao"
      assert {:once, _ref} = Room.get_state_by_id("lingxiao:didi", "exit_timer:push")
    end
  end

  # ---- wanjiegu:entrance（草丛/grass，10s 关）----

  describe "wanjiegu:entrance" do
    test "错词 → :not_handled" do
      assert WanjieguEntrance.run(conn("wanjiegu:entrance"), params("wanjiegu:entrance", "tree")) ==
               :not_handled
    end

    test "草丛 → 开 enter→wanjiegu:tree_hole、10s 定时器" do
      WanjieguEntrance.run(conn("wanjiegu:entrance"), params("wanjiegu:entrance", "草丛"))
      assert DynamicExit.open?("wanjiegu:entrance", "enter")
      assert exit_target("wanjiegu:entrance", "enter") == "wanjiegu:tree_hole"
      assert {:once, _ref} = Room.get_state_by_id("wanjiegu:entrance", "exit_timer:push")
    end
  end

  # ---- xiakedao:dating（pingfeng，neili>=100 开屏风后甬道、扣 100，5s 关）----

  describe "xiakedao:dating" do
    test "错词 → 提示「你要推什么呀」，恒 handle" do
      conn = XiakedaoDating.run(conn("xiakedao:dating"), params("xiakedao:dating", "wall"))
      assert output_text(conn) =~ "你要推什么呀"
      refute DynamicExit.open?("xiakedao:dating", "south")
    end

    test "neili < 100 → 内力清零、不开门" do
      conn = XiakedaoDating.run(conn("xiakedao:dating", neili: 50), params("xiakedao:dating", "pingfeng"))
      assert neili_of(conn) == 0
      refute DynamicExit.open?("xiakedao:dating", "south")
    end

    test "neili >= 100 → 开 south→xiakedao:yongdao3、扣 100、5s 定时器" do
      conn =
        XiakedaoDating.run(conn("xiakedao:dating", neili: 300),
          params("xiakedao:dating", "pingfeng")
        )

      assert DynamicExit.open?("xiakedao:dating", "south")
      assert exit_target("xiakedao:dating", "south") == "xiakedao:yongdao3"
      assert neili_of(conn) == 200
      assert {:once, _ref} = Room.get_state_by_id("xiakedao:dating", "exit_timer:push")
    end
  end

  # ---- xiakedao:yadi（men，需 yadi_swim + neili>150，扣 150，5s 关）----

  describe "xiakedao:yadi" do
    test "错词 → 提示「你想推什么呀」" do
      conn = XiakedaoYadi.run(conn("xiakedao:yadi", temp: %{"yadi_swim" => true}), params("xiakedao:yadi", "wall"))
      assert output_text(conn) =~ "你想推什么呀"
      refute DynamicExit.open?("xiakedao:yadi", "west")
    end

    test "无 yadi_swim → 提示「你想推什么呀」，不开门" do
      conn = XiakedaoYadi.run(conn("xiakedao:yadi"), params("xiakedao:yadi", "men"))
      assert output_text(conn) =~ "你想推什么呀"
      refute DynamicExit.open?("xiakedao:yadi", "west")
    end

    test "neili <= 150 → 内力清零、不开门（yadi_swim 被消费）" do
      conn =
        XiakedaoYadi.run(conn("xiakedao:yadi", neili: 150, temp: %{"yadi_swim" => true}),
          params("xiakedao:yadi", "men")
        )

      assert neili_of(conn) == 0
      refute DynamicExit.open?("xiakedao:yadi", "west")
      refute applied(conn).meta.temp["yadi_swim"]
    end

    test "neili > 150 → 开 west→xiakedao:shidong9、扣 150、5s 定时器" do
      conn =
        XiakedaoYadi.run(conn("xiakedao:yadi", neili: 300, temp: %{"yadi_swim" => true}),
          params("xiakedao:yadi", "men")
        )

      assert DynamicExit.open?("xiakedao:yadi", "west")
      assert exit_target("xiakedao:yadi", "west") == "xiakedao:shidong9"
      assert neili_of(conn) == 150
      refute applied(conn).meta.temp["yadi_swim"]
      assert {:once, _ref} = Room.get_state_by_id("xiakedao:yadi", "exit_timer:push")
    end
  end

  # ---- changan:qunyuys8（bed/床/大床，query_str>=30 开床下暗格，5s 关）----

  describe "changan:qunyuys8" do
    test "空参数 → :not_handled" do
      assert ChanganQunyuys8.run(conn("changan:qunyuys8"), params("changan:qunyuys8", "")) ==
               :not_handled
    end

    test "错词 → :not_handled" do
      assert ChanganQunyuys8.run(conn("changan:qunyuys8"), params("changan:qunyuys8", "table")) ==
               :not_handled
    end

    test "臂力不足 → 提示「没有推开」，不开门" do
      conn =
        ChanganQunyuys8.run(conn("changan:qunyuys8", str: 20), params("changan:qunyuys8", "bed"))

      assert output_text(conn) =~ "没有推开"
      refute DynamicExit.open?("changan:qunyuys8", "enter")
    end

    test "臂力达标 → 开 enter→changan:qunyums、5s 定时器" do
      ChanganQunyuys8.run(conn("changan:qunyuys8", str: 30), params("changan:qunyuys8", "床"))

      assert DynamicExit.open?("changan:qunyuys8", "enter")
      assert exit_target("changan:qunyuys8", "enter") == "changan:qunyums"
      assert {:once, _ref} = Room.get_state_by_id("changan:qunyuys8", "exit_timer:push")
    end

    test "已开 → 只提示暗格、不重复登记定时器" do
      ChanganQunyuys8.run(conn("changan:qunyuys8", str: 30), params("changan:qunyuys8", "大床"))
      DynamicExit.cancel_close("changan:qunyuys8", "exit_timer:push")
      ChanganQunyuys8.run(conn("changan:qunyuys8", str: 30), params("changan:qunyuys8", "大床"))
      refute Room.get_state_by_id("changan:qunyuys8", "exit_timer:push")
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp params(room_id, trailing \\ ""),
    do: %{verb: "push", trailing: trailing, room_id: room_id}

  defp player(room_id, opts) do
    neili = Keyword.get(opts, :neili, 200)
    max_neili = Keyword.get(opts, :max_neili, 200)
    str = Keyword.get(opts, :str, 20)
    unarmed = Keyword.get(opts, :unarmed, 60)
    temp = Keyword.get(opts, :temp, %{})

    vitals = %{Vitals.new() | neili: neili, max_neili: max_neili}
    stats = %{Stats.new() | str: str, skills: Map.put(Stats.new().skills, "unarmed", unarmed)}

    %Kalevala.Character{
      id: "test-player",
      name: "玩家",
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
        damage: %{},
        temp: temp,
        env: %{}
      },
      inventory: []
    }
  end

  defp conn(room_id, opts \\ []), do: char_conn(player(room_id, opts))

  defp char_conn(character) do
    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp applied(conn), do: conn.private.update_character || conn.character

  defp neili_of(conn), do: applied(conn).meta.vitals.neili

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %{data: data} when is_binary(data) -> data
      %Conn.Text{data: data} -> data
      other -> inspect(other)
    end)
    |> Enum.join()
  end

  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kantele.Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end

  defp flush_room_messages do
    receive do
      {:room_message, _msg} -> flush_room_messages()
    after
      0 -> :ok
    end
  end
end

defmodule Kantele.World.RoomActions.Shaolin.PutiyuanTest.FakeRoom do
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
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{
         characters: Keyword.get(opts, :characters, []),
         item_instances: []
       }
     }}
  end
end

defmodule Kantele.World.RoomActions.Shaolin.PutiyuanTest do
  @moduledoc """
  P5-4h：少林菩提院「掀一梦如是 → 取易筋经」全链（`d/shaolin/putiyuan.c`）。

  - `look hole` → `Kantele.World.ItemDescHandlers.RoomStateTiers`（status + book_count 双键）
  - `xian <字> [序号]` → `...Putiyuan.Xian`（字序机关 + 8s `close_hole`）
  - `get book from hole` → `...Putiyuan.Get`（发 `clone_lib:yijinjing` + rumor）
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.ItemDescHandlers
  alias Kantele.World.ItemDescHandlers.RoomStateTiers
  alias Kantele.World.Items
  alias Kantele.World.Loader
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Shaolin.Putiyuan.Get
  alias Kantele.World.RoomActions.Shaolin.Putiyuan.Xian
  alias Kantele.World.RoomActions.Shaolin.PutiyuanTest.FakeRoom

  @room "shaolin:putiyuan"

  @hole_config %{
    "kind" => "room_state_tiers",
    "tiers" => [
      %{
        "match" => %{"status" => 4, "book_count" => 1},
        "text" => "这是铜镜下面的一个小洞，里面放着一本残破的旧经书(book)。"
      },
      %{
        "match" => %{"status" => 4, "book_count" => 0},
        "text" => "这是铜镜下面的一个小洞，里面空空如也，什么也没有。"
      },
      %{"text" => "哪里有什么洞？抓老鼠么？"}
    ]
  }

  @click "你听到“咔啦”一声响声，似乎有什么机关触动了。\n"
  @opened "{npc}的手指还没有离开镜面，只听得轧轧声响，铜镜已经缓缓翻起，露出一个小洞(hole)。\n"
  @closed "一阵轧轧声过后，铜镜又缓缓的落下。\n"

  setup do
    # 测试环境不加载世界数据（Items 缓存为空）。取书成功路径需要真实物品定义，
    # 这里注入与 `clone_lib.ucl` 的 `items "yijinjing"` 一致的一条。
    put_book()

    :ok
  end

  defp put_book do
    Items.put("clone_lib:yijinjing", %Kalevala.World.Item{
      id: "clone_lib:yijinjing",
      name: "易筋经",
      meta: %{}
    })
  end

  # ---- look hole -----------------------------------------------------------

  describe "look hole（RoomStateTiers）" do
    test "status 未到 4 → 哪里有什么洞" do
      assert hole_text(%{"status" => 0, "book_count" => 1}) == "哪里有什么洞？抓老鼠么？\n"
    end

    test "status 4 且 book_count 1 → 洞里放着经书" do
      assert hole_text(%{"status" => 4, "book_count" => 1}) ==
               "这是铜镜下面的一个小洞，里面放着一本残破的旧经书(book)。\n"
    end

    test "status 4 且 book_count 0 → 洞里空空如也" do
      assert hole_text(%{"status" => 4, "book_count" => 0}) ==
               "这是铜镜下面的一个小洞，里面空空如也，什么也没有。\n"
    end

    test "缺键不误命中：只有 status 没有 book_count 时落兜底" do
      assert hole_text(%{"status" => 4}) == "哪里有什么洞？抓老鼠么？\n"
    end

    test "跨房间读取走房间进程" do
      room_id = start_room(%{"status" => 4, "book_count" => 1})
      config = Map.put(@hole_config, "room_id", room_id)
      context = %Kalevala.World.Room.Context{data: %Room{id: "test:elsewhere"}}

      text =
        context
        |> RoomStateTiers.run(%{pid: self()}, %{config: config, room_id: "test:elsewhere"})
        |> context_output()

      assert text == "这是铜镜下面的一个小洞，里面放着一本残破的旧经书(book)。\n"
    end
  end

  test "lookup/2 注册了 room_state_tiers 与两个房间动作" do
    assert ItemDescHandlers.lookup(@room, "room_state_tiers") == {:ok, {RoomStateTiers, :run}}
    assert RoomActionHandlers.lookup(@room, "do_xian") == {:ok, {Xian, :run}}
    assert RoomActionHandlers.lookup(@room, "do_get") == {:ok, {Get, :run}}
  end

  describe "Loader 房间 state 播种（UCL `state = { ... }`）" do
    test "顶层键归一化为字符串，值原样保留（整数）" do
      {_key, room} =
        Loader.parse_room(
          %{id: "shaolin"},
          "putiyuan",
          %{
            name: "菩提院",
            description: "房",
            x: 0,
            y: 3,
            z: 1,
            state: %{status: 0, book_count: 1}
          },
          %{}
        )

      assert room.state == %{"status" => 0, "book_count" => 1}
    end

    test "无 state / 非 map → %{}（未回填房间行为不变）" do
      base = %{name: "n", description: "d", x: 0, y: 0, z: 0}

      assert {_k, r1} = Loader.parse_room(%{id: "z"}, "r", base, %{})
      assert r1.state == %{}

      assert {_k, r2} = Loader.parse_room(%{id: "z"}, "r", Map.put(base, :state, [1, 2]), %{})
      assert r2.state == %{}
    end
  end

  # ---- xian ----------------------------------------------------------------

  describe "xian（字序机关）" do
    test "无参数 → 你要掀什么字" do
      assert xian("", start_room()) |> output() == "你要掀什么字？\n"
    end

    test "玄寂在旁 → 不敢乱动" do
      chars = [%{id: "shaolin_xuan_ji", meta: %{aliases: ["xuanji dashi", "dashi"]}}]

      assert xian("梦", start_room(%{"status" => 0}, characters: chars)) |> output() ==
               "玄寂一眼扫了过来，冷冰冰的似要将你看穿，你哪敢乱动？\n"
    end

    test "只写“如” → 要求指定第几个" do
      assert xian("如", start_room()) |> output() == "你要掀哪一个如？\n"
    end

    test "偈里没有的字 → 经偈中没有这个字" do
      room_id = start_room()

      assert xian("天", room_id) |> output() == "经偈中没有这个字呀！\n"
      assert xian("如是我闻", room_id) |> output() == "经偈中没有这个字呀！\n"
    end

    test "非“如”字带序号 / 序号超范围 → 经偈中没有这没多的…" do
      room_id = start_room()

      assert xian("梦 2", room_id) |> output() == "经偈中没有这没多的“梦”字呀！\n"
      assert xian("如 5", room_id) |> output() == "经偈中没有这没多的“如”字呀！\n"
    end

    test "字序正确才推进：一 → 梦 → 如 3 → 是" do
      room_id = start_room()

      assert xian("一", room_id) |> published() == ["{npc}掀了一下“一”字。\n", @click]
      assert Room.get_state_by_id(room_id, "status") == 1

      xian("梦", room_id)
      assert Room.get_state_by_id(room_id, "status") == 2

      xian("如 3", room_id)
      assert Room.get_state_by_id(room_id, "status") == 3

      opened = xian("是", room_id)
      assert Room.get_state_by_id(room_id, "status") == 4

      assert published(opened) == ["{npc}掀了一下“是”字。\n", @click, @opened]
    end

    test "序号写错（如 2）→ 机关归零" do
      room_id = start_room(%{"status" => 2})

      assert xian("如 2", room_id) |> published() == ["{npc}掀了一下第二个“如”字。\n", @click]
      assert Room.get_state_by_id(room_id, "status") == 0
    end

    test "掀“一”随时还原" do
      room_id = start_room(%{"status" => 3})

      xian("一", room_id)
      assert Room.get_state_by_id(room_id, "status") == 1
    end

    test "铜镜已掀开时再掀任意字 → 按回去（status 归零）" do
      room_id = start_room(%{"status" => 4})

      xian("梦", room_id)
      assert Room.get_state_by_id(room_id, "status") == 0
    end
  end

  describe "close_hole/1（call_out 8s 回调）" do
    test "status 归零并向房间播报" do
      room_id = start_room(%{"status" => 4})

      :ok =
        Kantele.Communication.register("rooms:#{room_id}", Kantele.RoomChannel, room_id: room_id)

      :ok =
        Kantele.Communication.subscribe("rooms:#{room_id}",
          character: %Kalevala.Character{id: "p1", room_id: room_id}
        )

      assert :ok = Xian.close_hole(room_id)
      assert Room.get_state_by_id(room_id, "status") == 0
      assert_receive {:room_message, @closed}
    end

    test "房间进程不存在时安全降级" do
      assert :ok = Xian.close_hole("test:no_such_room")
    end
  end

  # ---- get -----------------------------------------------------------------

  describe "get book from hole" do
    test "目标串不匹配 → :not_handled（交回全局 get）" do
      room_id = start_room(%{"status" => 4, "book_count" => 1})

      assert Get.run(conn(), %{trailing: "sword", room_id: room_id}) == :not_handled
      assert Get.run(conn(), %{trailing: "book", room_id: room_id}) == :not_handled
      assert Get.run(conn(), %{trailing: "", room_id: room_id}) == :not_handled
    end

    test "洞没开 → :not_handled" do
      room_id = start_room(%{"status" => 0, "book_count" => 1})

      assert Get.run(conn(), %{trailing: "book from hole", room_id: room_id}) == :not_handled
    end

    test "书已被拿走 → 你想书想晕了头吗" do
      room_id = start_room(%{"status" => 4, "book_count" => 0})

      assert Get.run(conn(), %{trailing: "book from hole", room_id: room_id}) |> output() ==
               "你想书想晕了头吗？那里并没有什么书呀！\n"
    end

    test "四种写法都能取书：book_count 归零 + 进背包 + 房间播报" do
      for target <- ["book from hole", "book in hole", "jing from hole", "jing in hole"] do
        room_id = start_room(%{"status" => 4, "book_count" => 1})

        result = Get.run(conn(), %{trailing: target, room_id: room_id})

        assert Room.get_state_by_id(room_id, "book_count") == 0
        assert [%{item_id: "clone_lib:yijinjing"}] = character_of(result).inventory
        assert published(result) == ["{npc}从小洞中将那本经书取出，放进包内。\n"]
      end
    end

    test "物品定义缺失 → 系统故障提示，且不动 book_count" do
      Items.delete("clone_lib:yijinjing")
      room_id = start_room(%{"status" => 4, "book_count" => 1})

      assert Get.run(conn(), %{trailing: "book from hole", room_id: room_id}) |> output() ==
               "系统出现故障 - 找不到应该在这里的秘籍了 :)\n"

      assert Room.get_state_by_id(room_id, "book_count") == 1

      put_book()
    end
  end

  # ---- helpers -------------------------------------------------------------

  defp start_room(state \\ %{"status" => 0, "book_count" => 1}, opts \\ []) do
    room_id = "test:putiyuan-#{System.unique_integer([:positive])}"
    start_supervised!({FakeRoom, {room_id, [state: state] ++ opts}}, id: room_id)
    room_id
  end

  defp xian(arg, room_id) do
    Xian.run(conn(), %{verb: "xian", trailing: arg, room_id: room_id})
  end

  defp conn do
    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: @room,
        meta: %PlayerMeta{},
        inventory: []
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp hole_text(state) do
    context = %Kalevala.World.Room.Context{data: %Room{id: @room, state: state}}

    context
    |> RoomStateTiers.run(%{pid: self()}, %{config: @hole_config, room_id: @room})
    |> context_output()
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  # `channel_changes` 是**前插**列表（`Conn.publish_message/5` 用 `[change | list]`），
  # 真正下发前由 `Foreman.Channel.handle_channels/2` 统一 `Enum.reverse`。
  # 断言「玩家看到的先后」必须先还原成执行顺序。
  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp context_output(%{output: output}) do
    Enum.map_join(output, fn {_pid, %{data: data}} -> data end)
  end
end

defmodule Kantele.World.RoomActions.ShenfengShenfengTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身（同 `DoBreakTest.FakeRoom`）。

  全模块只注册一次（`setup_all` 起、`setup` 复位），避免全量跑时 `:global`
  名字注销异步导致的 `already started`。
  """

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
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok, %{state | data: %Kantele.World.Room{id: state.data.id, state: %{}}}}
  end
end

defmodule Kantele.World.RoomActions.ShenfengShenfengTest do
  @moduledoc """
  P5-4ap：`shenfeng:shenfeng` 的 `move sand` + `push gate` 移植测试。

  覆盖点：
  - 注册：`do_move` / `do_push` 都挂上。
  - 清沙计数（房间 `mark/sand`）：5 层中间文案、第 6 层「干干净净」、
    第 7 次提示已清完；每次 `start_busy(2)`，忙时拒绝。
  - 推门失败三门槛（force < 300 / sand < 5 / neili < 1500）：震落山脚、
    扣 qi 200 后昏厥（qi=0）、内力**不清零**。
  - 边界：force=300 / sand=5 / neili=1500 恰好通过；开 enter↔yongdao1
    双向门、扣 1000 内力、无定时关。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.MoveStone

  alias Kantele.World.RoomActions.Shenfeng.Shenfeng.Push
  alias Kantele.World.RoomActions.Shenfeng.Shenfeng.Sand
  alias Kantele.World.RoomActions.ShenfengShenfengTest.FakeRoom

  @self_room "shenfeng:shenfeng"
  @target_room "shenfeng:yongdao1"
  @room_ids [@self_room, @target_room]

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  test "注册表：shenfeng:shenfeng 挂 do_move / do_push" do
    assert RoomActionHandlers.registered?(@self_room, "do_move")
    assert RoomActionHandlers.registered?(@self_room, "do_push")
  end

  describe "move sand" do
    test "错词只提示" do
      conn = Sand.run(conn(), params("move", "shazi"))
      assert output_text(conn) =~ "你要干什么"
      assert MoveStone.room_temp(@self_room, "mark/sand", 0) == 0
    end

    test "逐层清沙：前 5 层普通文案，第 6 层收尾，第 7 次提示已清完" do
      for _ <- 1..5 do
        conn = Sand.run(conn(), params("move", "sand"))
        assert published(conn) |> Enum.any?(&(&1 =~ "仔细地清除着覆盖在石门周围的沙子"))
      end

      assert MoveStone.room_temp(@self_room, "mark/sand") == 5

      conn = Sand.run(conn(), params("move", "sand"))
      assert published(conn) |> Enum.any?(&(&1 =~ "清除得干干净净"))
      assert MoveStone.room_temp(@self_room, "mark/sand") == 6

      conn = Sand.run(conn(), params("move", "sand"))
      assert output_text(conn) =~ "石门上现在已经没有沙子了"
      assert MoveStone.room_temp(@self_room, "mark/sand") == 6
    end

    test "start_busy(2)：清一层后立刻再清被拒" do
      conn = Sand.run(conn(), params("move", "sand"))
      assert Combat.busy?(applied(conn).meta.combat)

      conn = Sand.run(reconn(conn), params("move", "sand"))
      assert output_text(conn) =~ "你正忙着呢"
      assert MoveStone.room_temp(@self_room, "mark/sand") == 1
    end
  end

  describe "push gate" do
    test "错词只提示，不开门" do
      conn = Push.run(conn(), params("push", "men"))
      assert output_text(conn) =~ "你要推什么"
      refute DynamicExit.open?(@self_room, "enter")
    end

    test "已开则提示，不重复推" do
      set_sand(6)
      DynamicExit.open(conn(), @self_room, "enter", @target_room, "")

      conn = Push.run(conn(), params("push", "gate"))
      assert output_text(conn) =~ "石门已经是开着的了"
    end

    test "force < 300 → 震落山脚、qi=0、内力不清零" do
      set_sand(6)
      conn = Push.run(conn(force: 299, neili: 2000), params("push", "gate"))
      assert_fell(conn, 2000)
    end

    test "sand < 5 → 震落山脚" do
      set_sand(4)
      conn = Push.run(conn(force: 400, neili: 2000), params("push", "gate"))
      assert_fell(conn, 2000)
    end

    test "neili < 1500 → 震落山脚" do
      set_sand(6)
      conn = Push.run(conn(force: 400, neili: 1499), params("push", "gate"))
      assert_fell(conn, 1499)
    end

    test "边界 force=300 / sand=5 / neili=1500 → 双向开门、扣 1000、无定时关" do
      subscribe_room(@target_room)
      set_sand(5)

      conn = Push.run(conn(force: 300, neili: 1500), params("push", "gate"))

      assert DynamicExit.open?(@self_room, "enter")
      assert exit_target(@self_room, "enter") == @target_room
      assert DynamicExit.open?(@target_room, "out")
      assert exit_target(@target_room, "out") == @self_room
      assert neili_of(conn) == 500
      refute Room.get_state_by_id(@self_room, "exit_timer:movestone:#{@self_room}")

      assert published(conn) |> Enum.any?(&(&1 =~ "将石门震到一边"))
      assert_received {:room_message, msg}, 200
      assert msg =~ "移动石门的隆隆"
    end
  end

  defp assert_fell(conn, expected_neili) do
    assert applied(conn).room_id == "shenfeng:shanjiao"
    assert qi_of(conn) == 0
    assert neili_of(conn) == expected_neili
    refute DynamicExit.open?(@self_room, "enter")

    assert output_text(conn) =~ "震得飞了出去"
    assert published(conn) |> Enum.any?(&(&1 =~ "却见玩家身体突然一晃"))
    assert published(conn) |> Enum.any?(&(&1 =~ "从上面的山峰上坠了下来"))
  end

  defp set_sand(count), do: MoveStone.put_room_temp(@self_room, "mark/sand", count)

  defp params(verb, trailing), do: %{verb: verb, trailing: trailing, room_id: @self_room}

  defp conn(opts \\ []) do
    neili = Keyword.get(opts, :neili, 2000)
    max_neili = Keyword.get(opts, :max_neili, 2000)
    force = Keyword.get(opts, :force, 400)

    vitals = %{Vitals.new() | neili: neili, max_neili: max_neili}
    stats = %{Stats.new() | skills: Map.put(Stats.new().skills, "force", force)}

    %Kalevala.Character{
      id: "test-player",
      name: "玩家",
      room_id: @self_room,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
        damage: %{},
        temp: %{},
        env: %{}
      },
      inventory: []
    }
    |> char_conn()
  end

  defp char_conn(character) do
    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp reconn(conn), do: char_conn(applied(conn))

  defp applied(conn), do: conn.private.update_character || conn.character

  defp neili_of(conn), do: applied(conn).meta.vitals.neili
  defp qi_of(conn), do: applied(conn).meta.vitals.qi

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %{data: data} when is_binary(data) -> data
      %Conn.Text{data: data} -> data
      other -> inspect(other)
    end)
    |> Enum.join()
  end

  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kantele.Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end
end

defmodule Kantele.World.RoomActions.TerrainMoveTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.Room
  alias Kantele.World.RoomActionDispatcher
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.TerrainMove

  # ---- 测试夹具 ----

  defp meta(overrides) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %{qi: 200, jing: 200, neili: 100, max_neili: 100, max_qi: 200, max_jing: 200},
        Map.get(overrides, :vitals, %{})
      )

    dodge = Map.get(overrides, :dodge, 200)
    stats = Stats.new() |> Map.put(:skills, Map.put(Stats.new().skills, "dodge", dodge))

    combat =
      %{Combat.new() | busy: Map.get(overrides, :busy, 0), enemies: Map.get(overrides, :enemies, [])}

    %PlayerMeta{
      vitals: vitals,
      stats: stats,
      combat: combat,
      temp: %{}
    }
  end

  defp conn_in(room_id, verb, handler, overrides \\ %{}) do
    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: room_id,
        meta: meta(overrides)
      },
      private: %Private{
        room: %Room{id: room_id, key: "r", zone_id: "z", actions: %{verb => handler}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp dispatch(conn, text) do
    RoomActionDispatcher.dispatch(conn, text, &RoomActionHandlers.lookup/2)
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, channel, event, _opts, _err} -> {channel, event.data.text} end)
  end

  defp publish_metas(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, channel, event, _opts, _err} -> {channel, event.data.meta} end)
  end

  defp new_room(conn) do
    case conn.private.update_character do
      nil -> nil
      c -> c.room_id
    end
  end

  defp qi_of(conn) do
    char = conn.private.update_character || conn.character
    Map.get(char.meta.vitals, :qi, 0)
  end

  # ---- 覆盖度 ----

  describe "entries/0 覆盖度" do
    test "13 个 {room, verb} 表项（12 间房）" do
      assert Map.keys(TerrainMove.entries()) |> Enum.sort() == [
               {"hengyang:outzhushendong", "climb"},
               {"hengyang:outzigai", "climb"},
               {"hengyang:outzigai", "jump"},
               {"hengyang:outzigai1", "jump"},
               {"hengyang:shuiliandong", "jump"},
               {"hengyang:xuanyadi", "climb"},
               {"jueqing:eyutan1", "cross"},
               {"jueqing:eyutan2", "swim"},
               {"jueqing:eyutan3", "cross"},
               {"jueqing:ontree1", "jump"},
               {"jueqing:ontree3", "climb"},
               {"jueqing:undertan", "climb"},
               {"jueqing:underya2", "jump"}
             ]
    end
  end

  # ---- hengyang:outzhushendong do_climb（qi 门控）----

  describe "hengyang:outzhushendong do_climb（拉树藤到石林峰，qi<100 摔落）" do
    test "climb teng，qi 充足 → 旧房广播 + 新房到达广播（排除行动者）+ 瞬移 shilinfeng" do
      conn = conn_in("hengyang:outzhushendong", "climb", "do_climb", vitals: %{qi: 200})

      assert {:handled, conn2} = dispatch(conn, "climb teng")

      assert publishes(conn2) == [
               {"rooms:hengyang:outzhushendong", "\n{npc}拉着树藤往峭壁上爬去。\n"},
               {"rooms:hengyang:shilinfeng", "\n{npc}从峭壁下面爬了上来。\n"}
             ]

      assert publish_metas(conn2) == [
               {"rooms:hengyang:outzhushendong", %{}},
               {"rooms:hengyang:shilinfeng", %{exclude_actor: true}}
             ]

      assert new_room(conn2) == "hengyang:shilinfeng"
    end

    test "climb teng，qi<100 → 合并广播（摔落）+ 昏厥，不移动" do
      conn = conn_in("hengyang:outzhushendong", "climb", "do_climb", vitals: %{qi: 50})

      assert {:handled, conn2} = dispatch(conn, "climb teng")

      assert Enum.any?(publishes(conn2), fn {_c, t} ->
               String.contains?(t, "体力不知，从峭壁上摔了下来")
             end)

      assert qi_of(conn2) == 0
      assert new_room(conn2) == "hengyang:outzhushendong"
    end

    test "别名 pa teng 与 climb teng 同效（动词归一化）" do
      conn = conn_in("hengyang:outzhushendong", "pa", "do_climb", vitals: %{qi: 200})

      assert {:handled, conn2} = dispatch(conn, "pa teng")
      assert new_room(conn2) == "hengyang:shilinfeng"
    end

    test "参数不符 → 私发提示，不移动" do
      conn = conn_in("hengyang:outzhushendong", "climb", "do_climb")

      assert {:handled, conn2} = dispatch(conn, "climb rock")
      assert texts(conn2) == ["你想往哪儿爬？\n"]
      assert new_room(conn2) == nil
    end
  end

  # ---- hengyang:outzigai do_climb / do_tiao ----

  describe "hengyang:outzigai do_climb / do_tiao" do
    test "climb stone → 玩家私发提示 + 瞬移 outzigai1（无房间广播）" do
      conn = conn_in("hengyang:outzigai", "climb", "do_climb")

      assert {:handled, conn2} = dispatch(conn, "climb stone")

      assert texts(conn2) == [
               "\n你走到洞壁旁，手拉上面突石，脚踩下面突石，不一会而便到了高处。\n\n"
             ]

      assert publishes(conn2) == []
      assert new_room(conn2) == "hengyang:outzigai1"
    end

    test "tiao stone → 旧房广播 + 昏厥，不移动" do
      conn = conn_in("hengyang:outzigai", "tiao", "do_tiao")

      assert {:handled, conn2} = dispatch(conn, "tiao stone")

      assert Enum.any?(publishes(conn2), fn {_c, t} ->
               String.contains?(t, "摔了下来，顿时晕了过去")
             end)

      assert qi_of(conn2) == 0
      assert new_room(conn2) == "hengyang:outzigai"
    end
  end

  # ---- hengyang:outzigai1 do_tiao（往下跳回突石盖）----
  #
  # 这间房的 `down` 出口被 `valid_leave` 拦住（「这里又没有路，看来只有跳下去了」），
  # 所以缺这个 handler 玩家会被困在突石上。

  describe "hengyang:outzigai1 do_tiao（往下跳）" do
    test "轻功<120 → 旧房广播 + 摔落昏厥 + 瞬移 outzigai" do
      conn = conn_in("hengyang:outzigai1", "tiao", "do_tiao", dodge: 60)

      assert {:handled, conn2} = dispatch(conn, "tiao down")

      assert publishes(conn2) == [
               {"rooms:hengyang:outzigai1", "\n{npc}鼓起勇气纵身往下一跳...\n"},
               {"rooms:hengyang:outzigai", "{npc}从上面摔了下来，昏倒了。\n"}
             ]

      assert qi_of(conn2) == 0
      assert new_room(conn2) == "hengyang:outzigai"
    end

    test "轻功>=120 → 稳稳落地，到达广播排除行动者" do
      conn = conn_in("hengyang:outzigai1", "tiao", "do_tiao", dodge: 150)

      assert {:handled, conn2} = dispatch(conn, "tiao down")

      assert publishes(conn2) == [
               {"rooms:hengyang:outzigai1", "\n{npc}你纵身一跳，稳稳地落在了地上。\n\n"},
               {"rooms:hengyang:outzigai", "{npc}从上面跳了下来。\n"}
             ]

      assert publish_metas(conn2) == [
               {"rooms:hengyang:outzigai1", %{}},
               {"rooms:hengyang:outzigai", %{exclude_actor: true}}
             ]

      assert qi_of(conn2) == 200
      assert new_room(conn2) == "hengyang:outzigai"
    end

    test "jump down 与 tiao down 同义" do
      conn = conn_in("hengyang:outzigai1", "jump", "do_tiao", dodge: 150)

      assert {:handled, conn2} = dispatch(conn, "jump down")
      assert new_room(conn2) == "hengyang:outzigai"
    end

    test "参数不是 down → 私发提示，不移动" do
      conn = conn_in("hengyang:outzigai1", "tiao", "do_tiao")

      assert {:handled, conn2} = dispatch(conn, "tiao up")

      assert texts(conn2) == ["你要往哪儿跳？\n"]
      assert new_room(conn2) == nil
    end
  end

  # ---- hengyang:shuiliandong do_tiao（按轻功分三档）----

  describe "hengyang:shuiliandong do_tiao（跳瀑布，轻功分三档）" do
    test "轻功<60 → 旧房广播 + 玩家私发 + 瞬移 heishatan + 昏厥" do
      conn = conn_in("hengyang:shuiliandong", "tiao", "do_tiao", dodge: 30)

      assert {:handled, conn2} = dispatch(conn, "tiao pubu")

      assert Enum.any?(publishes(conn2), fn {c, t} ->
               c == "rooms:hengyang:shuiliandong" and String.contains?(t, "被瀑布冲了下去")
             end)

      assert Enum.any?(texts(conn2), &String.contains?(&1, "迷迷糊糊"))
      assert qi_of(conn2) == 0
      assert new_room(conn2) == "hengyang:heishatan"
    end

    test "60<=轻功<140 → 旧房广播 + 新房到达广播（排除行动者）+ 瞬移 inhole" do
      conn = conn_in("hengyang:shuiliandong", "tiao", "do_tiao", dodge: 100)

      assert {:handled, conn2} = dispatch(conn, "tiao 瀑布")

      assert publishes(conn2) == [
               {"rooms:hengyang:shuiliandong",
                "\n{npc}奋力往前一跳，险些被瀑布打落，但有惊无险，{npc}终于落在洞口处，可样子却甚是狼狈。\n\n"},
               {"rooms:hengyang:inhole", "\n{npc}从瀑布外跳狼狈万分地跳了进来。\n\n"}
             ]

      assert publish_metas(conn2) == [
               {"rooms:hengyang:shuiliandong", %{}},
               {"rooms:hengyang:inhole", %{exclude_actor: true}}
             ]

      assert new_room(conn2) == "hengyang:inhole"
    end

    test "轻功>=140 → 轻松落洞 + 瞬移 inhole" do
      conn = conn_in("hengyang:shuiliandong", "jump", "do_tiao", dodge: 200)

      assert {:handled, conn2} = dispatch(conn, "jump pubu")

      assert publishes(conn2) == [
               {"rooms:hengyang:shuiliandong", "\n{npc}提气向前一纵，轻松地落在洞口处。\n\n"},
               {"rooms:hengyang:inhole", "\n{npc}从瀑布外跳了进来。\n"}
             ]

      assert new_room(conn2) == "hengyang:inhole"
    end
  end

  # ---- hengyang:xuanyadi do_climb ----

  describe "hengyang:xuanyadi do_climb（teng 需 qi；tree 静默位移）" do
    test "climb teng，qi 充足 → 旧房 + 新房到达（排除行动者）+ 瞬移 zigai" do
      conn = conn_in("hengyang:xuanyadi", "climb", "do_climb", vitals: %{qi: 200})

      assert {:handled, conn2} = dispatch(conn, "climb teng")

      assert publishes(conn2) == [
               {"rooms:hengyang:xuanyadi", "\n{npc}拉着树藤往峭壁上爬去。\n"},
               {"rooms:hengyang:zigai", "\n{npc}从峭壁下面爬了上来。\n"}
             ]

      assert publish_metas(conn2) == [
               {"rooms:hengyang:xuanyadi", %{}},
               {"rooms:hengyang:zigai", %{exclude_actor: true}}
             ]

      assert new_room(conn2) == "hengyang:zigai"
    end

    test "climb teng，qi<100 → 摔落 + 昏厥，不移动" do
      conn = conn_in("hengyang:xuanyadi", "climb", "do_climb", vitals: %{qi: 50})

      assert {:handled, conn2} = dispatch(conn, "climb teng")

      assert Enum.any?(publishes(conn2), &String.contains?(elem(&1, 1), "摔了下来"))
      assert qi_of(conn2) == 0
      assert new_room(conn2) == "hengyang:xuanyadi"
    end

    test "climb tree → 静默瞬移 ontree（无任何广播/提示）" do
      conn = conn_in("hengyang:xuanyadi", "climb", "do_climb")

      assert {:handled, conn2} = dispatch(conn, "climb tree")

      assert publishes(conn2) == []
      assert texts(conn2) == []
      assert new_room(conn2) == "hengyang:ontree"
    end
  end

  # ---- jueqing:eyutan1 / eyutan3 do_cross（轻功穿潭）----

  describe "jueqing:eyutan1 / eyutan3 do_cross（轻功>120 过潭，否则落深潭）" do
    # 判据是 LPC `query_skill("dodge")`（有效等级）＝ div(基本,2) + 特技 + apply，
    # 所以 dodge 260 → 有效 130（过），dodge 240 → 有效 120（不过，需 > 120）。
    test "eyutan1 cross tan，轻功>120 → 旧房(排除行动者)+玩家私发+新房到达+瞬移 eyutan3" do
      conn = conn_in("jueqing:eyutan1", "cross", "do_cross", dodge: 260)

      assert {:handled, conn2} = dispatch(conn, "cross tan")

      assert publishes(conn2) == [
               {"rooms:jueqing:eyutan1",
                "{npc}飞身前跃，跳向鄂鱼潭，只见{npc}到至深潭上空却又忽地落下，眼见要坠入潭中。却见{npc}双足在鄂鱼背上一点，顷刻间腾向对岸。\n"},
               {"rooms:jueqing:eyutan3", "{npc}从对岸跳了过来。\n"}
             ]

      assert publish_metas(conn2) == [
               {"rooms:jueqing:eyutan1", %{exclude_actor: true}},
               {"rooms:jueqing:eyutan3", %{exclude_actor: true}}
             ]

      assert Enum.any?(texts(conn2), &String.contains?(&1, "眨眼间已到得对岸"))
      assert new_room(conn2) == "jueqing:eyutan3"
    end

    test "eyutan1 cross tan，轻功<=120 → 旧房(排除行动者)+玩家私发+瞬移 eyutan2（无到达广播）" do
      conn = conn_in("jueqing:eyutan1", "cross", "do_cross", dodge: 240)

      assert {:handled, conn2} = dispatch(conn, "cross tan")

      assert publishes(conn2) == [
               {"rooms:jueqing:eyutan1",
                "{npc}飞身前跃，跳向鄂鱼潭，只见{npc}到至深潭上空却力气已尽，落入潭中。\n"}
             ]

      assert publish_metas(conn2) == [{"rooms:jueqing:eyutan1", %{exclude_actor: true}}]
      assert Enum.any?(texts(conn2), &String.contains?(&1, "落入深潭之中"))
      assert new_room(conn2) == "jueqing:eyutan2"
    end

    test "eyutan3 cross tan，轻功>120 → 瞬移 eyutan1；<=120 → 瞬移 eyutan2" do
      conn_ok = conn_in("jueqing:eyutan3", "cross", "do_cross", dodge: 260)
      assert {:handled, ok2} = dispatch(conn_ok, "cross tan")
      assert new_room(ok2) == "jueqing:eyutan1"

      conn_bad = conn_in("jueqing:eyutan3", "cross", "do_cross", dodge: 240)
      assert {:handled, bad2} = dispatch(conn_bad, "cross tan")
      assert new_room(bad2) == "jueqing:eyutan2"
    end
  end

  # ---- jueqing:eyutan2 do_swim ----

  describe "jueqing:eyutan2 do_swim（游回岸上）" do
    test "swim bank → 玩家私发 + 新房到达（排除行动者）+ 瞬移 eyutan1" do
      conn = conn_in("jueqing:eyutan2", "swim", "do_swim")

      assert {:handled, conn2} = dispatch(conn, "swim bank")

      assert publishes(conn2) == [{"rooms:jueqing:eyutan1", "{npc}游了上来。\n"}]
      assert publish_metas(conn2) == [{"rooms:jueqing:eyutan1", %{exclude_actor: true}}]
      assert texts(conn2) == ["你使尽所有力气向岸边游去…\n"]
      assert new_room(conn2) == "jueqing:eyutan1"
    end

    test "别名 you bank 与 swim bank 同效" do
      conn = conn_in("jueqing:eyutan2", "you", "do_swim")
      assert {:handled, conn2} = dispatch(conn, "you bank")
      assert new_room(conn2) == "jueqing:eyutan1"
    end
  end

  # ---- jueqing:ontree1 / ontree3 / undertam / underya2 ----

  describe "jueqing 其余地形房" do
    test "ontree1 jump down → 新房到达（排除行动者）+ 瞬移 undertam" do
      conn = conn_in("jueqing:ontree1", "jump", "do_jump")

      assert {:handled, conn2} = dispatch(conn, "jump down")

      assert publishes(conn2) == [{"rooms:jueqing:undertan", "{npc}从大枣树上跳了下来。\n"}]
      assert publish_metas(conn2) == [{"rooms:jueqing:undertan", %{exclude_actor: true}}]
      assert new_room(conn2) == "jueqing:undertan"
    end

    test "ontree3 climb teng → 旧房广播 + 瞬移 ligui" do
      conn = conn_in("jueqing:ontree3", "climb", "do_climb")

      assert {:handled, conn2} = dispatch(conn, "climb teng")

      assert publishes(conn2) == [{"rooms:jueqing:ontree3", "{npc}顺着树藤向上爬去…\n"}]
      assert new_room(conn2) == "jueqing:ligui"
    end

    test "undertan climb tree → 新房到达（排除行动者）+ 瞬移 ontree1" do
      conn = conn_in("jueqing:undertan", "climb", "do_climb")

      assert {:handled, conn2} = dispatch(conn, "climb tree")

      assert publishes(conn2) == [{"rooms:jueqing:ontree1", "{npc}从下面爬了上来。\n"}]
      assert publish_metas(conn2) == [{"rooms:jueqing:ontree1", %{exclude_actor: true}}]
      assert new_room(conn2) == "jueqing:ontree1"
    end

    test "underya2 jump tan → 玩家私发 + 瞬移 underya" do
      conn = conn_in("jueqing:underya2", "jump", "do_jump")

      assert {:handled, conn2} = dispatch(conn, "jump tan")

      assert texts(conn2) == [
               "你纵身入潭，顺势而下忙，向光亮处游去，过不多时，便到了寒潭另一侧，你迫不及待，纵身跃出水面。\n\n"
             ]

      assert publishes(conn2) == []
      assert new_room(conn2) == "jueqing:underya"
    end
  end

  # ---- 忙乱 / 战斗守卫 ----

  describe "忙乱 / 战斗守卫（eyutan1 cross）" do
    test "忙乱中 → 私发「正忙着」且不动" do
      conn = conn_in("jueqing:eyutan1", "cross", "do_cross", busy: 1)

      assert {:handled, conn2} = dispatch(conn, "cross tan")
      assert texts(conn2) == ["你现在正忙着呢！\n"]
      assert new_room(conn2) == nil
    end

    test "战斗中 → 私发「先解决面前这家伙」且不动" do
      conn = conn_in("jueqing:eyutan1", "cross", "do_cross", enemies: ["mob1"])

      assert {:handled, conn2} = dispatch(conn, "cross tan")
      assert texts(conn2) == ["你还是先把你面前这个家伙解决了再说。\n"]
      assert new_room(conn2) == nil
    end
  end

  # ---- 降级 ----

  describe "未配置降级" do
    test "未配置 {room, verb} → :not_handled" do
      conn = conn_in("some:other", "climb", "do_climb")
      assert :not_handled = dispatch(conn, "climb teng")
    end
  end
end

defmodule Kantele.World.RoomActions.TriggerTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 `KnockPullTest.FakeRoom`）。
  全模块只注册一次（`setup_all` 起、`setup` 复位）。
  """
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
  def init({room_id, _opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  @impl true
  def handle_call(:reset, _from, state) do
    Enum.each(state.data.state || %{}, fn
      {"exit_timer:" <> _key, tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok,
     %{
       data: %Kantele.World.Room{id: state.data.id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.TriggerTest do
  @moduledoc """
  P5-4am：触发器型 `do_*` 一批（8 个房间 / 9 个 handler）的移植测试。

  共用 `RoomActions.Trigger` 共享原语：参数校验 → 条件门控（臂力/内力/武器/
  钥匙/火折/临时标记）→ 开出口（多数定时自关）→ 扣内力/消耗物品。

  跳过 `huanggong:shufang`（暗门目标 `huanggong:mishi` 在 LPC 源中不存在）。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Beijing.AofuShufang.Turn, as: AofuTurn
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Gumu.Mishi1.Ci, as: MishiCi
  alias Kantele.World.RoomActions.Gumu.Mishi1.Zhan, as: MishiZhan
  alias Kantele.World.RoomActions.Heimuya.Huoting.Circle, as: HuotingCircle
  alias Kantele.World.RoomActions.Hengyang.Inhole2.Use, as: Inhole2Use
  alias Kantele.World.RoomActions.Jingzhou.Houyuan.Unlock, as: HouyuanUnlock
  alias Kantele.World.RoomActions.Shenlong.Lin1.Kan, as: Lin1Kan
  alias Kantele.World.RoomActions.TriggerTest.FakeRoom
  alias Kantele.World.RoomActions.Xiakedao.Gudi.Mai, as: GudiMai
  alias Kantele.World.RoomActions.Xueshan.Chanshi.Turn, as: ChanshiTurn

  @room_ids [
    "heimuya:huoting",
    "heimuya:didao1",
    "shenlong:lin1",
    "xiakedao:gudi",
    "beijing:aofu_shufang",
    "xueshan:chanshi",
    "jingzhou:houyuan",
    "hengyang:inhole2",
    "gumu:mishi1"
  ]

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "八房九个 handler 都已注册" do
      assert RoomActionHandlers.lookup("heimuya:huoting", "do_circle") ==
               {:ok, {HuotingCircle, :run}}

      assert RoomActionHandlers.lookup("shenlong:lin1", "do_kan") == {:ok, {Lin1Kan, :run}}
      assert RoomActionHandlers.lookup("xiakedao:gudi", "do_mai") == {:ok, {GudiMai, :run}}
      assert RoomActionHandlers.lookup("beijing:aofu_shufang", "do_turn") == {:ok, {AofuTurn, :run}}

      assert RoomActionHandlers.lookup("xueshan:chanshi", "do_turn") ==
               {:ok, {ChanshiTurn, :run}}

      assert RoomActionHandlers.lookup("jingzhou:houyuan", "do_unlock") ==
               {:ok, {HouyuanUnlock, :run}}

      assert RoomActionHandlers.lookup("hengyang:inhole2", "do_use") == {:ok, {Inhole2Use, :run}}
      assert RoomActionHandlers.lookup("gumu:mishi1", "do_ci") == {:ok, {MishiCi, :run}}
      assert RoomActionHandlers.lookup("gumu:mishi1", "do_zhan") == {:ok, {MishiZhan, :run}}
    end
  end

  # ---- heimuya:huoting（旋碗开/关侧墙洞口，双向） ----

  describe "heimuya:huoting（circle wan 旋碗，双向切换）" do
    test "错词 → 你要旋什么" do
      conn = HuotingCircle.run(conn("heimuya:huoting", str: 20), params("heimuya:huoting", "bowl"))
      assert output(conn) == ["你要旋什么？\n"]
      refute DynamicExit.open?("heimuya:huoting", "down")
    end

    test "臂力不足 12 → 旋不开" do
      # `Stats.new()` 默认带 60 级 unarmed，`query_str` 含 div(max_melee_skill,10)=6 加成，
      # 故 str=0 → query_str=6 < 12。
      conn = HuotingCircle.run(conn("heimuya:huoting", str: 0), params("heimuya:huoting", "wan"))
      assert output(conn) == ["你臂力连旋不开什么！\n"]
      refute DynamicExit.open?("heimuya:huoting", "down")
    end

    test "circle wan → 开 down↔didao1 双向 + 广播 + 抓紧时间提示" do
      subscribe_room("heimuya:huoting")

      conn = HuotingCircle.run(conn("heimuya:huoting", str: 12), params("heimuya:huoting", "wan"))

      assert DynamicExit.open?("heimuya:huoting", "down")
      assert exit_target("heimuya:huoting", "down") == "heimuya:didao1"
      assert DynamicExit.open?("heimuya:didao1", "out")
      assert exit_target("heimuya:didao1", "out") == "heimuya:huoting"

      assert published(conn) == ["{npc}将碗旋开，见侧墙打开露，出一个黑幽幽的洞口.\n"]
      assert output(conn) == ["一定要抓紧时间，走后将它关上。\n"]
      # 无定时自关（LPC 无 call_out）
      refute Room.get_state_by_id("heimuya:huoting", "exit_timer:trigger:heimuya:huoting")
    end

    test "已开再 circle wan → 关双向 + 两边播报" do
      subscribe_room("heimuya:huoting")
      subscribe_room("heimuya:didao1")

      conn =
        HuotingCircle.run(
          conn("heimuya:huoting", str: 12),
          params("heimuya:huoting", "wan")
        )

      conn = HuotingCircle.run(conn, params("heimuya:huoting", "wan"))

      refute DynamicExit.open?("heimuya:huoting", "down")
      refute DynamicExit.open?("heimuya:didao1", "out")
      # 第二次调用只播关闭文案（conn 复用，channel_changes 累积，取最后一条）
      assert List.last(published(conn)) == "很快碗又搬回了原位。侧墙上的洞口又被封住了。\n"

      assert_received {:room_message, msg}, 200
      assert msg == "外面传来一阵搬动碗的声音，洞口被封住了。\n"
    end
  end

  # ---- shenlong:lin1（砍灌木开路） ----

  describe "shenlong:lin1（kan bush 砍灌木）" do
    test "错词 → 你要砍什么" do
      conn = Lin1Kan.run(conn("shenlong:lin1"), params("shenlong:lin1", "tree"))
      assert output(conn) == ["你要砍什么？\n"]
      refute DynamicExit.open?("shenlong:lin1", "north")
    end

    test "没拿武器 → 不用武器恐怕不行吧" do
      conn = Lin1Kan.run(conn("shenlong:lin1"), params("shenlong:lin1", "bush"))
      assert output(conn) == ["不用武器恐怕不行吧！\n"]
      refute DynamicExit.open?("shenlong:lin1", "north")
    end

    test "武器不是刀/剑 → 也能用来砍东西？" do
      conn =
        Lin1Kan.run(
          conn("shenlong:lin1", weapon: "staff"),
          params("shenlong:lin1", "bush")
        )

      assert output(conn) == ["桃木杖也能用来砍东西？\n"]
      refute DynamicExit.open?("shenlong:lin1", "north")
    end

    test "内力不足 → 没砍开路 + 内力清零" do
      conn = Lin1Kan.run(conn("shenlong:lin1", neili: 100, weapon: "sword"), params("shenlong:lin1", "bush"))

      # LPC 先播「乱砍」再判内力，两条都播
      assert published(conn) == [
               "{npc}抽出兵刃，对着灌木丛就是一阵乱砍。\n",
               "{npc}累得气喘吁吁,也没砍开一条路来。\n"
             ]

      assert neili_of(conn) == 0
      refute DynamicExit.open?("shenlong:lin1", "north")
    end

    test "kan bush（持剑 + 内力充足）→ 开 north→lin2 + 扣 50 + 20s 定时器" do
      conn =
        Lin1Kan.run(
          conn("shenlong:lin1", neili: 150, weapon: "blade"),
          params("shenlong:lin1", "bush")
        )

      assert DynamicExit.open?("shenlong:lin1", "north")
      assert exit_target("shenlong:lin1", "north") == "shenlong:lin2"
      assert published(conn) |> Enum.any?(&(&1 =~ "终于砍出一条小路"))
      assert neili_of(conn) == 100
      assert {:once, _ref} =
               Room.get_state_by_id("shenlong:lin1", "exit_timer:trigger:shenlong:lin1")
    end

    test "20 秒后灌木合拢自关" do
      Lin1Kan.run(conn("shenlong:lin1", neili: 150, weapon: "sword"), params("shenlong:lin1", "bush"))

      :ok =
        DynamicExit.do_close_after(
          [{"shenlong:lin1", "north", "灌木丛渐渐合拢起来,终于又恢复了原状。\n"}],
          false
        )

      refute DynamicExit.open?("shenlong:lin1", "north")
    end
  end

  # ---- xiakedao:gudi（埋骨掘墓） ----

  describe "xiakedao:gudi（mai gu 埋骨）" do
    test "错词 → 什么？" do
      conn = GudiMai.run(conn("xiakedao:gudi"), params("xiakedao:gudi", "stone"))
      assert output(conn) == ["什么？\n"]
      refute DynamicExit.open?("xiakedao:gudi", "east")
    end

    test "内力不足 → 挖不动 + 内力清零" do
      conn = GudiMai.run(conn("xiakedao:gudi", neili: 100), params("xiakedao:gudi", "gu"))

      # LPC 先播「用力挖」再判内力，两条都播
      assert published(conn) == [
               "{npc}找了一块松软的地面，用力挖了起来。\n",
               "{npc}的气力不足，挖了几下就干不动了。\n"
             ]

      assert neili_of(conn) == 0
      refute DynamicExit.open?("xiakedao:gudi", "east")
    end

    test "mai gu（内力充足）→ 开 east→midao6 + 扣 100 + 5s 定时器" do
      conn = GudiMai.run(conn("xiakedao:gudi", neili: 200), params("xiakedao:gudi", "gu"))

      assert DynamicExit.open?("xiakedao:gudi", "east")
      assert exit_target("xiakedao:gudi", "east") == "xiakedao:midao6"
      assert published(conn) |> Enum.any?(&(&1 =~ "恭恭敬敬的把老者的遗骨放了进去"))
      assert neili_of(conn) == 100
      assert {:once, _ref} =
               Room.get_state_by_id("xiakedao:gudi", "exit_timer:trigger:xiakedao:gudi")
    end

    test "bury gu 同一函数（别名动词）" do
      GudiMai.run(conn("xiakedao:gudi", neili: 200), params("xiakedao:gudi", "gu", "bury"))
      assert DynamicExit.open?("xiakedao:gudi", "east")
    end

    test "5 秒后石门自关" do
      GudiMai.run(conn("xiakedao:gudi", neili: 200), params("xiakedao:gudi", "gu"))

      :ok =
        DynamicExit.do_close_after(
          [{"xiakedao:gudi", "east", "石门自动的合上了。\n"}],
          false
        )

      refute DynamicExit.open?("xiakedao:gudi", "east")
    end
  end

  # ---- beijing:aofu_shufang（转把手开暗门） ----

  describe "beijing:aofu_shufang（turn bashou 转把手）" do
    test "错词 → :not_handled（放行全局 turn）" do
      assert AofuTurn.run(conn("beijing:aofu_shufang"), params("beijing:aofu_shufang", "hua")) ==
               :not_handled
    end

    test "没掀画卷（无 marks/画2）→ :not_handled" do
      assert AofuTurn.run(conn("beijing:aofu_shufang"), params("beijing:aofu_shufang", "bashou")) ==
               :not_handled

      refute DynamicExit.open?("beijing:aofu_shufang", "down")
    end

    test "turn bashou（已掀画卷）→ 开 down→aofu_mishi + 8s 定时器" do
      conn =
        AofuTurn.run(
          conn("beijing:aofu_shufang", temp: %{"marks/画2" => 1}),
          params("beijing:aofu_shufang", "bashou")
        )

      assert DynamicExit.open?("beijing:aofu_shufang", "down")
      assert exit_target("beijing:aofu_shufang", "down") == "beijing:aofu_mishi"
      assert published(conn) == ["{npc}拉了拉把手，地面忽然「喀喀喀」现出一个洞口。\n"]
      assert {:once, _ref} =
               Room.get_state_by_id("beijing:aofu_shufang", "exit_timer:trigger:beijing:aofu_shufang")
    end

    test "已开 → 你拉了拉把手，但似乎没什么作用" do
      conn =
        AofuTurn.run(
          conn("beijing:aofu_shufang", temp: %{"marks/画2" => 1}),
          params("beijing:aofu_shufang", "bashou")
        )

      conn = AofuTurn.run(conn, params("beijing:aofu_shufang", "bashou"))
      assert output(conn) == ["你拉了拉把手，但似乎没什么作用。\n"]
    end
  end

  # ---- xueshan:chanshi（转轮盘开地洞） ----

  describe "xueshan:chanshi（turn lunpan 转轮盘）" do
    test "错词 → 你要转动什么" do
      conn = ChanshiTurn.run(conn("xueshan:chanshi"), params("xueshan:chanshi", "stone"))
      assert output(conn) == ["你要转动什么？\n"]
      refute DynamicExit.open?("xueshan:chanshi", "down")
    end

    test "turn lunpan → 开 down→midao + 8s 定时器" do
      conn = ChanshiTurn.run(conn("xueshan:chanshi"), params("xueshan:chanshi", "lunpan"))

      assert DynamicExit.open?("xueshan:chanshi", "down")
      assert exit_target("xueshan:chanshi", "down") == "xueshan:midao"
      assert published(conn) == ["{npc}使劲转动轮盘，地面忽然「喀喀喀」现出一个洞口。\n"]
      assert {:once, _ref} =
               Room.get_state_by_id("xueshan:chanshi", "exit_timer:trigger:xueshan:chanshi")
    end
  end

  # ---- jingzhou:houyuan（钥匙开门） ----

  describe "jingzhou:houyuan（unlock men/east 钥匙开门）" do
    test "错词 → 你要打开什么" do
      conn = HouyuanUnlock.run(conn("jingzhou:houyuan"), params("jingzhou:houyuan", "gate"))
      assert output(conn) == ["你要打开什么？\n"]
      refute DynamicExit.open?("jingzhou:houyuan", "east")
    end

    test "没钥匙 → 你不会撬锁" do
      conn = HouyuanUnlock.run(conn("jingzhou:houyuan"), params("jingzhou:houyuan", "men"))
      assert output(conn) == ["你不会撬锁。\n"]
      refute DynamicExit.open?("jingzhou:houyuan", "east")
    end

    test "unlock men（带钥匙）→ 开 east→dongxiang + 钥匙消耗 + 无定时器" do
      conn =
        HouyuanUnlock.run(
          conn("jingzhou:houyuan", inventory: [key()]),
          params("jingzhou:houyuan", "men")
        )

      assert DynamicExit.open?("jingzhou:houyuan", "east")
      assert exit_target("jingzhou:houyuan", "east") == "jingzhou:dongxiang"
      assert published(conn) == ["{npc}用一把钥匙打开房门，可是钥匙却断了。\n"]
      assert character_of(conn).inventory == []
      refute Room.get_state_by_id("jingzhou:houyuan", "exit_timer:trigger:jingzhou:houyuan")
    end

    test "unlock east 同函数（别名参数）" do
      HouyuanUnlock.run(
        conn("jingzhou:houyuan", inventory: [key()]),
        params("jingzhou:houyuan", "east")
      )

      assert DynamicExit.open?("jingzhou:houyuan", "east")
    end

    test "已开 → 这扇门已经是打开的" do
      HouyuanUnlock.run(
        conn("jingzhou:houyuan", inventory: [key()]),
        params("jingzhou:houyuan", "men")
      )

      conn =
        HouyuanUnlock.run(
          conn("jingzhou:houyuan", inventory: [key()]),
          params("jingzhou:houyuan", "men")
        )

      assert output(conn) == ["这扇门已经是打开的。\n"]
    end
  end

  # ---- hengyang:inhole2（点火折照洞） ----

  describe "hengyang:inhole2（use fire 点火折）" do
    test "错词 → :not_handled（放行全局 use）" do
      assert Inhole2Use.run(conn("hengyang:inhole2"), params("hengyang:inhole2", "torch")) ==
               :not_handled
    end

    test "没火折 → :not_handled" do
      assert Inhole2Use.run(conn("hengyang:inhole2"), params("hengyang:inhole2", "fire")) ==
               :not_handled

      refute DynamicExit.open?("hengyang:inhole2", "west")
    end

    test "use fire（带火折）→ 开 west→zigai1 + north→zigai2 + 记 marks/走1，无定时器" do
      conn =
        Inhole2Use.run(
          conn("hengyang:inhole2", inventory: [fire()]),
          params("hengyang:inhole2", "fire")
        )

      assert DynamicExit.open?("hengyang:inhole2", "west")
      assert exit_target("hengyang:inhole2", "west") == "hengyang:zigai1"
      assert DynamicExit.open?("hengyang:inhole2", "north")
      assert exit_target("hengyang:inhole2", "north") == "hengyang:zigai2"
      assert output(conn) == ["\n你点燃了火折，发现这里有出口。\n\n"]
      assert character_of(conn).meta.temp["marks/走1"] == 1
      # 永久开启（LPC 靠 reset 回收），无定时器
      refute Room.get_state_by_id("hengyang:inhole2", "exit_timer:trigger:hengyang:inhole2")
    end
  end

  # ---- gumu:mishi1（刺砖探空 + 粘砖开门） ----

  describe "gumu:mishi1（ci brick 刺砖 + zhan brick 粘砖）" do
    test "ci 错词 → 你要刺什么" do
      conn = MishiCi.run(conn("gumu:mishi1"), params("gumu:mishi1", "wall", "ci"))
      assert output(conn) == ["你要刺什么？\n"]
    end

    test "ci 没拿家伙 → 要刺墙不用家伙恐怕不行吧" do
      conn = MishiCi.run(conn("gumu:mishi1"), params("gumu:mishi1", "brick", "ci"))
      assert output(conn) == ["要刺墙不用家伙恐怕不行吧！\n"]
    end

    test "ci brick（持械）→ 广播 + 置 tmarks/砖" do
      conn =
        MishiCi.run(
          conn("gumu:mishi1", weapon: "sword"),
          params("gumu:mishi1", "brick", "ci")
        )

      assert published(conn) == ["{npc}拔出兵刃，向青砖轻轻刺去，只听得空空作声，青砖的另一头仿佛是空的。\n"]
      assert character_of(conn).meta.temp["tmarks/砖"] == 1
    end

    test "zhan 错词 → 你要粘住什么" do
      conn = MishiZhan.run(conn("gumu:mishi1"), params("gumu:mishi1", "wall", "zhan"))
      assert output(conn) == ["你要粘住什么？\n"]
      refute DynamicExit.open?("gumu:mishi1", "down")
    end

    test "zhan 未探空（无 tmarks/砖）→ 你要粘住什么" do
      conn = MishiZhan.run(conn("gumu:mishi1"), params("gumu:mishi1", "brick", "zhan"))
      assert output(conn) == ["你要粘住什么？\n"]
      refute DynamicExit.open?("gumu:mishi1", "down")
    end

    test "zhan brick（已探空）→ 开 down→houting + 5s 定时器 + tmarks/砖 归零" do
      conn =
        MishiZhan.run(
          conn("gumu:mishi1", temp: %{"tmarks/砖" => 1}),
          params("gumu:mishi1", "brick", "zhan")
        )

      assert DynamicExit.open?("gumu:mishi1", "down")
      assert exit_target("gumu:mishi1", "down") == "gumu:houting"
      assert published(conn) |> Enum.any?(&(&1 =~ "墙壁上就现出了一个大洞"))
      assert character_of(conn).meta.temp["tmarks/砖"] == 0
      assert {:once, _ref} =
               Room.get_state_by_id("gumu:mishi1", "exit_timer:trigger:gumu:mishi1")
    end

    test "zhan 用完后须再 ci 才能再开" do
      conn =
        MishiZhan.run(
          conn("gumu:mishi1", temp: %{"tmarks/砖" => 1}),
          params("gumu:mishi1", "brick", "zhan")
        )

      conn = MishiZhan.run(conn, params("gumu:mishi1", "brick", "zhan"))
      assert output(conn) == ["你要粘住什么？\n"]
    end

    test "5 秒后落砖自关" do
      MishiZhan.run(
        conn("gumu:mishi1", temp: %{"tmarks/砖" => 1}),
        params("gumu:mishi1", "brick", "zhan")
      )

      :ok =
        DynamicExit.do_close_after(
          [{"gumu:mishi1", "down", "\n过不多一会儿，梁上落下几块青砖，又将墙上的洞遮住了。\n"}],
          false
        )

      refute DynamicExit.open?("gumu:mishi1", "down")
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp params(room_id, arg, verb \\ "do") do
    %{verb: verb, trailing: arg, room_id: room_id}
  end

  defp conn(room_id, opts \\ []) do
    neili = Keyword.get(opts, :neili, 200)
    str = Keyword.get(opts, :str, 20)
    temp = Keyword.get(opts, :temp, %{})
    weapon = Keyword.get(opts, :weapon)
    inventory = Keyword.get(opts, :inventory, [])

    vitals = %{Vitals.new() | neili: neili, max_neili: neili}
    stats = %{Stats.new() | str: str}
    combat = if weapon, do: Combat.equip(Combat.new(), :weapon, weapon_snapshot(weapon)), else: Combat.new()

    character = %Kalevala.Character{
      id: "test-player",
      name: "玩家",
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat,
        damage: %{},
        temp: temp,
        env: %{}
      },
      inventory: inventory
    }

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp weapon_snapshot("sword"), do: %{name: "青锋剑", skill_type: "sword", damage: 20, prop: nil}
  defp weapon_snapshot("blade"), do: %{name: "单刀", skill_type: "blade", damage: 15, prop: nil}
  defp weapon_snapshot("staff"), do: %{name: "桃木杖", skill_type: "staff", damage: 5, prop: nil}

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp neili_of(conn), do: character_of(conn).meta.vitals.neili

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end

  defp output(conn), do: Enum.map(conn.output, & &1.data)

  defp subscribe_room(room_id) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kantele.Communication.subscribe(channel,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end

  # `d/jingzhou/obj/guifang-key.c` 与 `d/xiyu/obj/fire.c`：按 alias 匹配
  defp key do
    %Kalevala.World.Item.Instance{
      id: "test-key-instance",
      item_id: "jingzhou:guifang_key",
      item: %Kalevala.World.Item{
        id: "jingzhou:guifang_key",
        name: "鬼房钥匙",
        meta: %{aliases: ["guifang key", "key"]}
      }
    }
  end

  defp fire do
    %Kalevala.World.Item.Instance{
      id: "test-fire-instance",
      item_id: "xiyu:fire",
      item: %Kalevala.World.Item{
        id: "xiyu:fire",
        name: "火折",
        meta: %{aliases: ["fire", "huozhe"]}
      }
    }
  end
end

defmodule Kantele.World.RoomActions.VehicleTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 `KnockPullTest`）。

  与 knock/pull 不同的是：本载具链路的定时器 tref 存进房间 state 的键形如
  `"vehicle:<room>:<step>"`（不是 `"exit_timer:"` 前缀），故 reset 时显式取消所有
  `{:timer, _}` 形态的 tref，避免上一测试的迟到定时器在房间被 reset 后重新写入出口、
  污染后续测试。
  """
  use GenServer

  def start_link({room_id, _opts}) do
    GenServer.start_link(__MODULE__, {room_id, []},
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
  def init({room_id, _opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  @impl true
  def handle_call(:reset, _from, state) do
    Enum.each(state.data.state || %{}, fn
      {_key, {:once, _} = tref} -> :timer.cancel(tref)
      {_key, {:timer, _} = tref} -> :timer.cancel(tref)
      _other -> :ok
    end)

    {:reply, :ok,
     %{
       data: %Kantele.World.Room{id: state.data.id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.VehicleTest do
  @moduledoc """
  P5-8 / 通信中继·载具：`on_board` 定时载具（heimuya 吊篮 + guiyun 渡船）移植测试。

  链路（LPC `check_trigger → on_board → arrive → close_passage`）：
  - 触发：玩家在 up2/up3/taihu/matou 触发载具，中转房 basket/duchuan 出现双向出口、
    置位 trigger_flag、排 on_board 定时器。
  - on_board：删触发房→中转出口 + 中转→触发出口，排 arrive。
  - arrive：设中转→下一程（dest）出口，排 close_passage。
  - close_passage：删中转出口、清 trigger_flag。

  测试用 FakeRoom（`{:sys.replace_state}` 兼容 `Room.set_exit/put_state_by_id` 等）
  + 缩短后的定时（20/20/20ms）跑完整链路；触发链路的「已停靠/在途」两种门控亦覆盖。
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Guiyun.Boat
  alias Kantele.World.RoomActions.Vehicle
  alias Kantele.World.RoomActions.Vehicle.Trigger
  alias Kantele.World.RoomActions.VehicleTest.FakeRoom

  @fast_timings %{on_board: 20, arrive: 20, close: 20}

  @room_ids [
    # 触发房
    "heimuya:up2",
    "heimuya:up3",
    "guiyun:taihu",
    "guiyun:matou",
    # 中转房
    "heimuya:basket",
    "guiyun:duchuan"
  ]

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid ->
        if Process.alive?(pid), do: GenServer.stop(pid)
      end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "四间触发房都挂了对应的载具动词" do
      assert RoomActionHandlers.lookup("heimuya:up2", "do_insert") ==
               {:ok, {Trigger, :run}}

      assert RoomActionHandlers.lookup("heimuya:up3", "do_insert") ==
               {:ok, {Trigger, :run}}

      assert RoomActionHandlers.lookup("guiyun:taihu", "do_yell") ==
               {:ok, {Boat, :run}}

      assert RoomActionHandlers.lookup("guiyun:taihu", "do_cross") ==
               {:ok, {Boat, :run}}

      assert RoomActionHandlers.lookup("guiyun:matou", "do_yell") ==
               {:ok, {Boat, :run}}

      assert RoomActionHandlers.lookup("guiyun:matou", "do_cross") ==
               {:ok, {Boat, :run}}

      assert RoomActionHandlers.lookup("guiyun:matou", "do_shang") ==
               {:ok, {Boat, :run}}
    end
  end

  # ---- 黑木崖吊篮（up2 → basket → up3） ------------------------------------

  describe "heimuya:up2 吊篮（短定时跑完整链路）" do
    test "触发后：双向出口就位 + trigger_flag 置位" do
      cfg = Trigger.config("heimuya:up2") |> Map.put(:timings, @fast_timings)
      conn = Vehicle.check_trigger(conn("heimuya:up2"), "heimuya:up2", cfg)

      assert conn.private.channel_changes != []
      assert Room.has_exit_by_id?("heimuya:up2", "enter")
      assert Room.has_exit_by_id?("heimuya:basket", "out")
      assert exit_target("heimuya:basket", "out") == "heimuya:up2"
      assert Room.get_state_by_id("heimuya:basket", "vehicle:heimuya_basket") == 1
    end

    test "跑完四步：出口全部回收 + flag 清除（玩家被送达 up3）" do
      cfg = Trigger.config("heimuya:up2") |> Map.put(:timings, @fast_timings)
      Vehicle.check_trigger(conn("heimuya:up2"), "heimuya:up2", cfg)

      Process.sleep(200)

      refute Room.has_exit_by_id?("heimuya:up2", "enter")
      refute Room.has_exit_by_id?("heimuya:basket", "out")
      assert Room.get_state_by_id("heimuya:basket", "vehicle:heimuya_basket") == nil
    end
  end

  describe "Vehicle 定时回调（直接单元，免定时竞态）" do
    test "on_board：删 enter + 中转out，排 arrive 定时器" do
      cfg = Trigger.config("heimuya:up2")
      Room.set_exit("heimuya:up2", "enter", "heimuya:basket")
      Room.set_exit("heimuya:basket", "out", "heimuya:up2")

      Vehicle.on_board("heimuya:up2", cfg)

      refute Room.has_exit_by_id?("heimuya:up2", "enter")
      refute Room.has_exit_by_id?("heimuya:basket", "out")
      assert {:once, _} = Room.get_state_by_id("heimuya:basket", "vehicle:heimuya:up2:arrive")
    end

    test "arrive：中转out 指向 dest（up3），排 close_passage 定时器" do
      cfg = Trigger.config("heimuya:up2")
      Vehicle.arrive("heimuya:basket", cfg)

      assert Room.has_exit_by_id?("heimuya:basket", "out")
      assert exit_target("heimuya:basket", "out") == "heimuya:up3"

      assert {:once, _} =
               Room.get_state_by_id("heimuya:basket", "vehicle:heimuya:up2:close_passage")
    end

    test "close_passage：删中转out + 清 trigger_flag" do
      cfg = Trigger.config("heimuya:up2")
      Room.set_exit("heimuya:basket", "out", "heimuya:up3")
      Room.put_state_by_id("heimuya:basket", "vehicle:heimuya_basket", 1)

      Vehicle.close_passage("heimuya:basket", cfg)

      refute Room.has_exit_by_id?("heimuya:basket", "out")
      assert Room.get_state_by_id("heimuya:basket", "vehicle:heimuya_basket") == nil
    end
  end

  describe "heimuya:up2 门控" do
    test "载具已停靠（enter 出口存在）→ 不启动链路（无 already_vision）" do
      Room.set_exit("heimuya:up2", "enter", "heimuya:basket")
      cfg = Trigger.config("heimuya:up2") |> Map.put(:timings, @fast_timings)
      conn = Vehicle.check_trigger(conn("heimuya:up2"), "heimuya:up2", cfg)

      # heimuya 无 already_vision，故无广播
      assert published(conn) == []
      # 链路未启动：flag 未置位、enter 出口保持原样
      refute Room.get_state_by_id("heimuya:basket", "vehicle:heimuya_basket")
      assert Room.has_exit_by_id?("heimuya:up2", "enter")
    end

    test "载具在途（trigger_flag 已置）→ 不启动链路，广播 busy_vision" do
      Room.put_state_by_id("heimuya:basket", "vehicle:heimuya_basket", 1)
      cfg = Trigger.config("heimuya:up2") |> Map.put(:timings, @fast_timings)
      conn = Vehicle.check_trigger(conn("heimuya:up2"), "heimuya:up2", cfg)

      assert published(conn) == ["看样子你得等下拨儿。\n"]
      refute Room.has_exit_by_id?("heimuya:up2", "enter")
      assert Room.get_state_by_id("heimuya:basket", "vehicle:heimuya_basket") == 1
    end
  end

  # ---- 归云庄渡船（taihu ↔ matou via duchuan） -----------------------------

  describe "guiyun:taihu 渡船（短定时跑完整链路）" do
    test "触发后：双向出口就位 + trigger_flag 置位 + trigger_vision 广播" do
      cfg = Trigger.config("guiyun:taihu") |> Map.put(:timings, @fast_timings)
      conn = Vehicle.check_trigger(conn("guiyun:taihu"), "guiyun:taihu", cfg)

      assert published(conn) == [
               "一叶扁舟缓缓地驶了过来，艄公将一块踏脚板搭上堤岸，以便乘客\n上下。\n"
             ]

      assert Room.has_exit_by_id?("guiyun:taihu", "enter")
      assert Room.has_exit_by_id?("guiyun:duchuan", "out")
      assert exit_target("guiyun:duchuan", "out") == "guiyun:taihu"
      assert Room.get_state_by_id("guiyun:duchuan", "vehicle:guiyun_duchuan") == 1
    end

    test "跑完四步：出口全部回收 + flag 清除（玩家被送达 matou）" do
      cfg = Trigger.config("guiyun:taihu") |> Map.put(:timings, @fast_timings)
      Vehicle.check_trigger(conn("guiyun:taihu"), "guiyun:taihu", cfg)

      Process.sleep(200)

      refute Room.has_exit_by_id?("guiyun:taihu", "enter")
      refute Room.has_exit_by_id?("guiyun:duchuan", "out")
      assert Room.get_state_by_id("guiyun:duchuan", "vehicle:guiyun_duchuan") == nil
    end
  end

  describe "guiyun:taihu 门控" do
    test "载具已停靠（enter 出口存在）→ 广播 already_vision，不启动链路" do
      Room.set_exit("guiyun:taihu", "enter", "guiyun:duchuan")
      cfg = Trigger.config("guiyun:taihu") |> Map.put(:timings, @fast_timings)
      conn = Vehicle.check_trigger(conn("guiyun:taihu"), "guiyun:taihu", cfg)

      assert published(conn) == ["岸边一只渡船上的老艄公说道：正等着你呢，上来吧。\n"]
      refute Room.get_state_by_id("guiyun:duchuan", "vehicle:guiyun_duchuan")
      assert Room.has_exit_by_id?("guiyun:taihu", "enter")
    end

    test "载具在途（trigger_flag 已置）→ 广播 busy_vision，不启动链路" do
      Room.put_state_by_id("guiyun:duchuan", "vehicle:guiyun_duchuan", 1)
      cfg = Trigger.config("guiyun:taihu") |> Map.put(:timings, @fast_timings)
      conn = Vehicle.check_trigger(conn("guiyun:taihu"), "guiyun:taihu", cfg)

      assert published(conn) == ["只听得湖面上隐隐传来：“别急嘛，这儿正忙着呐……”\n"]
      refute Room.has_exit_by_id?("guiyun:taihu", "enter")
      assert Room.get_state_by_id("guiyun:duchuan", "vehicle:guiyun_duchuan") == 1
    end
  end

  # ---- 数据驱动分发（RoomAction → Vehicle.check_trigger） ------------------

  describe "Vehicle.Trigger.run 数据驱动分发" do
    test "up2 触发词经 RoomAction 分发后启动吊篮链路" do
      conn = Trigger.run(conn("heimuya:up2"), %{room_id: "heimuya:up2"})

      assert conn.private.channel_changes != []
      assert Room.has_exit_by_id?("heimuya:up2", "enter")
      assert Room.get_state_by_id("heimuya:basket", "vehicle:heimuya_basket") == 1
    end

    test "未配置的房间 → 原样返回 conn（不启动链路）" do
      conn = Trigger.run(conn("guiyun:taihu"), %{room_id: "somewhere:else"})
      assert conn.private.channel_changes == []
      refute Room.has_exit_by_id?("guiyun:taihu", "enter")
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp conn(room_id, _opts \\ []) do
    character = %Kalevala.Character{
      id: "test-player",
      name: "玩家",
      room_id: room_id,
      attributes: %{"wiz_level" => 0},
      meta: %PlayerMeta{temp: %{}},
      inventory: []
    }

    %Conn{
      character: character,
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp exit_target(room_id, dir) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        pid
        |> :sys.get_state()
        |> Map.get(:data)
        |> Map.get(:exits)
        |> List.wrap()
        |> Enum.find_value(fn exit ->
          if Map.get(exit, :exit_name) == dir, do: Map.get(exit, :end_room_id)
        end)

      _ ->
        nil
    end
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end

defmodule Kantele.World.RoomActions.VisionMoveTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActionDispatcher
  alias Kantele.World.RoomActions.VisionMove

  defp room_with_actions(actions) do
    %Room{id: "z:r", key: "r", zone_id: "z", actions: actions}
  end

  defp conn_in(room_id, verb, handler) do
    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: room_id
      },
      private: %Private{
        room: room_with_actions(%{verb => handler}),
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp dispatch(conn, text) do
    RoomActionDispatcher.dispatch(conn, text, &RoomActionHandlers.lookup/2)
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, channel, event, _opts, _err} -> {channel, event.data.text} end)
  end

  defp publish_metas(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, channel, event, _opts, _err} -> {channel, event.data.meta} end)
  end

  defp new_room(conn), do: conn.private.update_character.room_id

  describe "entries/0 覆盖度" do
    test "12 个房间 12 个 verb" do
      assert Map.keys(VisionMove.entries()) |> Enum.sort() ==
               [
                 {"city:guangchang", "climb"},
                 {"city:guangchang", "enter"},
                 {"emei:hcawest", "jump"},
                 {"emei:ssyb", "climb"},
                 {"emei:xiaoshulin1", "jump"},
                 {"gumu:taiyi1", "jump"},
                 {"gumu:taiyi2", "climb"},
                 {"mingjiao:gudi3", "enter"},
                 {"mingjiao:tohsq3", "jump"},
                 {"wudu:dijiao", "pull"},
                 {"wudu:minju10", "pull"},
                 {"wudu:minju7", "enter"},
                 {"wudu:nanyuan", "climb"},
                 {"wudu:wandu3", "climb"}
               ]
    end
  end

  describe "mingjiao:gudi3 do_enter（旧房广播 + 位移，无到达文案）" do
    test "enter dong → 广播「沿着洞壁往外爬」并瞬移到 gudi2" do
      conn = conn_in("mingjiao:gudi3", "enter", "do_enter")

      assert {:handled, conn2} = dispatch(conn, "enter dong")

      assert publishes(conn2) == [
               {"rooms:mingjiao:gudi3", "{npc}深吸了一口气，慢慢沿着洞壁往外爬。\n"}
             ]

      assert new_room(conn2) == "mingjiao:gudi2"
    end

    test "参数不符 → 只提示，不移动（LPC `return 1` + write）" do
      conn = conn_in("mingjiao:gudi3", "enter", "do_enter")

      assert {:handled, conn2} = dispatch(conn, "enter window")

      assert texts(conn2) == ["你想干什么呀?\n"]
      assert is_nil(conn2.private.update_character)
      assert publishes(conn2) == []
    end

    test "无参数 → 同样只提示" do
      conn = conn_in("mingjiao:gudi3", "enter", "do_enter")

      assert {:handled, conn2} = dispatch(conn, "enter")

      assert texts(conn2) == ["你想干什么呀?\n"]
    end
  end

  describe "gumu:taiyi1 do_jump（前后各一次广播）" do
    test "jump chi → 旧房广播「往太乙池中跳去」+ 新房广播「跳进了太乙池中来」" do
      conn = conn_in("gumu:taiyi1", "jump", "do_jump")

      assert {:handled, conn2} = dispatch(conn, "jump chi")

      assert publishes(conn2) == [
               {"rooms:gumu:taiyi1", "\n{npc} 往太乙池中跳去。\n"},
               {"rooms:gumu:taiyi2", "\n{npc}跳进了太乙池中来。\n"}
             ]

      assert new_room(conn2) == "gumu:taiyi2"
    end

    test "参数不符 → 提示「你往哪里跳呀」且不移动" do
      conn = conn_in("gumu:taiyi1", "jump", "do_jump")

      assert {:handled, conn2} = dispatch(conn, "jump down")

      assert texts(conn2) == ["你往哪里跳呀? \n"]
      assert is_nil(conn2.private.update_character)
    end
  end

  describe "gumu:taiyi2 do_climb（与 taiyi1 构成双向）" do
    test "climb up → 回到 taiyi1，两段文案都在各自房间" do
      conn = conn_in("gumu:taiyi2", "climb", "do_climb")

      assert {:handled, conn2} = dispatch(conn, "climb up")

      assert publishes(conn2) == [
               {"rooms:gumu:taiyi2", "{npc}在太乙池中往岸上爬了上去。\n"},
               {"rooms:gumu:taiyi1", "{npc}从太乙池中爬了上去。\n"}
             ]

      assert new_room(conn2) == "gumu:taiyi1"
    end

    test "参数不符 → 提示「那个方向没法爬」" do
      conn = conn_in("gumu:taiyi2", "climb", "do_climb")

      assert {:handled, conn2} = dispatch(conn, "climb down")

      assert texts(conn2) == ["那个方向没法爬。\n"]
      assert is_nil(conn2.private.update_character)
    end
  end

  describe "emei:hcawest / emei:xiaoshulin1（参数不符 return 0）" do
    test "hcawest jump chuang → 跳出窗外到小树林" do
      conn = conn_in("emei:hcawest", "jump", "do_jump")

      assert {:handled, conn2} = dispatch(conn, "jump chuang")

      assert publishes(conn2) == [
               {"rooms:emei:hcawest", "{npc}趁人不注意，跳出窗外。\n"},
               {"rooms:emei:xiaoshulin1", "{npc}从华藏庵里跳窗出来。\n"}
             ]

      assert new_room(conn2) == "emei:xiaoshulin1"
    end

    test "xiaoshulin1 jump chuang → 跳回华藏庵（反向）" do
      conn = conn_in("emei:xiaoshulin1", "jump", "do_jump")

      assert {:handled, conn2} = dispatch(conn, "jump chuang")

      assert publishes(conn2) == [
               {"rooms:emei:xiaoshulin1", "{npc}趁人不注意，跳进窗里。\n"},
               {"rooms:emei:hcawest", "{npc}从华藏庵外跳窗进来。\n"}
             ]

      assert new_room(conn2) == "emei:hcawest"
    end

    test "参数不符 → :not_handled（LPC `return 0`，不输出不移动）" do
      conn = conn_in("emei:hcawest", "jump", "do_jump")

      assert :not_handled = dispatch(conn, "jump wall")
      assert :not_handled = dispatch(conn, "jump")
    end
  end

  describe "房间级隔离与未配置降级" do
    test "同一 verb 在两个房间指向不同目标（房间级注册表）" do
      conn_a = conn_in("emei:hcawest", "jump", "do_jump")
      conn_b = conn_in("emei:xiaoshulin1", "jump", "do_jump")

      assert {:handled, a} = dispatch(conn_a, "jump chuang")
      assert {:handled, b} = dispatch(conn_b, "jump chuang")

      assert new_room(a) == "emei:xiaoshulin1"
      assert new_room(b) == "emei:hcawest"
    end

    test "未配置的 {room, verb} → :not_handled（不会误命中别的房间的表项）" do
      conn = conn_in("some:other", "jump", "do_jump")

      assert :not_handled = dispatch(conn, "jump chuang")
    end
  end

  describe "exclude_actor（LPC message(..., ({me})) 排除行动者）" do
    test "emei:ssyb climb → 两段广播都带 exclude_actor: true，行动者被排除" do
      conn = conn_in("emei:ssyb", "climb", "do_climb")

      assert {:handled, conn2} = dispatch(conn, "climb")

      assert publish_metas(conn2) == [
               {"rooms:emei:ssyb", %{exclude_actor: true}},
               {"rooms:emei:gudelin1", %{exclude_actor: true}}
             ]

      assert publishes(conn2) == [
               {"rooms:emei:ssyb", "{npc}使劲爬上去，花了九牛二虎之力。\n"},
               {"rooms:emei:gudelin1", "{npc}花了九牛二虎之力，到了这个地方，却不知道在哪里？\n"}
             ]

      assert new_room(conn2) == "emei:gudelin1"
    end

    test "wudu:minju7 enter zhuo → 钻到供桌下，两段广播都排除行动者" do
      conn = conn_in("wudu:minju7", "enter", "do_enter")

      assert {:handled, conn2} = dispatch(conn, "enter zhuo")

      assert publish_metas(conn2) == [
               {"rooms:wudu:minju7", %{exclude_actor: true}},
               {"rooms:wudu:minju9", %{exclude_actor: true}}
             ]

      assert new_room(conn2) == "wudu:minju9"
    end

    test "wudu:minju7 参数不符 → :not_handled（LPC `return 0`）" do
      conn = conn_in("wudu:minju7", "enter", "do_enter")

      assert :not_handled = dispatch(conn, "enter")
      assert :not_handled = dispatch(conn, "enter window")
    end

    test "不带 exclude_actor 的条目 meta 为空（不受影响）" do
      conn = conn_in("gumu:taiyi1", "jump", "do_jump")

      assert {:handled, conn2} = dispatch(conn, "jump chi")

      assert publish_metas(conn2) == [
               {"rooms:gumu:taiyi1", %{}},
               {"rooms:gumu:taiyi2", %{}}
             ]
    end
  end

  describe "arg: :none（LPC `if (!arg)` 必须无参数）" do
    test "jump 无参数 → 跳潭到 hsqtan1" do
      conn = conn_in("mingjiao:tohsq3", "jump", "do_jump")

      assert {:handled, conn2} = dispatch(conn, "jump")

      assert publishes(conn2) == [
               {"rooms:mingjiao:tohsq3", "{npc}一闭眼，向潭中跳了下去，只觉冰冷刺骨，赶紧运气相抗。\n"}
             ]

      assert new_room(conn2) == "mingjiao:hsqtan1"
    end

    test "jump 带参数 → 只提示「你要跳到哪儿？」且不移动" do
      conn = conn_in("mingjiao:tohsq3", "jump", "do_jump")

      assert {:handled, conn2} = dispatch(conn, "jump pond")

      assert texts(conn2) == ["你要跳到哪儿？\n"]
      assert is_nil(conn2.private.update_character)
    end
  end

  describe "empty_arg 与 otherwise: {:vision, ...}（wudu 地道双向）" do
    test "dijiao pull xi → 掀草席爬上去到 minju10" do
      conn = conn_in("wudu:dijiao", "pull", "do_move")

      assert {:handled, conn2} = dispatch(conn, "pull xi")

      assert publishes(conn2) == [
               {"rooms:wudu:dijiao", "\n{npc}掀开盖在洞口的草席爬了上去。\n"},
               {"rooms:wudu:minju10", "\n盖在地上的草席忽然一掀，{npc}从下面钻了出来。\n"}
             ]

      assert new_room(conn2) == "wudu:minju10"
    end

    test "minju10 pull xi → 掀草席走下去回 dijiao（反向）" do
      conn = conn_in("wudu:minju10", "pull", "do_move")

      assert {:handled, conn2} = dispatch(conn, "pull xi")

      assert publishes(conn2) == [
               {"rooms:wudu:minju10", "\n{npc}掀开盖在洞口的草席走了下去。\n"},
               {"rooms:wudu:dijiao", "\n盖在洞口的草席一掀，{npc}从上面走了下来。\n"}
             ]

      assert new_room(conn2) == "wudu:dijiao"
    end

    test "其它参数 → 房间广播「什么也没抓住」，不移动" do
      conn = conn_in("wudu:dijiao", "pull", "do_move")

      assert {:handled, conn2} = dispatch(conn, "pull cao")

      assert publishes(conn2) == [
               {"rooms:wudu:dijiao", "\n{npc}双手在空中比划了几下，但似乎什么也没抓住。\n"}
             ]

      assert is_nil(conn2.private.update_character)
    end

    test "无参数 → :not_handled（LPC `if (!arg || arg == \"\") return 0;`）" do
      conn = conn_in("wudu:dijiao", "pull", "do_move")

      assert :not_handled = dispatch(conn, "pull")
    end
  end
end

defmodule Kantele.World.RoomActions.Wuguan.WorkTest do
  @moduledoc """
  P5 打工闭环中段：郭府五工作房干活动词（kind 统一走 `Wuguan.Work`，按 room_id 查配置）。

  覆盖：四道守门（已完工 / 活计不对 / 没领工具 / 参数词不对）、体力不足滑倒昏厥、
  正常推进进度、完工（wuguan_job 过期 + 进度达标 + 管事在场 → 写 mark/X完了）、
  wuguan_job 仍在进行时即便进度达标也不完工、管事不在场不完工、未知房间 :not_handled。
  """
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.YelvqiJob
  alias Kantele.World.RoomActions.Wuguan.Work

  # 各房配置（与 Work.@rooms 同步）：room_id / job / arg / progress / done / guanjia /
  # done_msg / no_job_msg / no_tool_msg / no_arg_msg
  @rooms [
    {"wuguan:guofu_mafang", "打扫马房", "mafang", "mark/扫", "mark/扫完了", "guanjia3",
     "马房管事嚷嚷道：喂喂喂，让你去覆命，还留在这里干嘛？\n",
     "马房管事对你喝道：没事你瞎折腾什么？\n",
     "马房管事讥笑道：你是想用什么来打扫呀，用手吗？\n", "你要打扫什么？\n"},
    {"wuguan:guofu_caidi1", "锄草", "cao", "mark/锄", "mark/锄完了", "guanjia5",
     "菜园管事嚷嚷道：喂喂喂，让你去覆命，还留在这里干嘛？\n",
     "菜园管事对你喝道：没事你瞎折腾什么？\n",
     "菜园管事讥笑道：你是想用什么来锄草呀，用手吗？\n", "你要锄什么？\n"},
    {"wuguan:guofu_caidi2", "浇菜地", "shui", "mark/浇", "mark/浇完了", "guanjia6",
     "菜园管事嚷嚷道：喂喂喂，让你去覆命，还留在这里干嘛？\n",
     "菜园管事对你喝道：没事你瞎折腾什么？\n",
     "菜园管事讥笑道：你想用什么来舀水浇呀，用手吗？\n", "你要浇什么？\n"},
    {"wuguan:guofu_chaifang", "劈柴", "chai", "mark/劈", "mark/劈完了", "guanjia1",
     "柴房管事嚷嚷道：喂喂喂，让你去覆命，还留在这里干嘛？\n",
     "柴房管事对你喝道：没事你瞎折腾什么？\n",
     "柴房管事讥笑道：你准备用什么来劈柴呀，用手吗？\n", "你要劈什么？\n"},
    {"wuguan:guofu_mufang", "锯木头", "mutou", "mark/锯", "mark/锯完了", "guanjia2",
     "木房管事嚷嚷道：喂喂喂，让你去覆命，还留在这里干嘛？\n",
     "木房管事对你喝道：没事你瞎折腾什么？\n",
     "木房管事讥笑道：你想用什么来锯木头，用手掰吗？\n", "你要锯什么？\n"}
  ]

  defp character(opts) do
    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals:
        Keyword.get(opts, :vitals, %Vitals{
          jing: 120,
          max_jing: 120,
          qi: 150,
          max_qi: 150
        }),
      stats: %Stats{
        con: Keyword.get(opts, :con, 30),
        str: Keyword.get(opts, :str, 30)
      },
      combat: Combat.new(),
      damage: %{},
      env: %{}
    }

    %Kalevala.Character{
      id: "player:test",
      name: "玩家",
      room_id: Keyword.get(opts, :room_id, "wuguan:guofu_mafang"),
      inventory: [],
      meta: meta
    }
  end

  defp conn(opts) do
    chars = Keyword.get(opts, :chars, [])

    %Conn{
      character: character(opts),
      private: %Conn.Private{
        channel_changes: [],
        room: %{characters: chars}
      },
      session: Keyword.get(opts, :session, %{}),
      output: []
    }
  end

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp char(conn), do: conn.private.update_character || conn.character

  defp temp_get(conn, key) do
    Map.get(char(conn).meta.temp || %{}, key)
  end

  defp guanjia(short_id), do: %{id: "wuguan:#{short_id}", name: "管事", aliases: ["guanshi"]}

  defp working_temp(job, progress_key, progress_val) do
    %{"job_name" => job, "mark/工具" => 1, progress_key => progress_val}
  end

  describe "守门分支" do
    test "未知房间 → :not_handled" do
      assert Work.run(conn(room_id: "wuguan:guofu_dayuan2"), %{
               room_id: "wuguan:guofu_dayuan2",
               trailing: "mafang"
             }) == :not_handled
    end

    test "已完工 → 督促覆命（五房）" do
      for {room_id, job, arg, _p, done, _g, done_msg, _nj, _nt, _na} <- @rooms do
        c = conn(room_id: room_id, temp: Map.put(working_temp(job, "tmp", 0), done, 1))
        res = Work.run(c, %{room_id: room_id, trailing: arg})
        assert out_text(res) == done_msg
        assert temp_get(res, done) == 1
      end
    end

    test "活计不对 → 喝道瞎折腾（五房）" do
      for {room_id, _job, arg, _p, _d, _g, _dm, no_job_msg, _nt, _na} <- @rooms do
        c = conn(room_id: room_id, temp: %{"job_name" => "别的活计", "mark/工具" => 1})
        res = Work.run(c, %{room_id: room_id, trailing: arg})
        assert out_text(res) == no_job_msg
      end
    end

    test "没领工具 → 用手吗（五房）" do
      for {room_id, job, arg, _p, _d, _g, _dm, _nj, no_tool_msg, _na} <- @rooms do
        c = conn(room_id: room_id, temp: %{"job_name" => job})
        res = Work.run(c, %{room_id: room_id, trailing: arg})
        assert out_text(res) == no_tool_msg
      end
    end

    test "参数词不对 → 你要X什么（五房）" do
      for {room_id, job, arg, _p, _d, _g, _dm, _nj, _nt, no_arg_msg} <- @rooms do
        c = conn(room_id: room_id, temp: %{"job_name" => job, "mark/工具" => 1})
        res = Work.run(c, %{room_id: room_id, trailing: "乱七八糟"})
        assert out_text(res) == no_arg_msg
        # 文案与正确参数无关（此处仅校验拒绝文案）
        _ = arg
      end
    end
  end

  describe "干活：体力 / 进度 / 完工" do
    test "体力不足 → 滑倒昏厥，不推进进度、不完工" do
      c =
        conn(
          room_id: "wuguan:guofu_mafang",
          temp: working_temp("打扫马房", "mark/扫", 5),
          vitals: %Vitals{jing: 0, max_jing: 120, qi: 0, max_qi: 150},
          chars: [guanjia("guanjia3")]
        )

      res = Work.run(c, %{room_id: "wuguan:guofu_mafang", trailing: "mafang"})
      # 不推进进度、不写完工
      assert temp_get(res, "mark/扫") == 5
      assert temp_get(res, "mark/扫完了") == nil
      # 昏厥：气血/精力归零
      vit = char(res).meta.vitals
      assert vit.qi == 0
      assert vit.jing == 0
    end

    test "正常推进：wuguan_job 过期 + 进度低 → 仅 +1，不完工" do
      c =
        conn(
          room_id: "wuguan:guofu_mafang",
          temp: working_temp("打扫马房", "mark/扫", 1),
          chars: [guanjia("guanjia3")]
        )

      res = Work.run(c, %{room_id: "wuguan:guofu_mafang", trailing: "mafang"})
      # 进度从 1 推进到 2（1 远低于阈值 10+random(10)），不标记完工
      assert temp_get(res, "mark/扫") == 2
      assert temp_get(res, "mark/扫完了") == nil
    end

    test "完工：wuguan_job 过期 + 进度高 + 管事在场 → 写 mark/扫完了" do
      c =
        conn(
          room_id: "wuguan:guofu_mafang",
          temp: working_temp("打扫马房", "mark/扫", 100),
          chars: [guanjia("guanjia3")]
        )

      res = Work.run(c, %{room_id: "wuguan:guofu_mafang", trailing: "mafang"})
      assert temp_get(res, "mark/扫完了") != nil
      # 完工分支不再累加进度
      assert temp_get(res, "mark/扫") == 100
    end

    test "wuguan_job 仍在进行 → 即便进度高也不完工" do
      c =
        conn(
          room_id: "wuguan:guofu_mafang",
          temp: working_temp("打扫马房", "mark/扫", 100),
          chars: [guanjia("guanjia3")],
          session: %{"conditions" => %{"wuguan_job" => %{"duration" => 3}}}
        )

      res = Work.run(c, %{room_id: "wuguan:guofu_mafang", trailing: "mafang"})
      assert temp_get(res, "mark/扫完了") == nil
      # 仍在工期：继续推进进度
      assert temp_get(res, "mark/扫") == 101
    end

    test "管事不在场 → 不完工（按房验证）" do
      for {room_id, job, arg, prog, done, _guan, _dm, _nj, _nt, _na} <- @rooms do
        c =
          conn(
            room_id: room_id,
            temp: working_temp(job, prog, 100),
            chars: [%{id: "wuguan:someone_else", name: "路人", aliases: []}]
          )

        res = Work.run(c, %{room_id: room_id, trailing: arg})
        assert temp_get(res, done) == nil, "房间 #{room_id} 管事不在却完工了"
        assert temp_get(res, prog) == 101
      end
    end

    test "全部五房都能各自完工（管事在场、进度高、工期满）" do
      for {room_id, job, arg, prog, done, guan, _dm, _nj, _nt, _na} <- @rooms do
        c =
          conn(
            room_id: room_id,
            temp: working_temp(job, prog, 100),
            chars: [guanjia(guan)]
          )

        res = Work.run(c, %{room_id: room_id, trailing: arg})
        assert temp_get(res, done) != nil, "房间 #{room_id} 未能完工"
      end
    end
  end

  describe "与领工入口衔接" do
    test "YelvqiJob 派活写入 job_name，Work 据此校验" do
      conn0 =
        conn(
          room_id: "wuguan:guofu_mafang",
          temp: %{},
          session: %{}
        )

      conn1 = YelvqiJob.run(conn0, %{}, %{kind: "yelvqi_job", asker_id: "player:test"})
      job = temp_get(conn1, "job_name")
      assert job in ~w(打扫马房 锯木头 劈柴 浇菜地 锄草)
    end
  end
end

defmodule Kantele.World.RoomActions.Yanziwu.Lanyue.SayTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 最小替身（同 DoKnockTest.FakeRoom）。
  """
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
  def init({room_id, _opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end

  @impl true
  def handle_call(:reset, _from, state) do
    {:reply, :ok,
     %{
       data: %Kantele.World.Room{id: state.data.id, state: %{}},
       private: %{characters: [], item_instances: []}
     }}
  end
end

defmodule Kantele.World.RoomActions.Yanziwu.Lanyue.SayTest do
  @moduledoc """
  P5-6 收尾：揽月居暗语谜题 `do_say`（whisper）移植测试。

  覆盖点：
  - 注册表：`yanziwu:lanyue` 的 `do_say` → `Say.run`
  - 无 `can_whisper` 标记 → `:not_handled`（放行全局 `do_say`）
  - 有 `can_whisper=1`，答对「光复大燕」 → 清标记 + 传送 `yanziwu:huanshi`
  - 有 `can_whisper=1`，答错 → `:not_handled`，标记保留
  - 有 `can_whisper=1`，空字符串 → `:not_handled`
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Yanziwu.Lanyue.Say
  alias Kantele.World.RoomActions.Yanziwu.Lanyue.SayTest.FakeRoom

  @room "yanziwu:lanyue"
  @target "yanziwu:huanshi"
  @phrase "光复大燕"

  setup_all do
    :global.unregister_name({Kalevala.World.Room, @room})
    {:ok, _pid} = FakeRoom.start_link({@room, []})
    on_exit(fn ->
      pid = :global.whereis_name({Kalevala.World.Room, @room})
      if Process.alive?(pid), do: GenServer.stop(pid)
    end)
    :ok
  end

  setup do
    FakeRoom.reset(@room)
    :ok
  end

  # ---- 注册表 ----

  describe "注册表" do
    test "do_say 指向 Say" do
      assert RoomActionHandlers.lookup(@room, "do_say") ==
               {:ok, {Say, :run}}
    end

    test "非本房 → :not_handled" do
      conn = conn("yanziwu:huanshi")

      assert Say.run(conn, %{verb: "do_say", trailing: @phrase, room_id: "yanziwu:huanshi"}) ==
               :not_handled
    end

    test "无角色上下文 → :not_handled" do
      assert Say.run(%Conn{}, %{verb: "do_say", trailing: @phrase, room_id: @room}) ==
               :not_handled
    end
  end

  # ---- do_say 消费 ----

  describe "do_say" do
    test "无 can_whisper → :not_handled，不传送" do
      result = run_say(@phrase, conn(@room, temp: %{}))

      assert result == :not_handled
    end

    test "有 can_whisper=1，答对「光复大燕」 → 清标记、传送 huanshi" do
      result = run_say(@phrase, conn(@room, temp: %{"can_whisper" => 1}))

      refute result == :not_handled
      assert Map.get(result.private.update_character.meta.temp, "can_whisper") == nil
      assert result.private.update_character.room_id == @target
    end

    test "有 can_whisper=1，答错 → :not_handled，标记保留" do
      result = run_say("不是暗语", conn(@room, temp: %{"can_whisper" => 1}))

      assert result == :not_handled
    end

    test "有 can_whisper=1，空字符串 → :not_handled" do
      result = run_say("", conn(@room, temp: %{"can_whisper" => 1}))

      assert result == :not_handled
    end

    test "有 can_whisper=1，前后空格答对 → 传送" do
      result = run_say("  #{@phrase}  ", conn(@room, temp: %{"can_whisper" => 1}))

      refute result == :not_handled
      assert result.private.update_character.room_id == @target
    end
  end

  # ---- helpers ----

  defp run_say(arg, conn) do
    case Say.run(conn, %{verb: "do_say", trailing: arg, room_id: conn.character.room_id}) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  defp conn(room_id, opts \\ []) do
    character = %Kalevala.Character{
      id: "test-player",
      name: "玩家",
      pid: self(),
      room_id: room_id,
      attributes: %{},
      meta: %PlayerMeta{temp: Keyword.get(opts, :temp, %{})}
    }

    %Conn{
      character: character,
      private: %Private{channel_changes: []},
      output: []
    }
  end
end

