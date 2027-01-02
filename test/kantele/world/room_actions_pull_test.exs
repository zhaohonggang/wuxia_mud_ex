defmodule Kantele.World.RoomActions.PullActionTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身（同
  `OpenActionTest.FakeRoom` / `CloseActionTest.FakeRoom`），额外携带从 UCL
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

  @doc "把房间复位成「空房间」：清空 state，取消遗留的自动关门定时器，保留 action_config。"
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

defmodule Kantele.World.RoomActions.PullActionTest do
  @moduledoc """
  P5-4al：`do_pull` 数据驱动重构的独立验证——3 间「单向开门 + 定时自关」房间。
  
  覆盖：
  - `quanzhen:diziju`（拉 cabinet，开 `down`→`quanc:mishi`，8s 后柜子合上）
  - `quanzhen:fu_woshi`（拉 drawer，开 `down`→`quanc:fu-midao`，5s 后床板合上）
  - `wanjiegu:tree_hole`（拉 大铁环/ring，开 `enter`→`wanjiegu:tunnel1`，10s 后木板盖住）
  
  3 个 handler 均已改为委托 `Kantele.World.RoomActions.PullAction.run/2`，
  配置下沉到 `data/world/*.ucl` 房间的 `action_config.pull`。
  
  `hengyang:furong1`（无出口操作，只设房间 temp）与
  `meizhuang:didao3`（自定义报错文案）形状独特，未纳入本表，仍保留
  各自 `.ex`，不在此验证范围内。
  
  房间由 `setup_all` 从 `Kantele.World.TestWorld.load()` 的真实 UCL 模板注册，携带
  `action_config.pull`；`setup` 复位只清 exits/state，保留 action_config。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.PullActionTest.FakeRoom
  alias Kantele.World.RoomActions.Quanzhen.Diziju.Pull, as: DizijuPull
  alias Kantele.World.RoomActions.Quanzhen.FuWoshi.Pull, as: FuWoshiPull
  alias Kantele.World.RoomActions.Wanjiegu.TreeHole.Pull, as: TreeHolePull

  @room_ids [
    "quanzhen:diziju",
    "quanzhen:fu_woshi",
    "wanjiegu:tree_hole"
  ]

  setup_all do
    world = Kantele.World.TestWorld.load()
    templates = Map.new(world.rooms, &{&1.id, &1})

    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, Map.fetch!(templates, room_id)})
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
    test "3 间房的 do_pull 都指向 PullAction 委托 handler" do
      assert RoomActionHandlers.lookup("quanzhen:diziju", "do_pull") ==
               {:ok, {DizijuPull, :run}}

      assert RoomActionHandlers.lookup("quanzhen:fu_woshi", "do_pull") ==
               {:ok, {FuWoshiPull, :run}}

      assert RoomActionHandlers.lookup("wanjiegu:tree_hole", "do_pull") ==
               {:ok, {TreeHolePull, :run}}
    end
  end

  # ---- quanzhen:diziju（拉 cabinet 开 down→quanc:mishi 单向） ----

  describe "quanzhen:diziju（拉 cabinet 开 down→quanc:mishi 单向）" do
    test "错词 → 你要拉开什么？" do
      conn = DizijuPull.run(conn("quanzhen:diziju"), params("quanzhen:diziju", "foo"))
      assert output(conn) == ["你要拉开什么？\n"]
      refute DynamicExit.open?("quanzhen:diziju", "down")
    end

    test "pull cabinet → 开 down→quanc:mishi + 8s 自关定时器" do
      _conn = DizijuPull.run(conn("quanzhen:diziju"), params("quanzhen:diziju", "cabinet"))

      assert DynamicExit.open?("quanzhen:diziju", "down")
      assert exit_target("quanzhen:diziju", "down") == "quanc:mishi"

      assert {:once, _ref} =
               Room.get_state_by_id("quanzhen:diziju", "exit_timer:knockpull:quanc:diziju")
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

  # ---- quanzhen:fu_woshi（拉 drawer 开 down→quanc:fu-midao 单向） ----

  describe "quanzhen:fu_woshi（拉 drawer 开 down→quanc:fu-midao 单向）" do
    test "错词 → 你要拉开什么？" do
      conn = FuWoshiPull.run(conn("quanzhen:fu_woshi"), params("quanzhen:fu_woshi", "foo"))
      assert output(conn) == ["你要拉开什么？\n"]
      refute DynamicExit.open?("quanzhen:fu_woshi", "down")
    end

    test "pull drawer → 开 down→quanc:fu-midao + 5s 自关定时器" do
      _conn = FuWoshiPull.run(conn("quanzhen:fu_woshi"), params("quanzhen:fu_woshi", "drawer"))

      assert DynamicExit.open?("quanzhen:fu_woshi", "down")
      assert exit_target("quanzhen:fu_woshi", "down") == "quanc:fu-midao"

      assert {:once, _ref} =
               Room.get_state_by_id("quanzhen:fu_woshi", "exit_timer:knockpull:quanc:fu_woshi")
    end

    test "5 秒后自关" do
      FuWoshiPull.run(conn("quanzhen:fu_woshi"), params("quanzhen:fu_woshi", "drawer"))

      :ok =
        DynamicExit.do_close_after(
          [{"quanzhen:fu_woshi", "down", "床板又合了起来，把洞口封住了。\n"}],
          false
        )

      refute DynamicExit.open?("quanzhen:fu_woshi", "down")
    end
  end

  # ---- wanjiegu:tree_hole（拉 大铁环 开 enter→wanjiegu:tunnel1 单向） ----

  describe "wanjiegu:tree_hole（拉 大铁环 开 enter→wanjiegu:tunnel1 单向）" do
    test "错词 → 你要拉什么？" do
      conn = TreeHolePull.run(conn("wanjiegu:tree_hole"), params("wanjiegu:tree_hole", "foo"))
      assert output(conn) == ["你要拉什么？\n"]
      refute DynamicExit.open?("wanjiegu:tree_hole", "enter")
    end

    test "pull 大铁环 → 开 enter→wanjiegu:tunnel1 + 10s 自关定时器" do
      _conn = TreeHolePull.run(conn("wanjiegu:tree_hole"), params("wanjiegu:tree_hole", "大铁环"))

      assert DynamicExit.open?("wanjiegu:tree_hole", "enter")
      assert exit_target("wanjiegu:tree_hole", "enter") == "wanjiegu:tunnel1"

      assert {:once, _ref} =
               Room.get_state_by_id(
                 "wanjiegu:tree_hole",
                 "exit_timer:knockpull:wanjiegu:tree_hole"
               )
    end

    test "ring 别名也能拉开（参数校验走 aliases 一致）" do
      _conn = TreeHolePull.run(conn("wanjiegu:tree_hole"), params("wanjiegu:tree_hole", "ring"))

      assert DynamicExit.open?("wanjiegu:tree_hole", "enter")
      assert exit_target("wanjiegu:tree_hole", "enter") == "wanjiegu:tunnel1"
    end

    test "10 秒后自关" do
      TreeHolePull.run(conn("wanjiegu:tree_hole"), params("wanjiegu:tree_hole", "ring"))

      :ok =
        DynamicExit.do_close_after(
          [{"wanjiegu:tree_hole", "enter", "木板晃了晃，将下面的洞口盖住了。\n"}],
          false
        )

      refute DynamicExit.open?("wanjiegu:tree_hole", "enter")
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp params(room_id, arg), do: %{verb: "pull", trailing: arg, room_id: room_id}

  # 房间由 `setup_all` 统一注册、`setup` 统一复位，这里只是保留调用点的可读性。
  defp conn(room_id, opts \\ []) do
    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "test-player"),
      name: Keyword.get(opts, :name, "玩家"),
      room_id: room_id,
      attributes: Map.merge(%{"wiz_level" => 0}, Keyword.get(opts, :attributes, %{})),
      meta: Keyword.get(opts, :meta, %PlayerMeta{temp: Keyword.get(opts, :temp, %{})}),
      inventory: Keyword.get(opts, :inventory, [])
    }

    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp output(conn), do: Enum.map(conn.output, & &1.data)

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
