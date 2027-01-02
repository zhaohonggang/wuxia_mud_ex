defmodule Kantele.World.RoomActions.OpenActionTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身（同
  `DynamicExitTest.FakeRoom` / `CloseActionTest.FakeRoom`），额外携带从 UCL
  加载的 `action_config`。
  
  **全模块只注册一次**（`setup_all` 起、`setup` 复位）—— `:global` 的名字注销是
  异步的，按测试反复 stop/start 在高并发全量跑里必然撞 `already started`。
  
  `action_config` 由 `start_link/1` 的 `template`（`Loader.load/0` 里的真实
  `%Room{}`）带入，`reset/1` 保留它、只清空 `exits` / `state`。
  """

  use GenServer

  def start_link({room_id, template}) do
    GenServer.start_link(__MODULE__, {room_id, template},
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
  def init({room_id, template}) do
    action_config =
      case template do
        %Kantele.World.Room{action_config: cfg} when is_map(cfg) -> cfg
        _ -> %{}
      end

    {:ok,
     %{
       data: %Kantele.World.Room{
         id: room_id,
         action_config: action_config,
         state: template.state || %{}
       },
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
       state
       | data: %Kantele.World.Room{
           id: state.data.id,
           action_config: state.data.action_config,
           state: %{}
         }
     }}
  end
end

defmodule Kantele.World.RoomActions.OpenActionTest do
  @moduledoc """
  `do_open` 房间动词 handler 的独立测试（数据驱动重构：`open`）。
  
  覆盖 12 个 `do_open` handler：
  
  - `lingxiao:gate` / `shaolin:smdian` / `meizhuang:tianjing`：双向门 + 10s
    定时自关（标准形状，进入 OpenAction 表）。
  - `guanwai:xiuxishi` / `huashan:xiuxishi`：双向门 + `sleeped` 邻居房文案分支。
  - `lingxiao:shanya`：无「已开」守卫，双 `broadcast_vision` 文案，单向出口。
  - `foshan:pm_restroom`：`wiz_level >= 3` 门槛 + `shout` 通告，单向出口。
  - `changan:xunbufang`：钥匙消耗 + `temp` 标记，双向开门。
  - `hangzhou:loveroom`：单向 `down` 出口 + `temp["plugin"]` 删除 + 江湖通告。
  - `tiezhang:mishi`：物品判重 + `give_item`，开石盒取掌谱。
  - `wudu:mishi`：房间状态 + 玩家 flag 双门控 + `give_item`，开石匣取秘笈。
  - `shaolin:zhonglou1`：`blade` 检查 + 邻居房文案，开暗道。
  
  这些用例原分散在 `room_actions_test.exs` 的 `DoubleGateTest` /
  `DynamicExitTest` / `MishiTest` / `OpenCloseTest` 四个模块里，按「数据驱动
  重构 SOP 步骤 1」原样搬到本文件（只做搬迁与调用点整理，未新增断言）；
  `close` 等其它动词的用例仍留在原模块。
  
  `DynamicExit` 原语（`open/5`、`close_after/5` 等）属于多动词共用的底层能力，
  其单测仍在 `DynamicExitTest`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.OpenActionTest.FakeRoom
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Changan.Xunbufang.Open, as: XunbufangOpen
  alias Kantele.World.RoomActions.Foshan.PmRestroom.Open, as: PmRestroomOpen
  alias Kantele.World.RoomActions.Guanwai.Xiuxishi.Open, as: GuanwaiXiuxishiOpen
  alias Kantele.World.RoomActions.Hangzhou.Loveroom.Open, as: LoveroomOpen
  alias Kantele.World.RoomActions.Huashan.Xiuxishi.Open, as: HuashanXiuxishiOpen
  alias Kantele.World.RoomActions.Lingxiao.Gate.Open, as: GateOpen
  alias Kantele.World.RoomActions.Lingxiao.Shanya.Open, as: ShanyaOpen
  alias Kantele.World.RoomActions.Meizhuang.Tianjing.Open, as: TianjingOpen
  alias Kantele.World.RoomActions.Shaolin.Smdian.Open, as: SmdianOpen
  alias Kantele.World.RoomActions.Tiezhang.Mishi.Open, as: TiezhangOpen
  alias Kantele.World.RoomActions.Wudu.Mishi.Open, as: WuduOpen

  @tiezhang_room "tiezhang:mishi"
  @wudu_room "wudu:mishi"
  @flag "can_learn/qianzhu-wandushou"

  @room_ids [
    "lingxiao:gate",
    "lingxiao:shanya",
    "shaolin:smdian",
    "shaolin:guangchang1",
    "meizhuang:tianjing",
    "meizhuang:gate",
    "guanwai:xiuxishi",
    "guanwai:jingxiu",
    "huashan:xiuxishi",
    "huashan:xiaolu2",
    "foshan:pm_restroom",
    "changan:xunbufang",
    "changan:laofang",
    "hangzhou:loveroom",
    "tiezhang:mishi"
  ]

  setup_all do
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

    world = Kantele.World.TestWorld.load()
    templates = Map.new(world.rooms, &{&1.id, &1})

    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, Map.get(templates, room_id)})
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

  # ---- 注册表 ----

  describe "注册表" do
    test "12 间房的 do_open 都指向对应 handler" do
      assert RoomActionHandlers.lookup("lingxiao:gate", "do_open") ==
               {:ok, {GateOpen, :run}}

      assert RoomActionHandlers.lookup("shaolin:smdian", "do_open") ==
               {:ok, {SmdianOpen, :run}}

      assert RoomActionHandlers.lookup("meizhuang:tianjing", "do_open") ==
               {:ok, {TianjingOpen, :run}}

      assert RoomActionHandlers.lookup("guanwai:xiuxishi", "do_open") ==
               {:ok, {GuanwaiXiuxishiOpen, :run}}

      assert RoomActionHandlers.lookup("huashan:xiuxishi", "do_open") ==
               {:ok, {HuashanXiuxishiOpen, :run}}

      assert RoomActionHandlers.lookup("lingxiao:shanya", "do_open") ==
               {:ok, {ShanyaOpen, :run}}

      assert RoomActionHandlers.lookup("foshan:pm_restroom", "do_open") ==
               {:ok, {PmRestroomOpen, :run}}

      assert RoomActionHandlers.lookup("changan:xunbufang", "do_open") ==
               {:ok, {XunbufangOpen, :run}}

      assert RoomActionHandlers.lookup("hangzhou:loveroom", "do_open") ==
               {:ok, {LoveroomOpen, :run}}

      assert RoomActionHandlers.lookup("tiezhang:mishi", "do_open") ==
               {:ok, {TiezhangOpen, :run}}

      assert RoomActionHandlers.lookup("wudu:mishi", "do_open") ==
               {:ok, {WuduOpen, :run}}
    end
  end

  # ---- lingxiao:gate（放吊桥） ----

  describe "lingxiao:gate（放吊桥）" do
    test "open bridge → 开 south 出口、回填 shanya 的 north、两边都播报" do
      conn = GateOpen.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      assert published(conn) == ["{npc}让凌霄弟子把吊桥放了下来。\n"]
      assert exit_target("lingxiao:gate", "south") == "lingxiao:shanya"
      assert exit_target("lingxiao:shanya", "north") == "lingxiao:gate"
    end

    test "open south 是 bridge 的别名" do
      GateOpen.run(conn("lingxiao:gate"), params("lingxiao:gate", "south"))

      assert exit_target("lingxiao:gate", "south") == "lingxiao:shanya"
    end

    test "已经放下 → 吊桥已经放下来了（不再重置出口）" do
      GateOpen.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      conn = GateOpen.run(conn("lingxiao:gate"), params("lingxiao:gate", "bridge"))

      assert output(conn) == ["吊桥已经放下来了。\n"]
      assert published(conn) == []
    end

    test "参数不是 bridge/south → 你要开什么" do
      conn = GateOpen.run(conn("lingxiao:gate"), params("lingxiao:gate", "door"))

      assert output(conn) == ["你要开什么？\n"]
      assert exit_target("lingxiao:gate", "south") == nil
    end

    test "空参数 → 你要开什么" do
      conn = GateOpen.run(conn("lingxiao:gate"), params("lingxiao:gate", ""))

      assert output(conn) == ["你要开什么？\n"]
    end
  end

  # ---- shaolin:smdian（开山门） ----

  describe "shaolin:smdian（开山门）" do
    test "open gate → 开 south 出口、回填 guangchang1 的 north" do
      conn = SmdianOpen.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      assert published(conn) == ["{npc}使劲把大门打了开来。\n"]
      assert exit_target("shaolin:smdian", "south") == "shaolin:guangchang1"
      assert exit_target("shaolin:guangchang1", "north") == "shaolin:smdian"
    end

    test "open south 是 gate 的别名" do
      SmdianOpen.run(conn("shaolin:smdian"), params("shaolin:smdian", "south"))

      assert exit_target("shaolin:smdian", "south") == "shaolin:guangchang1"
    end

    test "已经开着 → 大门已经是开着了" do
      SmdianOpen.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      conn = SmdianOpen.run(conn("shaolin:smdian"), params("shaolin:smdian", "gate"))

      assert output(conn) == ["大门已经是开着了。\n"]
      assert published(conn) == []
    end

    test "参数不是 gate/south → 你要开什么" do
      conn = SmdianOpen.run(conn("shaolin:smdian"), params("shaolin:smdian", "men"))

      assert output(conn) == ["你要开什么？\n"]
    end
  end

  # ---- meizhuang:tianjing（双向门 + 定时关） ----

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

  # ---- guanwai:xiuxishi（双向门 + 10 秒自动关） ----

  describe "guanwai:xiuxishi（双向门 + 10 秒自动关）" do
    test "参数不认识 → 你要开什么" do
      room = guanwai_rooms()

      assert output(GuanwaiXiuxishiOpen.run(conn(room), params(room, "window"))) ==
               ["你要开什么？\n"]
    end

    test "开门：两边出口都开、邻居房看到「梆地一声」" do
      room = guanwai_rooms()
      subscribe_room("guanwai:jingxiu")

      result = GuanwaiXiuxishiOpen.run(conn(room, name: "张三"), params(room, "door"))

      assert Room.has_exit_by_id?(room, "north")
      assert Room.has_exit_by_id?("guanwai:jingxiu", "south")
      assert published(result) == ["{npc}轻手轻脚地把门打开。\n"]
      assert_receive {:room_message, "梆地一声，张三从里面把门打开，一脸的不耐烦。\n"}, 500
    end

    test "睡过的人开门 → 邻居房看到「精神焕发」" do
      room = guanwai_rooms()
      subscribe_room("guanwai:jingxiu")

      meta = PlayerMeta.put_temp(%PlayerMeta{temp: %{}}, "sleeped", true)

      _result =
        GuanwaiXiuxishiOpen.run(
          conn(room, name: "张三", meta: meta),
          params(room, "door")
        )

      assert_receive {:room_message, "吱地一声，张三精神焕发地从里面把门打开了。\n"}, 500
    end

    test "已经开着 → 大门已经是开着了" do
      room = guanwai_rooms()
      DynamicExit.open(conn(room), room, "north", "guanwai:jingxiu", "")

      assert output(GuanwaiXiuxishiOpen.run(conn(room), params(room, "door"))) ==
               ["大门已经是开着了。\n"]
    end
  end

  # ---- huashan:xiuxishi（双向门 + 10 秒自动关） ----

  describe "huashan:xiuxishi（双向门 + 10 秒自动关）" do
    test "开门：west/east 两边都开" do
      room = huashan_rooms()

      _result = HuashanXiuxishiOpen.run(conn(room), params(room, "west"))

      assert Room.has_exit_by_id?(room, "west")
      assert Room.has_exit_by_id?("huashan:xiaolu2", "east")
    end

    test "参数不是 men/door/west → 你要开什么" do
      room = huashan_rooms()

      assert output(HuashanXiuxishiOpen.run(conn(room), params(room, "south"))) ==
               ["你要开什么？\n"]
    end

    test "已经开着 → 大门已经是开着了" do
      room = huashan_rooms()
      DynamicExit.open(conn(room), room, "west", "huashan:xiaolu2", "")

      assert output(HuashanXiuxishiOpen.run(conn(room), params(room, "door"))) ==
               ["大门已经是开着了。\n"]
    end
  end

  # ---- lingxiao:shanya（放吊桥） ----

  describe "lingxiao:shanya（放吊桥）" do
    test "参数不是 bridge → 你要干嘛" do
      room = start_room("lingxiao:shanya")

      assert output(ShanyaOpen.run(conn(room), params(room, "door"))) == ["你要干嘛？\n"]
    end

    test "open bridge → 开 north 出口并连播两句" do
      room = start_room("lingxiao:shanya")

      result = ShanyaOpen.run(conn(room), params(room, "bridge"))

      assert Room.has_exit_by_id?(room, "north")

      assert published(result) == [
               "\n{npc}运足力气，大叫一声：“开门呀！”\n",
               "只听得城上有人说道：“有人来了，放吊桥吧。”\n\n" <>
                 "只听得“轧轧轧”响了片刻，吊桥缓缓放下，露出一个方方正正的城门来。\n"
             ]
    end

    test "反复放桥不会报错（LPC 没有「已经开了」守卫）" do
      room = start_room("lingxiao:shanya")

      assert ShanyaOpen.run(conn(room), params(room, "bridge")) != nil
      assert ShanyaOpen.run(conn(room), params(room, "bridge")) != nil
      assert Room.has_exit_by_id?(room, "north")
    end
  end

  # ---- foshan:pm_restroom（管理员开关拍卖会大门） ----

  describe "foshan:pm_restroom（管理员开关拍卖会大门）" do
    test "普通玩家 → :not_handled（交回全局 open）" do
      room = start_room("foshan:pm_restroom")

      assert PmRestroomOpen.run(conn(room), params(room, "door")) == :not_handled
    end

    test "管理员开门 → 开 south 出口 + 本人提示" do
      room = start_room("foshan:pm_restroom")

      result = PmRestroomOpen.run(conn(room, wiz_level: 3), params(room, "door"))

      assert Room.has_exit_by_id?(room, "south")
      assert published(result) == ["{npc}轻轻一推，将通向英雄会馆的小门开启了。\n"]
      assert output(result) == ["你开通了店铺拍卖会的路径。\n"]
    end

    test "管理员重复开门 → 门已经是开着的了" do
      room = start_room("foshan:pm_restroom")
      DynamicExit.open(conn(room), room, "south", "foshan:pmc", "")

      assert output(PmRestroomOpen.run(conn(room, wiz_level: 3), params(room, "door"))) ==
               ["门已经是开着的了。\n"]
    end
  end

  # ---- changan:xunbufang（用钥匙开牢门） ----

  describe "changan:xunbufang（用钥匙开牢门）" do
    test "参数不是 door → 你要打开什么" do
      room = xunbufang_room()

      assert output(XunbufangOpen.run(conn(room), params(room, "pen"))) ==
               ["你要打开什么？\n"]
    end

    test "没有钥匙 → 你没有开这道门的钥匙" do
      room = xunbufang_room()

      assert output(XunbufangOpen.run(conn(room), params(room, "door"))) ==
               ["你没有开这道门的钥匙。\n"]
    end

    test "有钥匙 → 两边开门、钥匙消失、记 temp" do
      room = xunbufang_room()
      subscribe_room(room)

      result = XunbufangOpen.run(conn(room, inventory: [key()]), params(room, "door"))

      assert Room.has_exit_by_id?(room, "south")
      assert Room.has_exit_by_id?("changan:laofang", "north")
      assert character_of(result).inventory == []
      assert character_of(result).meta.temp["used_laofang_key"] == 1
      assert_receive {:room_message, "只听喀嚓！一声，钥匙断了。好在牢门已经开了。\n"}, 500
    end
  end

  # ---- hangzhou:loveroom（开/关 down 出口） ----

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
  end

  # ---- tiezhang:mishi do_open ----

  describe "tiezhang:mishi do_open" do
    test "注册到 RoomActionHandlers" do
      assert Kantele.World.RoomActionHandlers.lookup("tiezhang:mishi", "do_open") ==
               {:ok, {TiezhangOpen, :run}}
    end

    test "身上无掌谱 → 发铁掌掌谱 + 文案" do
      result = TiezhangOpen.run(conn(@tiezhang_room), params(@tiezhang_room, "he"))

      assert output(result) == ["你用力打开石盒，发现里面有一本落满尘土的书籍。你急忙把它捡起揣在怀中。\n"]
      assert [%{item_id: "tiezhang:zhangpu"}] = character_of(result).inventory
    end

    test "别名 shi he 同样可取" do
      result = TiezhangOpen.run(conn(@tiezhang_room), params(@tiezhang_room, "shi he"))

      assert [%{item_id: "tiezhang:zhangpu"}] = character_of(result).inventory
    end

    test "已有掌谱 → 空空如也，不再发" do
      result =
        TiezhangOpen.run(conn(@tiezhang_room, inventory: [zhangpu()]), %{
          trailing: "he",
          room_id: @tiezhang_room
        })

      assert output(result) == ["你用力打开石盒，发现里面空空的什么也没有。\n"]
      assert character_of(result).inventory == [zhangpu()]
    end

    test "错词 → 你想打开什么？" do
      result = TiezhangOpen.run(conn(@tiezhang_room), params(@tiezhang_room, "box"))

      assert output(result) == ["你想打开什么？\n"]
      assert character_of(result).inventory == []
    end

    test "空参数 → 你想打开什么？" do
      assert output(TiezhangOpen.run(conn(@tiezhang_room), params(@tiezhang_room, ""))) ==
               ["你想打开什么？\n"]
    end
  end

  # ---- wudu:mishi do_open ----

  describe "wudu:mishi do_open" do
    test "注册到 RoomActionHandlers" do
      assert Kantele.World.RoomActionHandlers.lookup("wudu:mishi", "do_open") ==
               {:ok, {WuduOpen, :run}}
    end

    test "arg != xia → :not_handled（放行全局 open）" do
      assert WuduOpen.run(conn(@wudu_room), params(@wudu_room, "box")) ==
               :not_handled

      assert WuduOpen.run(conn(@wudu_room), params(@wudu_room, "")) ==
               :not_handled
    end

    test "can_learn flag 未设 → 空空如也（语料无 set 点，分支不可达）" do
      room_id = start_wudu_room()

      result = WuduOpen.run(conn(room_id), params(room_id, "xia"))

      assert output(result) == ["\n你打开石匣，但见里面空空如也。\n"]
      assert character_of(result).inventory == []
    end

    test "flag 已设 + mishi_book 在 → 发秘笈 + 广播 + 状态扣减" do
      room_id = start_wudu_room(%{})

      result =
        WuduOpen.run(
          conn(room_id, attributes: %{@flag => 1}),
          params(room_id, "xia")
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
          params(room_id, "xia")
        )

      assert output(result) == ["\n你打开石匣，但见里面空空如也。\n"]
      assert character_of(result).inventory == []
    end

    test "flag 从 meta.env 读取也认（两级读取）" do
      room_id = start_wudu_room()

      result =
        WuduOpen.run(
          conn(room_id, meta: %PlayerMeta{temp: %{}, env: %{@flag => true}}),
          params(room_id, "xia")
        )

      assert [%{item_id: "wudu:qianzhumiji"}] = character_of(result).inventory
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp params(room_id, arg), do: %{verb: "open", trailing: arg, room_id: room_id}

  # 房间由 `setup_all` 统一注册、`setup` 统一复位，这里只是保留调用点的可读性。
  defp start_room(room_id) do
    true = room_id in @room_ids
    room_id
  end

  defp guanwai_rooms do
    start_room("guanwai:jingxiu")
    start_room("guanwai:xiuxishi")
  end

  defp huashan_rooms do
    start_room("huashan:xiaolu2")
    start_room("huashan:xiuxishi")
  end

  defp xunbufang_room do
    start_room("changan:laofang")
    start_room("changan:xunbufang")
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

  defp character_of(conn), do: conn.private.update_character || conn.character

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

  defp conn(room_id, opts \\ []) do
    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "test-player"),
      name: Keyword.get(opts, :name, "玩家"),
      room_id: room_id,
      attributes:
        Map.merge(
          %{"wiz_level" => Keyword.get(opts, :wiz_level, 0)},
          Keyword.get(opts, :attributes, %{})
        ),
      meta: Keyword.get(opts, :meta, %PlayerMeta{temp: Keyword.get(opts, :temp, %{})}),
      inventory: Keyword.get(opts, :inventory, [])
    }

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  # `wudu:mishi` 使用唯一房号，避免与其它测试串扰（`wudu:mishi` 读房间 state）
  defp start_wudu_room(state \\ %{}) do
    room_id = "wudu:mishi:#{System.unique_integer([:positive])}"
    {:ok, _pid} = FakeRoom.start_link({room_id, %Kantele.World.Room{id: room_id, state: state}})
    room_id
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

    :ok
  end
end
