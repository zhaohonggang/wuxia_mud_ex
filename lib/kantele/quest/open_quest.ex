defmodule Kantele.Quest.OpenQuest do
  @moduledoc """
  LPC 開放任務多階段動態追殺 NPC 鏈的 QUEST_OB 等價物（引擎級設計）。

  對應 LPC `/clone/quest/{capture,judge,shen,trace}` 及其 `inherit QUEST_OB`：

  - `capture`：NPC1 → NPC2 → NPC3 三階段追殺鏈（30 分鐘超時）
  - `judge`：NPC1 → NPC2 兩階段裁決鏈（15 分鐘超時）
  - `shen`：單階段殺人加神（NPC 死亡即觸發任務取消，30 分鐘超時）
  - `trace`：NPC1 → NPC2 兩階段尋人鏈（15 分鐘超時）

  本模組作為 GenServer 運行，管理：
  - 任務狀態機（ready → stage_2 → stage_3 → completed / expired / cancelled）
  - 動態 NPC 實體列表（id / name / room_id / alive / stage）
  - 死亡鉤子聯動：戰鬥結算時 NPC 死亡通知本 GenServer，推進階段
  - 任務超時自動取消並銷毀所有 NPC

  與 `QuestTargetNPC`（生產侧）與 `QuestTarget`（id→房間索引）分層：
  - 本模組負責「多階段 NPC 鏈的邏輯調度」
  - `QuestTargetNPC.spawn/1` 負責單個 NPC 的落位與進程啟動
  - `QuestTarget.register/2` 負責 id→房間索引（供 rideto npc 定位）
  """

  use GenServer

  require Logger

  alias Kantele.World.QuestTarget
  alias Kantele.World.QuestTargetNPC

  # 30 分鐘
  @default_limit_capture 1800
  # 30 分鐘
  @default_limit_shen 1800
  # 15 分鐘
  @default_limit_judge 900
  # 15 分鐘
  @default_limit_trace 900

  # ---- 狀態結構 ----
  # %{
  #   id: "oq-capture-...",
  #   type: :capture | :judge | :shen | :trace,
  #   stage: :ready | :stage_2 | :stage_3 | :completed | :expired | :cancelled,
  #   npcs: %{
  #     npc1_id => %{id, name, room_id, alive: true, stage: :npc1},
  #     npc2_id => %{id, name, room_id, alive: true, stage: :npc2},
  #     npc3_id => %{id, name, room_id, alive: true, stage: :npc3}
  #   },
  #   player_id: nil,            # 接任務玩家 id（quester）
  #   quester_id: nil,           # 等同上
  #   created_at: unixts,
  #   expires_at: unixts,
  #   rewards: %{exp:, potential:, score:, weiwang:, coins:},
  #   places: %{place1:, place2:, place3:},  # LPC 隨機地點
  #   cancelled?: false
  # }

  @doc false
  def child_spec(opts) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [opts]}
    }
  end

  @doc "啟動（名稱可選，支援測試匿名實例）"
  def start_link(opts) do
    name = opts[:name] || __MODULE__
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  # ---- 公共 API ----

  @doc """
  建立一個新的多階段追殺任務並落地所有 NPC。

  opts 欄位：
  - :type（:capture/:judge/:shen/:trace）
  - :player_id（接任務者 id，寫入各 NPC meta.temp["quester"]）
  - :level（難度 1..3，影響 NPC 屬性與獎勵）
  - :combat_exp（接任務者戰鬥經驗，影響 NPC 屬性派生）
  - :places（可選，預設自動從 QuestTargetNPC.places/1 隨機選取）
  - :rng（可選，測試用確定性隨機）
  - :now（可選，Unix 秒）

  返回 {:ok, task} 或 {:error, reason}。
  """
  def create(opts \\ []) do
    opts = Enum.into(opts, %{})
    type = Map.get(opts, :type)
    player_id = Map.get(opts, :player_id, "")
    level = Map.get(opts, :level, 1)
    combat_exp = Map.get(opts, :combat_exp, 0)
    rng = Map.get(opts, :rng, &:rand.uniform/1)
    now = Map.get(opts, :now) || :os.system_time(:second)

    cond do
      type not in [:capture, :judge, :shen, :trace] ->
        {:error, :invalid_type}

      true ->
        do_create(type, player_id, level, combat_exp, rng, now, opts)
    end
  end

  defp do_create(type, player_id, level, combat_exp, rng, now, opts) do
    # 選取隨機地點（LPC NPC_D->random_place({ "西域", ... }））
    places = select_places(type, rng, Map.get(opts, :places))

    # 生成各階段 NPC 規格（LPC new(CLASS_D("generate")/capturenpc1) 等）
    npcs_specs = build_npc_specs(type, places, player_id, level, combat_exp, rng, now)

    # 先生成 task_id，以便寫入各 NPC meta.temp["quest_ob"]（死亡鉤子聯動所需）
    task_id = "oq-#{type}-#{:erlang.system_time(:millisecond)}-#{rand_between(1000, 9999)}"
    expires_at = now + task_limit(type)

    # 落地所有 NPC（LPC NPC_D->place_npc(npc, 0, {place}））
    npcs = spawn_all_npcs(npcs_specs, task_id)

    case npcs do
      {:error, reason} ->
        # 回滾：銷毀已落地的 NPC
        Enum.each(Map.values(npcs_specs), fn spec ->
          QuestTarget.unregister(spec.id)
        end)

        {:error, reason}

      {:ok, npcs_map} ->
        task = %{
          id: task_id,
          type: type,
          stage: :ready,
          npcs: npcs_map,
          player_id: player_id,
          quester_id: player_id,
          created_at: now,
          expires_at: expires_at,
          rewards: task_rewards(type, level),
          places: places,
          cancelled?: false
        }

        {:ok, _pid} =
          GenServer.start_link(__MODULE__, task,
            name: {:via, Registry, {OpenQuestRegistry, task_id}}
          )

        {:ok, task}
    end
  end

  @doc "查詢任務狀態（{:ok, task} 或 {:error, :not_found}）"
  def get(task_id) when is_binary(task_id) do
    GenServer.call({:via, Registry, {OpenQuestRegistry, task_id}}, :get)
  rescue
    _ -> {:error, :not_found}
  end

  @doc "NPC 死亡回調（由 CombatEvent 觸發）。返回 {:ok, new_stage} 或 {:error, :unknown_npc}"
  def npc_killed(task_id, npc_id) when is_binary(task_id) and is_binary(npc_id) do
    GenServer.call({:via, Registry, {OpenQuestRegistry, task_id}}, {:npc_killed, npc_id})
  rescue
    _ -> {:error, :not_found}
  end

  @doc "取消任務並銷毀所有 NPC（LPC cancel_quest）"
  def cancel(task_id) when is_binary(task_id) do
    GenServer.cast({:via, Registry, {OpenQuestRegistry, task_id}}, :cancel_task)
  rescue
    _ -> :ok
  end

  # ---- GenServer 回調 ----

  @impl true
  def init(task) do
    # 啟動超時定時器（任務過期後自動取消）
    schedule_timeout(task.expires_at - :os.system_time(:second), self())
    {:ok, task}
  end

  @impl true
  def handle_call(:get, _from, task) do
    {:reply, {:ok, task}, task}
  end

  @impl true
  def handle_call({:npc_killed, npc_id}, _from, task) do
    case handle_npc_death(task, npc_id) do
      {:ok, new_task} ->
        {:reply, {:ok, new_task.stage}, new_task}

      {:error, reason} ->
        {:reply, {:error, reason}, task}
    end
  end

  @impl true
  def handle_cast(:cancel_task, task) do
    new_task = cancel_task(task)
    {:noreply, new_task}
  end

  @impl true
  def handle_info(:timeout, task) do
    new_task = expire_task(task)
    {:noreply, new_task}
  end

  # ---- 內部：NPC 死亡與階段推進 ----

  defp handle_npc_death(task, npc_id) do
    npcs = task.npcs

    # npcs map 是按 stage（:npc1/:npc2/:npc3）為 key 索引，
    # 故需遍歷找到 id 匹配的 NPC，再確認其 stage。
    entry =
      Enum.find_value(npcs, fn {_stage, npc} ->
        if npc.id == npc_id, do: npc, else: nil
      end)

    cond do
      entry == nil ->
        {:error, :unknown_npc}

      not entry.alive ->
        {:error, :already_dead}

      true ->
        npc = entry

        stage_key =
          Enum.find_value(npcs, fn {stage, n} ->
            if n.id == npc_id, do: stage, else: nil
          end)

        npcs2 =
          case stage_key do
            nil -> npcs
            sk -> Map.put(npcs, sk, %{npc | alive: false})
          end

        QuestTarget.unregister(npc_id)

        result =
          case task.type do
            :capture ->
              handle_capture_death(task, npcs2, npc_id)

            :shen ->
              {:ok, %{task | stage: :completed, npcs: npcs2}}

            :judge ->
              handle_judge_death(task, npcs2, npc_id)

            :trace ->
              {:ok, %{task | stage: :completed, npcs: npcs2}}
          end

        result
    end
  end

  defp handle_capture_death(task, npcs, npc_id) do
    dead_stage =
      Enum.find_value(npcs, fn {stage, npc} ->
        if npc.id == npc_id, do: stage, else: nil
      end)

    case dead_stage do
      :npc1 ->
        # NPC1 死亡 → 進入 stage_2，揭示 NPC2 位置線索
        {:ok, %{task | stage: :stage_2, npcs: npcs}}

      :npc2 ->
        # NPC2 死亡 → 進入 stage_3，揭示 NPC3 位置線索
        {:ok, %{task | stage: :stage_3, npcs: npcs}}

      :npc3 ->
        # NPC3 死亡 → 任務完成
        {:ok, %{task | stage: :completed, npcs: npcs}}

      _ ->
        {:ok, task}
    end
  end

  defp handle_judge_death(task, npcs, npc_id) do
    dead_stage =
      Enum.find_value(npcs, fn {stage, npc} ->
        if npc.id == npc_id, do: stage, else: nil
      end)

    case dead_stage do
      :npc1 ->
        # NPC1 死亡 → 進入 stage_2（可交付給 NPC2）
        {:ok, %{task | stage: :stage_2, npcs: npcs}}

      :npc2 ->
        # NPC2 死亡 → 任務失敗（取消）
        {:ok, %{task | stage: :cancelled, npcs: npcs}}

      _ ->
        {:ok, task}
    end
  end

  # ---- 內部：任務取消與過期 ----

  defp cancel_task(task) do
    # 銷毀所有 NPC（LPC destruct(NPC1/NPC2/NPC3））
    Enum.each(Map.values(task.npcs), fn npc ->
      QuestTarget.unregister(npc.id)
      # NPC 進程銷毀由 SpawnController / 房間退出處理；這裡只清索引與標記
    end)

    %{task | stage: :cancelled, cancelled?: true}
  end

  defp expire_task(task) do
    # 超時取消（LPC live_time 到期）
    %{task | stage: :expired, cancelled?: true}
  end

  defp schedule_timeout(seconds, pid) when is_integer(seconds) and seconds > 0 do
    # 使用 Scheduler 單次定時（避開 schedule_recurring 的已知 bug）
    Kantele.Scheduler.schedule_once(seconds * 1000, fn -> send(pid, :timeout) end)
    :ok
  end

  defp schedule_timeout(_seconds, _pid), do: :ok

  # ---- 內部：NPC 規格生成與落地 ----

  defp select_places(:capture, _rng, places) when is_list(places) and length(places) == 3,
    do: %{
      place1: Enum.at(places, 0),
      place2: Enum.at(places, 1),
      place3: Enum.at(places, 2)
    }

  defp select_places(:capture, rng, _places) do
    # 捕殺任務不限經驗門檻，使用全部地點
    allowed = QuestTargetNPC.allowed_places(0)

    [place1, place2, place3] =
      Enum.map(1..3, fn _ ->
        case QuestTargetNPC.place_npc(allowed_places: allowed, rng: rng) do
          {:ok, %{place: p}} -> p
          :error -> "西域"
        end
      end)

    %{place1: place1, place2: place2, place3: place3}
  end

  defp select_places(:judge, _rng, places) when is_list(places) and length(places) == 2,
    do: %{place1: Enum.at(places, 0), place2: Enum.at(places, 1)}

  defp select_places(:judge, rng, _places) do
    allowed = QuestTargetNPC.allowed_places(0)

    [place1, place2] =
      Enum.map(1..2, fn _ ->
        case QuestTargetNPC.place_npc(allowed_places: allowed, rng: rng) do
          {:ok, %{place: p}} -> p
          :error -> "西域"
        end
      end)

    %{place1: place1, place2: place2}
  end

  defp select_places(:trace, _rng, places) when is_list(places) and length(places) == 2,
    do: %{place1: Enum.at(places, 0), place2: Enum.at(places, 1)}

  defp select_places(:trace, rng, _places) do
    allowed = QuestTargetNPC.allowed_places(0)

    [place1, place2] =
      Enum.map(1..2, fn _ ->
        case QuestTargetNPC.place_npc(allowed_places: allowed, rng: rng) do
          {:ok, %{place: p}} -> p
          :error -> "西域"
        end
      end)

    %{place1: place1, place2: place2}
  end

  defp select_places(:shen, _rng, places) when is_list(places) and length(places) >= 1,
    do: %{place1: Enum.at(places, 0)}

  defp select_places(:shen, rng, _places) do
    allowed = QuestTargetNPC.allowed_places(0)

    case QuestTargetNPC.place_npc(allowed_places: allowed, rng: rng) do
      {:ok, %{place: p}} -> %{place1: p}
      :error -> %{place1: "西域"}
    end
  end

  @doc false
  def build_npc_specs(:capture, places, player_id, level, combat_exp, rng, now) do
    # NPC1、NPC2、NPC3 各自生成規格（LPC new(Class/"generate"/capturenpc1/2/3））
    specs = [
      %{stage: :npc1, place: places.place1, suffix: "1"},
      %{stage: :npc2, place: places.place2, suffix: "2"},
      %{stage: :npc3, place: places.place3, suffix: "3"}
    ]

    Enum.map(specs, fn spec ->
      place = spec.place
      {_ok, placement} = QuestTargetNPC.place_npc(allowed_places: [place], rng: rng)

      npc_spec =
        QuestTargetNPC.build_spec(
          placement: %{place: place, room_id: placement.room_id},
          quester: player_id,
          level: level,
          combat_exp: combat_exp,
          shen_align: :neutral,
          rng: rng,
          now: now
        )

      {spec.stage, Map.put(npc_spec, :quest_stage, spec.stage)}
    end)
    |> Map.new()
  end

  @doc false
  def build_npc_specs(:judge, places, player_id, level, combat_exp, rng, now) do
    specs = [
      %{stage: :npc1, place: places.place1, suffix: "1"},
      %{stage: :npc2, place: places.place2, suffix: "2"}
    ]

    Enum.map(specs, fn spec ->
      place = spec.place
      {_ok, placement} = QuestTargetNPC.place_npc(allowed_places: [place], rng: rng)

      npc_spec =
        QuestTargetNPC.build_spec(
          placement: %{place: place, room_id: placement.room_id},
          quester: player_id,
          level: level,
          combat_exp: combat_exp,
          shen_align: :neutral,
          rng: rng,
          now: now
        )

      {spec.stage, Map.put(npc_spec, :quest_stage, spec.stage)}
    end)
    |> Map.new()
  end

  @doc false
  def build_npc_specs(:trace, places, player_id, level, combat_exp, rng, now) do
    # trace：NPC1（被尋找者）+ NPC2（尋找者，願意跟隨玩家）
    specs = [
      %{stage: :npc1, place: places.place1, suffix: "1"},
      %{stage: :npc2, place: places.place2, suffix: "2"}
    ]

    Enum.map(specs, fn spec ->
      place = spec.place
      {_ok, placement} = QuestTargetNPC.place_npc(allowed_places: [place], rng: rng)

      npc_spec =
        QuestTargetNPC.build_spec(
          placement: %{place: place, room_id: placement.room_id},
          quester: player_id,
          level: level,
          combat_exp: combat_exp,
          shen_align: :neutral,
          rng: rng,
          name_rng: rng,
          now: now
        )

      {spec.stage, Map.put(npc_spec, :quest_stage, spec.stage)}
    end)
    |> Map.new()
  end

  @doc false
  def build_npc_specs(:shen, places, player_id, level, combat_exp, rng, now) do
    # shen：單一 NPC（飛贼/反贼）
    specs = [%{stage: :npc1, place: places.place1, suffix: "1"}]

    Enum.map(specs, fn spec ->
      place = spec.place
      {_ok, placement} = QuestTargetNPC.place_npc(allowed_places: [place], rng: rng)

      shen_align = if rng.(2) == 1, do: :bad, else: :good

      npc_spec =
        QuestTargetNPC.build_spec(
          placement: %{place: place, room_id: placement.room_id},
          quester: player_id,
          level: level,
          combat_exp: combat_exp,
          shen_align: shen_align,
          rng: rng,
          now: now
        )

      {:npc1, Map.put(npc_spec, :quest_stage, :npc1)}
    end)
    |> Map.new()
  end

  defp spawn_all_npcs(npcs_specs, task_id) do
    # 逐個 spawn NPC，失敗則回滾已 spawn 的
    spawn_one(Map.to_list(npcs_specs), %{}, task_id)
  end

  defp spawn_one([], acc, _task_id), do: {:ok, acc}

  defp spawn_one([{stage, spec} | rest], acc, task_id) do
    case QuestTargetNPC.spawn(
           placement: %{place: spec.place, room_id: spec.room_id},
           quester: spec.quester,
           quest_ob: task_id,
           level: spec.level,
           combat_exp: spec.combat_exp,
           shen_align: spec.shen_align,
           rng: &:rand.uniform/1,
           name_rng: &:rand.uniform/1,
           now: spec.born_time
         ) do
      {:ok, spawned_spec} ->
        # NPC 已落地並註冊到 QuestTarget；記錄其 id 與房間
        npcs =
          Map.put(
            acc,
            stage,
            Map.merge(spec, %{id: spawned_spec.id, room_id: spawned_spec.room_id, alive: true})
          )

        spawn_one(rest, npcs, task_id)

      {:error, _reason} ->
        {:error, :spawn_failed}
    end
  end

  @doc false
  def task_limit(:capture), do: @default_limit_capture
  @doc false
  def task_limit(:shen), do: @default_limit_shen
  @doc false
  def task_limit(:judge), do: @default_limit_judge
  @doc false
  def task_limit(:trace), do: @default_limit_trace

  @doc false
  def task_rewards(:capture, level),
    do: %{
      exp: 250 * level,
      potential: 100 * level,
      score: 40 * level,
      weiwang: 10 * level,
      coins: 200 * level
    }

  @doc false
  def task_rewards(:shen, level),
    do: %{
      exp: 400 * level,
      potential: 150 * level,
      score: 60 * level,
      weiwang: 15 * level,
      coins: 250 * level
    }

  @doc false
  def task_rewards(:judge, level),
    do: %{
      exp: 180 * level,
      potential: 80 * level,
      score: 30 * level,
      weiwang: 5 * level,
      coins: 120 * level
    }

  @doc false
  def task_rewards(:trace, level),
    do: %{
      exp: 200 * level,
      potential: 90 * level,
      score: 35 * level,
      weiwang: 6 * level,
      coins: 150 * level
    }

  defp rand_between(min, max) when is_integer(min) and is_integer(max) and min <= max do
    min + :rand.uniform(max - min + 1) - 1
  end
end
