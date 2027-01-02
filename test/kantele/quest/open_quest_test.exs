defmodule Kantele.Quest.OpenQuestTest do
  @moduledoc """
  LPC 開放任務多階段動態追殺 NPC 鏈（OpenQuest GenServer）測試。

  對應 `/clone/quest/{capture,judge,shen,trace}` 的 QUEST_OB 等價物。
  """

  use ExUnit.Case, async: false

  alias Kantele.Quest.OpenQuest

  setup_all do
    case Process.whereis(OpenQuestRegistry) do
      nil ->
        {:ok, _} = Registry.start_link(keys: :unique, partition: :none, name: OpenQuestRegistry)

      _pid ->
        :ok
    end

    :ok
  end

  defp base_task(type, npcs) do
    %{
      id: "oq-test-#{type}",
      type: type,
      stage: :ready,
      npcs: npcs,
      player_id: "player1",
      quester_id: "player1",
      created_at: 1_700_000_000,
      expires_at: 1_700_001_800,
      rewards: %{exp: 100, potential: 50},
      places: %{place1: "成都城", place2: "成都城", place3: "成都城"},
      cancelled?: false
    }
  end

  describe "create/1" do
    test "無效類型返回 {:error, :invalid_type}" do
      assert {:error, :invalid_type} = OpenQuest.create(type: :nonexistent)
    end

    test "無監督進程時 spawn 失敗返回 {:error, :spawn_failed}" do
      assert {:error, :spawn_failed} =
               OpenQuest.create(type: :shen, player_id: "player1", level: 1, combat_exp: 100_000)
    end
  end

  describe "build_npc_specs/7" do
    test "capture 生成 NPC1/NPC2/NPC3 三個規格" do
      specs =
        OpenQuest.build_npc_specs(
          :capture,
          %{place1: "成都城", place2: "兰州城", place3: "西域"},
          "player1",
          1,
          100_000,
          &:rand.uniform/1,
          1_700_000_000
        )

      assert map_size(specs) == 3
      assert Map.get(specs, :npc1).quest_stage == :npc1
      assert Map.get(specs, :npc2).quest_stage == :npc2
      assert Map.get(specs, :npc3).quest_stage == :npc3
      assert Map.get(specs, :npc1).place == "成都城"
      assert Map.get(specs, :npc2).place == "兰州城"
      assert Map.get(specs, :npc3).place == "西域"
      assert Map.get(specs, :npc1).quester == "player1"
      assert Map.get(specs, :npc1).combat_exp == 100_000
    end

    test "judge 生成 NPC1/NPC2 兩個規格" do
      specs =
        OpenQuest.build_npc_specs(
          :judge,
          %{place1: "成都城", place2: "兰州城"},
          "player1",
          1,
          100_000,
          &:rand.uniform/1,
          1_700_000_000
        )

      assert map_size(specs) == 2
      assert Map.get(specs, :npc1).quest_stage == :npc1
      assert Map.get(specs, :npc2).quest_stage == :npc2
    end

    test "shen 生成單個 NPC1 規格" do
      specs =
        OpenQuest.build_npc_specs(
          :shen,
          %{place1: "成都城"},
          "player1",
          1,
          100_000,
          &:rand.uniform/1,
          1_700_000_000
        )

      assert map_size(specs) == 1
      assert Map.get(specs, :npc1).quest_stage == :npc1
    end

    test "trace 生成 NPC1/NPC2 兩個規格" do
      specs =
        OpenQuest.build_npc_specs(
          :trace,
          %{place1: "成都城", place2: "兰州城"},
          "player1",
          1,
          100_000,
          &:rand.uniform/1,
          1_700_000_000
        )

      assert map_size(specs) == 2
      assert Map.get(specs, :npc1).quest_stage == :npc1
      assert Map.get(specs, :npc2).quest_stage == :npc2
    end
  end

  describe "task_limit/1 與 task_rewards/2" do
    test "task_limit 按類型返回超時秒數" do
      assert OpenQuest.task_limit(:capture) == 1800
      assert OpenQuest.task_limit(:shen) == 1800
      assert OpenQuest.task_limit(:judge) == 900
      assert OpenQuest.task_limit(:trace) == 900
    end

    test "task_rewards 隨 level 線性縮放" do
      r1 = OpenQuest.task_rewards(:capture, 1)
      r3 = OpenQuest.task_rewards(:capture, 3)

      assert r1.exp == 250
      assert r3.exp == 750
      assert r1.potential == 100
      assert r3.potential == 300
    end
  end

  describe "GenServer 階段推進（直接啟動 GenServer 繞過 spawn 需要監督進程的限制）" do
    test "capture：NPC1 死亡 → stage_2 → NPC2 死亡 → stage_3 → NPC3 死亡 → completed" do
      task =
        base_task(
          :capture,
          %{
            npc1: %{id: "npc1", name: "NPC1", room_id: "r1", alive: true, stage: :npc1},
            npc2: %{id: "npc2", name: "NPC2", room_id: "r2", alive: true, stage: :npc2},
            npc3: %{id: "npc3", name: "NPC3", room_id: "r3", alive: true, stage: :npc3}
          }
        )

      {:ok, _pid} =
        GenServer.start_link(
          OpenQuest,
          task,
          name: {:via, Registry, {OpenQuestRegistry, "oq-test-capture"}}
        )

      assert {:ok, :stage_2} = OpenQuest.npc_killed("oq-test-capture", "npc1")
      assert {:ok, :stage_3} = OpenQuest.npc_killed("oq-test-capture", "npc2")
      assert {:ok, :completed} = OpenQuest.npc_killed("oq-test-capture", "npc3")
    end

    test "capture：未知 NPC 返回 {:error, :unknown_npc}" do
      task =
        base_task(
          :capture,
          %{npc1: %{id: "npc1", name: "NPC1", room_id: "r1", alive: true, stage: :npc1}}
        )

      {:ok, _pid} =
        GenServer.start_link(
          OpenQuest,
          task,
          name: {:via, Registry, {OpenQuestRegistry, "oq-test-unknown"}}
        )

      assert {:error, :unknown_npc} = OpenQuest.npc_killed("oq-test-unknown", "nonexistent")
    end

    test "judge：NPC1 死亡 → stage_2，NPC2 死亡 → cancelled" do
      task =
        base_task(
          :judge,
          %{
            npc1: %{id: "npc1", name: "NPC1", room_id: "r1", alive: true, stage: :npc1},
            npc2: %{id: "npc2", name: "NPC2", room_id: "r2", alive: true, stage: :npc2}
          }
        )

      {:ok, _pid} =
        GenServer.start_link(
          OpenQuest,
          task,
          name: {:via, Registry, {OpenQuestRegistry, "oq-test-judge"}}
        )

      assert {:ok, :stage_2} = OpenQuest.npc_killed("oq-test-judge", "npc1")
      assert {:ok, :cancelled} = OpenQuest.npc_killed("oq-test-judge", "npc2")
    end

    test "shen：單階段 NPC 死亡 → completed" do
      task =
        base_task(
          :shen,
          %{npc1: %{id: "npc1", name: "NPC1", room_id: "r1", alive: true, stage: :npc1}}
        )

      {:ok, _pid} =
        GenServer.start_link(
          OpenQuest,
          task,
          name: {:via, Registry, {OpenQuestRegistry, "oq-test-shen"}}
        )

      assert {:ok, :completed} = OpenQuest.npc_killed("oq-test-shen", "npc1")
    end

    test "trace：NPC 死亡 → completed" do
      task =
        base_task(
          :trace,
          %{
            npc1: %{id: "npc1", name: "NPC1", room_id: "r1", alive: true, stage: :npc1},
            npc2: %{id: "npc2", name: "NPC2", room_id: "r2", alive: true, stage: :npc2}
          }
        )

      {:ok, _pid} =
        GenServer.start_link(
          OpenQuest,
          task,
          name: {:via, Registry, {OpenQuestRegistry, "oq-test-trace"}}
        )

      assert {:ok, :completed} = OpenQuest.npc_killed("oq-test-trace", "npc1")
    end

    test "已死亡的 NPC 再次擊殺返回 {:error, :already_dead}" do
      task =
        base_task(
          :shen,
          %{npc1: %{id: "npc1", name: "NPC1", room_id: "r1", alive: false, stage: :npc1}}
        )

      {:ok, _pid} =
        GenServer.start_link(
          OpenQuest,
          task,
          name: {:via, Registry, {OpenQuestRegistry, "oq-test-dead"}}
        )

      assert {:error, :already_dead} = OpenQuest.npc_killed("oq-test-dead", "npc1")
    end
  end

  describe "取消" do
    test "cancel/1 將 stage 設為 cancelled" do
      task =
        base_task(
          :capture,
          %{npc1: %{id: "npc1", name: "NPC1", room_id: "r1", alive: true, stage: :npc1}}
        )

      {:ok, _pid} =
        GenServer.start_link(
          OpenQuest,
          task,
          name: {:via, Registry, {OpenQuestRegistry, "oq-test-cancel"}}
        )

      OpenQuest.cancel("oq-test-cancel")
      Process.sleep(50)

      assert match?(
               {:ok, %{cancelled?: true, stage: :cancelled}},
               OpenQuest.get("oq-test-cancel")
             )
    end
  end
end
