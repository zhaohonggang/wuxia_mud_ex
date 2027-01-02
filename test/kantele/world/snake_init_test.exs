defmodule Kantele.World.SnakeInitTest do
  @moduledoc """
  `inherit/char/snake.c init()` 的蛇类自动开战判定。

  对照 LPC：

      if ((int)me->query_skill("shedu-qiqiao", 1) < 100 &&
          !(ob = present("xionghuang", this_player())))
      {
              remove_call_out("kill_ob");
              call_out("kill_ob", 0, me);
      }

  本测试只验证判定与事件投递；不造真房间进程。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.Stats
  alias Kantele.World.SnakeInit

  defp snake(overrides \\ %{}) do
    Map.merge(
      %{
        id: "snake-1",
        name: "毒蛇",
        pid: self(),
        room_id: "baituo:cao1",
        meta: %{env: %{"is_snake" => 1}}
      },
      overrides
    )
  end

  defp player(overrides \\ %{}) do
    Map.merge(
      %{
        id: "player:1",
        name: "张三",
        pid: self(),
        room_id: "baituo:cao1",
        meta: %{stats: %Stats{skills: %{"shedu-qiqiao" => 0}}},
        inventory: []
      },
      overrides
    )
  end

  describe "snake?/1" do
    test "env 带 is_snake=1 → true" do
      assert SnakeInit.snake?(snake())
    end

    test "env 无标记 → false（普通 NPC 不触发蛇的 init）" do
      refute SnakeInit.snake?(snake(%{meta: %{env: %{}}}))
    end

    test "非 map → false" do
      refute SnakeInit.snake?(nil)
    end
  end

  describe "shedu_low?/1" do
    test "蛇毒奇巧 99 → true" do
      assert SnakeInit.shedu_low?(
               player(%{meta: %{stats: %Stats{skills: %{"shedu-qiqiao" => 99}}}})
             )
    end

    test "蛇毒奇巧 100 → false（恰好不触发）" do
      refute SnakeInit.shedu_low?(
               player(%{meta: %{stats: %Stats{skills: %{"shedu-qiqiao" => 100}}}})
             )
    end

    test "没有该技能 → true（等级 0）" do
      assert SnakeInit.shedu_low?(player(%{meta: %{stats: %Stats{skills: %{}}}}))
    end
  end

  describe "has_xionghuang?/1" do
    test "背包 item_id 含 xionghuang → true" do
      assert SnakeInit.has_xionghuang?(player(%{inventory: [%{item_id: "clone_lib:xionghuang"}]}))
    end

    test "背包实例 name 带「雄黄」→ true" do
      assert SnakeInit.has_xionghuang?(player(%{inventory: [%{name: "雄黄"}]}))
    end

    test "无关物品 → false" do
      refute SnakeInit.has_xionghuang?(player(%{inventory: [%{item_id: "clone_lib:sherou"}]}))
    end
  end

  describe "kill_ob/2（0 拍 call_out 回调）" do
    test "符合门槛 → 双向 combat/start 各投一条" do
      conn = build_conn(snake())

      SnakeInit.kill_ob(conn, player())

      events = collect_combat_starts()

      assert length(events) == 2
      assert Enum.all?(events, &(&1.topic == "combat/start"))
      assert Enum.all?(events, &(&1.data.type == "kill"))
    end

    test "蛇毒奇巧 >= 100 → 不开战" do
      conn = build_conn(snake())

      SnakeInit.kill_ob(conn, player(%{meta: %{stats: %Stats{skills: %{"shedu-qiqiao" => 100}}}}))

      assert collect_combat_starts() == []
    end

    test "带雄黄 → 不开战" do
      conn = build_conn(snake())

      SnakeInit.kill_ob(conn, player(%{inventory: [%{item_id: "clone_lib:xionghuang"}]}))

      assert collect_combat_starts() == []
    end

    test "非蛇类 NPC → 不开战" do
      conn = build_conn(snake(%{meta: %{env: %{}}}))

      SnakeInit.kill_ob(conn, player())

      assert collect_combat_starts() == []
    end

    test "player_ref 不是玩家 id → 不开战" do
      conn = build_conn(snake())

      SnakeInit.kill_ob(conn, %{id: "npc-2", pid: self(), name: "兔", room_id: "baituo:cao1"})

      assert collect_combat_starts() == []
    end
  end

  describe "NpcInit.init/2 接入（玩家进屋）" do
    test "蛇 + 玩家 → 排一次 npc/call-out" do
      assert :skip == Kantele.World.NpcInit.init(snake(), player())

      assert_receive %Event{
                       topic: "npc/call-out",
                       data: %{module: SnakeInit, function: :kill_ob}
                     },
                     1_000
    end

    test "非蛇 NPC → 不排 call-out" do
      assert :skip == Kantele.World.NpcInit.init(snake(%{meta: %{env: %{}}}), player())

      refute_receive %Event{topic: "npc/call-out"}, 50
    end
  end

  describe "schedule/1" do
    test "0 拍把 npc/call-out 投回蛇自己" do
      assert :ok == SnakeInit.schedule(snake())

      assert_receive %Event{
                       topic: "npc/call-out",
                       data: %{module: SnakeInit, function: :kill_ob}
                     },
                     1_000
    end

    test "无 pid → {:error, :no_process}" do
      assert {:error, :no_process} == SnakeInit.schedule(snake(%{pid: nil}))
    end
  end

  defp collect_combat_starts do
    Stream.repeatedly(fn ->
      receive do
        %Event{topic: "combat/start"} = event -> {:ok, event}
      after
        0 -> :done
      end
    end)
    |> Enum.take_while(&(&1 != :done))
    |> Enum.map(&elem(&1, 1))
  end
end
