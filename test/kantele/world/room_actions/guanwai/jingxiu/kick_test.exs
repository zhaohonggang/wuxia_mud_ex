defmodule Kantele.World.RoomActions.Guanwai.Jingxiu.KickTest.FakeRoom do
  @moduledoc """
  `{:global, {Kalevala.World.Room, room_id}}` 的最小替身。
  `Kantele.World.Room.set_exit/3` / `tell_room/2` / `delete_state_by_id/2` 通过这个
  全局名找到房间进程，所以测试必须在真实房号上注册一个进程。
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

defmodule Kantele.World.RoomActions.Guanwai.Jingxiu.KickTest do
  @moduledoc """
  `d/guanwai/jingxiu.c::do_kick`（`kick door|men`）：

  - 参数非 door/men → 「你要踢什么？\n」
  - 门已开 → 「大门开着，你踢它干吗？。\n」
  - qi<40 → 踢门不动、脚趾断、unconcious，qi=0，不开门
  - qi<100 → 门晃一下、脚痛、qi=20、max_qi-20，不开门
  - qi>=100 → 踹开大门、qi-100、清 person_inside、双向开门+10s自关
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Guanwai.Jingxiu.Kick
  alias Kantele.World.RoomActions.Guanwai.Jingxiu.KickTest.FakeRoom

  @self_room "guanwai:jingxiu"
  @inside "guanwai:xiuxishi"
  @dir "south"
  @neighbor_dir "north"

  @room_ids [@self_room, @inside]

  setup_all do
    pids =
      for room_id <- @room_ids do
        :global.unregister_name({Kalevala.World.Room, room_id})
        {:ok, pid} = FakeRoom.start_link({room_id, []})
        pid
      end

    on_exit(fn ->
      Enum.each(pids, fn pid -> if Process.alive?(pid), do: GenServer.stop(pid) end)
    end)

    :ok
  end

  setup do
    Enum.each(@room_ids, &FakeRoom.reset/1)
    :ok
  end

  # ---- 注册表 --------------------------------------------------------------

  describe "注册表" do
    test "do_kick 指向 Kick" do
      assert RoomActionHandlers.lookup(@self_room, "do_kick") == {:ok, {Kick, :run}}
    end
  end

  # ---- do_kick -------------------------------------------------------------

  describe "do_kick" do
    test "无参 → 你要踢什么？" do
      assert output(run("kick", "")) == "你要踢什么？\n"
    end

    test "错参（window 不是 door/men）→ 你要踢什么？" do
      assert output(run("kick", "window")) == "你要踢什么？\n"
    end

    test "门已经开着 → 大门开着，你踢它干吗？。\n" do
      DynamicExit.open(conn(), @self_room, @dir, @inside, "")
      assert output(run("kick", "door")) == "大门开着，你踢它干吗？。\n"
    end

    test "qi<40 → 脚趾几乎断了 + 昏厥，qi=0，不开门" do
      result = run("kick", "door", conn(qi: 30))

      c = character_of(result)
      assert c.meta.vitals.qi == 0
      assert output(result) == "你觉得脚趾几乎都要断了！\n"
      refute DynamicExit.open?(@self_room, @dir)
      assert published(result) == ["{npc}飞起一脚，狠狠的踢中大门，然而大门纹丝不动。\n"]
    end

    test "qi<100 → 脚非常痛 + qi=20 + max_qi-20，不开门" do
      result = run("kick", "door", conn(qi: 60))

      c = character_of(result)
      assert c.meta.vitals.qi == 20
      assert c.meta.vitals.max_qi == 80
      assert output(result) == "你觉得脚非常的痛！\n"
      refute DynamicExit.open?(@self_room, @dir)
      assert published(result) == ["{npc}飞起一脚，狠狠的踢中大门，然而大门只是晃了一下。\n"]
    end

    test "qi>=100 → 踹开门、qi扣100、双向出口、邻居看到姓名、登记10s定时器" do
      subscribe_room(@self_room)
      subscribe_room(@inside)

      result = run("kick", "door", conn(qi: 150, name: "张三"))

      c = character_of(result)
      assert c.meta.vitals.qi == 50
      assert DynamicExit.open?(@self_room, @dir)
      assert exit_target(@self_room, @dir) == @inside
      assert DynamicExit.open?(@inside, @neighbor_dir)
      assert exit_target(@inside, @neighbor_dir) == @self_room

      assert published(result) == [
               "{npc}飞起一脚，狠狠将大门踹开。\n",
               "{npc}飞起一脚，狠狠将大门踹开。\n"
             ]

      assert_received {:room_message, msg}, 500
      assert msg =~ "张三"
      assert {:once, _ref} = Room.get_state_by_id(@self_room, "exit_timer:push")
    end

    test "qi=100 刚好够 → 踹开门" do
      result = run("kick", "door", conn(qi: 100))

      c = character_of(result)
      assert c.meta.vitals.qi == 0
      assert DynamicExit.open?(@self_room, @dir)
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp run(verb, trailing, conn \\ nil) do
    conn = conn || conn()

    conn = %{conn | output: [], private: %{conn.private | channel_changes: []}}

    case Kick.run(conn, %{verb: verb, trailing: trailing, room_id: @self_room}) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  defp conn(opts \\ []) do
    qi = Keyword.get(opts, :qi, 100)
    name = Keyword.get(opts, :name, "张三")

    %Conn{
      character: %Kalevala.Character{
        id: "player:jingxiu_kick_test",
        name: name,
        room_id: @self_room,
        meta: %PlayerMeta{
          stats: %Stats{con: 15},
          vitals: %Vitals{qi: qi, max_qi: 100},
          combat: %Combat{}
        },
        inventory: []
      },
      private: %Private{channel_changes: []},
      output: []
    }

    # con 缺省需给个值，否则 Damage.unconcious/1 会 100 - nil 崩溃
    # （kick qi<40 路径会走 Break.unconcious/1 → Damage.handle_unconcious/1）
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
