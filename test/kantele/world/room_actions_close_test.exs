defmodule Kantele.World.RoomActions.CloseActionTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身（同
  `DynamicExitTest.FakeRoom`），额外携带从 UCL 加载的 `action_config`。
  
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
       data: %Kantele.World.Room{id: room_id, action_config: action_config, state: %{}},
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

defmodule Kantele.World.RoomActions.CloseActionTest do
  @moduledoc """
  `do_close` 房间动词 handler 的独立测试（数据驱动重构试点：`close`）。
  
  覆盖 8 个 `do_close` handler：
  
  - `lingxiao:gate` / `shaolin:smdian`：双向门 + 2 秒后真正关（`close` 立刻播报）
  - `guanwai:xiuxishi` / `huashan:xiuxishi`：双向门，立刻关
  - `foshan:pm_restroom`：wiz_level 门槛（普通玩家 `:not_handled`）
  - `hangzhou:loveroom`：单向 `down` 出口 + `temp["plugin"]` 置位
  - `room:qianting` / `room:zoudao`：盘龙居双向木门 + 取消自动关门定时器
  
  这些用例原分散在 `room_actions_test.exs` 的 `DoubleGateTest` / `DynamicExitTest`
  / `OpenCloseTest` / `PanlongDoorTest` 四个模块里，按「数据驱动重构 SOP 步骤 1」
  原样搬到本文件（只做搬迁与调用点整理，未新增断言）；`open` 等其它动词的用例
  仍留在原模块。
  
  `DynamicExit` 原语（`close/4`、`close_after/5`、`cancel_close/2` 等）属于多动词
  共用的底层能力，其单测仍在 `DynamicExitTest`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Communication
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.CloseActionTest.FakeRoom
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Foshan.PmRestroom
  alias Kantele.World.RoomActions.Guanwai.Xiuxishi
  alias Kantele.World.RoomActions.Hangzhou.Loveroom.Close, as: LoveroomClose
  alias Kantele.World.RoomActions.Hangzhou.Loveroom.Open, as: LoveroomOpen
  alias Kantele.World.RoomActions.Huashan.Xiuxishi, as: HuashanXiuxishi
  alias Kantele.World.RoomActions.Lingxiao.Gate
  alias Kantele.World.RoomActions.Room.Panlong.Qianting.Close, as: QiantingClose
  alias Kantele.World.RoomActions.Room.Panlong.Qianting.Push, as: QiantingPush
  alias Kantele.World.RoomActions.Room.Panlong.Zoudao.Close, as: ZoudaoClose
  alias Kantele.World.RoomActions.Room.Panlong.Zoudao.Push, as: ZoudaoPush
  alias Kantele.World.RoomActions.Shaolin.Smdian

  @self_room "room:qianting"
  @neighbor_room "room:zoudao"
  @self_dir "north"
  @neighbor_dir "south"

  @room_ids [
    "lingxiao:gate",
    "lingxiao:shanya",
    "shaolin:smdian",
    "shaolin:guangchang1",
    "guanwai:xiuxishi",
    "guanwai:jingxiu",
    "huashan:xiuxishi",
    "huashan:xiaolu2",
    "foshan:pm_restroom",
    "hangzhou:loveroom",
    @self_room,
    @neighbor_room
  ]

  setup_all do
    # `action_config` 从真实 UCL 加载（`Loader.load/0`），测试直接验证世界数据；
    # FakeRoom 只保留其中的 `action_config`，exits / state 仍从空房间起。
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

  # ---- 注册表 ---------------------------------------------------------------

  describe "注册表" do
    test "8 间房的 do_close 都指向对应 handler" do
      assert RoomActionHandlers.lookup("lingxiao:gate", "do_close") ==
               {:ok, {Gate.Close, :run}}

      assert RoomActionHandlers.lookup("shaolin:smdian", "do_close") ==
               {:ok, {Smdian.Close, :run}}

      assert RoomActionHandlers.lookup("guanwai:xiuxishi", "do_close") ==
               {:ok, {Xiuxishi.Close, :run}}

      assert RoomActionHandlers.lookup("huashan:xiuxishi", "do_close") ==
               {:ok, {HuashanXiuxishi.Close, :run}}

      assert RoomActionHandlers.lookup("foshan:pm_restroom", "do_close") ==
               {:ok, {PmRestroom.Close, :run}}

      assert RoomActionHandlers.lookup("hangzhou:loveroom", "do_close") ==
               {:ok, {LoveroomClose, :run}}

      assert RoomActionHandlers.lookup(@self_room, "do_close") ==
               {:ok, {QiantingClose, :run}}

      assert RoomActionHandlers.lookup(@neighbor_room, "do_close") ==
               {:ok, {ZoudaoClose, :run}}
    end
  end

  # ---- 凌霄内门吊桥（2 秒后真正关） -----------------------------------------

  describe "lingxiao:gate（吊桥）" do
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
        DynamicExit.do_close_after(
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

  # ---- 少林山门殿（2 秒后真正关） -------------------------------------------

  describe "shaolin:smdian（山门）" do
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
        DynamicExit.do_close_after(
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

  # ---- 关外休息室（双向门，立刻关） -----------------------------------------

  describe "guanwai:xiuxishi（双向门）" do
    test "关门：两边都关、邻居房看到「门被人从里面关上了了」" do
      room = guanwai_rooms()
      DynamicExit.open(conn(room), room, "north", "guanwai:jingxiu", "")
      Room.set_exit("guanwai:jingxiu", "south", room)
      subscribe_room("guanwai:jingxiu")

      result = Xiuxishi.Close.run(conn(room), params(room, "door"))

      refute Room.has_exit_by_id?(room, "north")
      refute Room.has_exit_by_id?("guanwai:jingxiu", "south")
      assert published(result) == ["{npc}轻手轻脚的把门关上了。\n"]
      assert_receive {:room_message, "门被人从里面关上了了。\n"}, 500
    end

    test "关着时关门 → 门已经是关着的了" do
      room = guanwai_rooms()

      assert output_text(Xiuxishi.Close.run(conn(room), params(room, "door"))) ==
               "门已经是关着的了。\n"
    end

    test "关门的参数不认 north（LPC 只认 men/door）" do
      room = guanwai_rooms()

      assert output_text(Xiuxishi.Close.run(conn(room), params(room, "north"))) ==
               "你要关什么？\n"
    end
  end

  # ---- 华山休息室（双向门，立刻关） -----------------------------------------

  describe "huashan:xiuxishi（双向门）" do
    test "关门：west/east 都关" do
      room = huashan_rooms()
      DynamicExit.open(conn(room), room, "west", "huashan:xiaolu2", "")
      Room.set_exit("huashan:xiaolu2", "east", room)

      result = HuashanXiuxishi.Close.run(conn(room), params(room, "men"))

      refute Room.has_exit_by_id?(room, "west")
      refute Room.has_exit_by_id?("huashan:xiaolu2", "east")
      assert published(result) == ["{npc}一伸手，把门关上了。\n"]
    end
  end

  # ---- 佛山拍卖会后厅（wiz_level 门槛） -------------------------------------

  describe "foshan:pm_restroom（管理员关门）" do
    test "普通玩家 close → :not_handled（交回全局 close）" do
      room = start_room("foshan:pm_restroom")

      assert PmRestroom.Close.run(conn(room), params(room, "door")) == :not_handled
    end

    test "管理员关门 → 关 south 出口" do
      room = start_room("foshan:pm_restroom")
      DynamicExit.open(conn(room), room, "south", "foshan:pmc", "")

      result = PmRestroom.Close.run(conn(room, wiz_level: 3), params(room, "door"))

      refute Room.has_exit_by_id?(room, "south")
      assert published(result) == ["{npc}顺手一带，将通向拍卖后厅的小门关上了。\n"]
    end
  end

  # ---- 杭州情人房（单向 down 出口 + plugin 标记） ---------------------------

  describe "hangzhou:loveroom（关 down 出口）" do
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

  # ---- 盘龙居前庭 / 走道（双向木门 + 取消自动关门定时器） -------------------

  describe "room:qianting（前庭）" do
    test "close 关闭双向出口并取消自动关门定时器" do
      QiantingPush.run(conn(@self_room), params(@self_room, "push"))
      assert DynamicExit.open?(@self_room, @self_dir)

      conn = QiantingClose.run(conn(@self_room), params(@self_room, "close"))

      refute DynamicExit.open?(@self_room, @self_dir)
      refute DynamicExit.open?(@neighbor_room, @neighbor_dir)
      refute Room.get_state_by_id(@self_room, "exit_timer:panlong:gate")

      assert published(conn) |> Enum.any?(&(&1 =~ "合上大门"))
    end

    test "已关再 close 提示" do
      conn = QiantingClose.run(conn(@self_room), params(@self_room, "close"))
      assert output_text(conn) =~ "大门关着呢"
    end
  end

  describe "room:zoudao（走道）" do
    test "close 关闭双向出口（从走道侧发起）" do
      ZoudaoPush.run(conn(@neighbor_room), params(@neighbor_room, "push"))
      assert DynamicExit.open?(@self_room, @self_dir)

      ZoudaoClose.run(conn(@neighbor_room), params(@neighbor_room, "close"))

      refute DynamicExit.open?(@self_room, @self_dir)
      refute DynamicExit.open?(@neighbor_room, @neighbor_dir)
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp params(room_id, arg), do: %{verb: "close", trailing: arg, room_id: room_id}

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
      meta: Keyword.get(opts, :meta, %PlayerMeta{temp: Keyword.get(opts, :temp, %{})}),
      inventory: Keyword.get(opts, :inventory, [])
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
  defp output_text(conn), do: Enum.map_join(conn.output, & &1.data)
end
