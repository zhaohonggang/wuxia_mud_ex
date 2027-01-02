defmodule Kantele.World.Invasion do
  @moduledoc """
  Q4 入侵守护进程：周期刷新 24 只外族 NPC（3 国族 × 5 级），全服广播，
  击杀奖励 exp/potential/体会/威望/阅历，全歼触发大奖，闲置自毁。
  """

  use GenServer

  require Logger

  alias Kantele.World.Invasion.Behaviour
  alias Kantele.Communication
  alias Kantele.World.ZoneCache
  alias Kantele.World.Story.Gift

  # 10 min after boot
  @default_start_delay 600_000
  # 1 hour between waves
  @default_wave_interval 3_600_000
  @total_invaders 24
  # 10 min idle → despawn
  @idle_timeout 600_000

  # LPC level distribution: 1×L5, 2×L4, 3×L3, 6×L2, 12×L1
  @level_distribution [
    {5, 1},
    {4, 2},
    {3, 3},
    {2, 6},
    {1, 12}
  ]

  @nation_weights [japanese: 1, english: 1, european: 1]

  # LPC invasiond.c:111-129 的 rank（cmds/std/invasion.c 展示的 title 后缀）。
  @lpc_ranks %{
    1 => "小喽啰",
    2 => "小头目",
    3 => "大头目",
    4 => "高级将领",
    5 => "最高统帅"
  }

  @impl Behaviour
  def prompt(), do: "{color foreground=\"magenta\"}【 入  侵 】{/color}"

  @impl Behaviour
  def init_state() do
    %{
      wave_number: 0,
      wave_pid: nil,
      # LPC invasiond.c:25 `set("record/born_time", time())`：每波统一置一次，
      # 本波所有入侵者共享（对齐 yuqian1/kangxi ask_reward 的 born_time 门）。
      born_time: nil,
      # number => %{pid, room_id, level, nation, born_time, alive: true}
      invaders: %{},
      total_killed: 0,
      all_killed: false,
      timer_ref: nil,
      wave_active: false
    }
  end

  @impl Behaviour
  def start_wave(state, opts \\ []) do
    if state.wave_active do
      {:error, :wave_already_active}
    else
      state =
        state
        |> Map.put(:wave_active, true)
        |> Map.put(:total_killed, 0)
        |> Map.put(:all_killed, false)
        |> Map.put(:invaders, %{})
        # LPC invasiond.c:25：每波开始统一置 born_time，非每个 NPC 各自取值。
        |> Map.put(:born_time, System.system_time(:second))
        |> Map.update(:wave_number, 0, &(&1 + 1))

      {:ok, spawn_invaders(state, opts)}
    end
  end

  @impl Behaviour
  def stop_wave(state) do
    # 杀掉本波所有还活着的 NPC
    Enum.each(state.invaders, fn {_num, %{pid: pid, alive: true}} ->
      if Process.alive?(pid), do: Process.exit(pid, :shutdown)
    end)

    cancel_timers(state)
    {:ok, %{state | wave_active: false, invaders: %{}, timer_ref: nil}}
  end

  @impl Behaviour
  def status(state) do
    %{
      wave_number: state.wave_number,
      wave_active: state.wave_active,
      invaders_alive: Enum.count(state.invaders, fn {_, v} -> v.alive end),
      total_killed: state.total_killed,
      all_killed: state.all_killed,
      born_time: Map.get(state, :born_time)
    }
  end

  @doc """
  公开查询：入侵守护进程当前波次 record（对应 LPC `INVASIOND->query("record")`）。

  供 `ask_reward` 问询 handler 判定门序：
  - `exists`：LPC `find_object(INVASIOND) && INVASIOND->query("record")`；
    流程未启动过波次时为 false。
  - `all_killed`：LPC `record/all_killed`。
  - `born_time`：LPC `record/born_time`，与玩家 `waidi/born_time` 比对。

  守护进程未运行时安全返回 `exists: false` 全否记录，不崩溃调用方。
  """
  def record(server \\ __MODULE__) do
    GenServer.call(server, :record)
  rescue
    _e -> empty_record()
  catch
    :exit, _reason -> empty_record()
  end

  defp empty_record do
    %{
      exists: false,
      wave_number: 0,
      wave_active: false,
      born_time: nil,
      total_killed: 0,
      all_killed: false,
      # cmds/std/invasion.c 逐行展示 record/<n>/*；无波次时为空表。
      entries: []
    }
  end

  # ---- GenServer callbacks ----

  def child_spec(opts) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [opts]},
      type: :worker,
      restart: :permanent,
      shutdown: 5000
    }
  end

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: opts[:name] || __MODULE__)
  end

  @impl true
  def init(opts) do
    state =
      init_state()
      |> Map.put(:start_delay, Keyword.get(opts, :start_delay, @default_start_delay))
      |> Map.put(:wave_interval, Keyword.get(opts, :wave_interval, @default_wave_interval))

    # 开机延迟后首波
    schedule_next_wave(state)
    {:ok, state}
  end

  @impl true
  def handle_info(:wave_tick, state) do
    # 周期触发：若上一波已结束（all_killed 或强制收摊），启动新波
    if state.wave_active && !state.all_killed do
      # 上一波进行中，等待下次 tick
      schedule_next_wave(state)
      {:noreply, state}
    else
      # 上一波已结束或从未启动，启动新波
      case start_wave(state) do
        {:ok, new_state} ->
          # 通知延迟到最后一个 NPC spawn 后发送（见 handle_info {:spawn_one_invader}）
          schedule_next_wave(new_state)
          {:noreply, new_state}

        {:error, _} ->
          schedule_next_wave(state)
          {:noreply, state}
      end
    end
  end

  @impl true
  def handle_info({:npc_idle, number}, state) do
    # 兼容通过 send/2 直接投递的 {:npc_idle, number} 消息（而非 GenServer.cast）
    handle_cast({:npc_idle, number}, state)
  end

  @impl true
  def handle_info({:spawn_one_invader, {level, nation, number, room_id}}, state) do
    invader =
      Kantele.World.Invasion.NPC.build_invader(
        nation,
        level,
        number,
        room_id,
        Map.get(state, :born_time)
      )

    config = [
      supervisor_name: Kalevala.World.CharacterSupervisor.global_name(invader.meta.zone_id),
      communication_module: Kantele.Communication,
      initial_controller: Kantele.Character.SpawnController,
      quit_view: {Kantele.Character.QuitView, "disconnected"}
    ]

    case Kalevala.World.start_character(invader, config) do
      {:ok, pid} ->
        invader_info = %{
          pid: pid,
          room_id: room_id,
          level: level,
          nation: nation,
          # LPC invasiond.c:84：所有 invader 共享 record/born_time（波次级），
          # 而非各自 spawn 时刻；ask_reward 门据此比对玩家 waidi/born_time。
          born_time: Map.get(state, :born_time) || System.system_time(:second),
          alive: true,
          name: invader.name,
          # LPC invasiond.c:161-165 写入 record/<n>/title（含 HIY 颜色）。
          title: lpc_title(level),
          # LPC invader.c:169 在死亡时写 record/<n>/killer。
          killer: nil
        }

        new_state = %{state | invaders: Map.put(state.invaders, number, invader_info)}

        # 最后一个启动后发送广播与闲置定时器
        if Map.size(new_state.invaders) == @total_invaders do
          announce(
            "{color foreground=\"magenta\"}【 入  侵 】{/color} 第 #{new_state.wave_number} 波外族入侵开始！24 名入侵者已散落各地。\n"
          )

          # 闲置定时器发给自己（Invasion 进程），到时检查并清理
          Enum.each(new_state.invaders, fn {n, %{alive: true}} ->
            Process.send_after(self(), {:npc_idle, n}, @idle_timeout)
          end)
        end

        {:noreply, new_state}

      {:error, reason} ->
        Logger.warn(
          "invasion spawn invader #{number} (#{nation} L#{level}) failed - #{inspect(reason)}"
        )

        {:noreply, state}
    end
  end

  # NPC 死亡回调（由 CombatEvent.die 通过 on_died/2 触发）
  def on_died(server \\ __MODULE__, number, killer) do
    GenServer.cast(server, {:npc_died, number, killer})
  end

  # NPC 闲置自毁回调（由 NPC 进程内 Process.send_after 触发）
  def on_idle(server \\ __MODULE__, number) do
    GenServer.cast(server, {:npc_idle, number})
  end

  @impl true
  def handle_cast({:npc_died, number, killer}, state) do
    invader = Map.get(state.invaders, number)

    cond do
      invader && invader.alive ->
        # LPC invader.c:168-170：exist=0 且记录 `"<name>(<id>)"` 杀敌英雄。
        new_invader = %{invader | alive: false, killer: killer_record(killer)}

        new_state = %{
          state
          | invaders: Map.put(state.invaders, number, new_invader),
            total_killed: state.total_killed + 1
        }

        # 击杀奖励（按级 + 强者减奖）在 CombatEvent.die 里已给 exp/potential/威望/阅历
        # 这里只做广播与全歼判定
        killer_name = killer_name(killer)
        nation_title = invader_nation_title(invader.nation, invader.level)

        announce(
          "{color foreground=\"magenta\"}【 入  侵 】{/color} #{killer_name} 在 #{invader.room_id} 击杀了 #{nation_title}#{invader.name}！\n"
        )

        # 单击杀奖励：额外掉落玄铁令（已在 NPC loot 里），击杀者自动拾取
        # 记录击杀者用于全歼大奖发放
        killer_info = %{id: killer.id, name: killer.name, pid: killer.pid}
        new_state = put_in(new_state, [:last_killer], killer_info)

        if new_state.total_killed >= @total_invaders do
          final_state = %{new_state | all_killed: true, wave_active: false}

          # 全歼大奖：在最后击杀房间掉落入侵徽记
          drop_invasion_badge(invader.room_id, killer_info)

          announce(
            "{color foreground=\"magenta\"}【 入  侵 】{/color} 本波入侵者已被全歼！#{killer_name} 获得「入侵徽记」一枚！\n"
          )

          {:noreply, final_state}
        else
          {:noreply, new_state}
        end

      invader && !invader.alive ->
        # 重复死亡忽略
        {:noreply, state}

      true ->
        # 非本波 NPC（旧波次残留），记日志不广播
        Logger.debug("invasion: unknown/already-dead invader #{number}")
        {:noreply, state}
    end
  end

  @impl true
  def handle_cast({:npc_idle, number}, state) do
    handle_npc_idle(number, state)
  end

  @impl true
  def handle_call(:status, _from, state) do
    {:reply, status(state), state}
  end

  @impl true
  def handle_call(:record, _from, state) do
    record = %{
      exists: not is_nil(Map.get(state, :born_time)),
      wave_number: state.wave_number,
      wave_active: state.wave_active,
      born_time: Map.get(state, :born_time),
      total_killed: state.total_killed,
      all_killed: state.all_killed,
      # cmds/std/invasion.c:26-52 的 24 行明细（LPC record/<n>/*）。
      entries: record_entries(state)
    }

    {:reply, record, state}
  end

  def handle_call(:start_wave, _from, state) do
    # 原实现只把 start_wave 结果回给调用方，却没写回 GenServer state，
    # 导致 record/status 查询永远看到初始态（A-5-c C1 暴露）。这里回填新状态。
    case start_wave(state) do
      {:ok, new_state} -> {:reply, {:ok, new_state}, new_state}
      {:error, reason} -> {:reply, {:error, reason}, state}
    end
  end

  def handle_call(:stop_wave, _from, state) do
    case stop_wave(state) do
      {:ok, new_state} -> {:reply, {:ok, new_state}, new_state}
      {:error, reason} -> {:reply, {:error, reason}, state}
    end
  end

  # ---- 私有 ----

  defp handle_npc_idle(number, state) do
    invader = Map.get(state.invaders, number)

    cond do
      invader && invader.alive ->
        if Process.alive?(invader.pid) do
          # 简单策略：10 分钟无击杀记录则撤退（避免远程查询战斗状态的复杂性）
          # 实际游戏中可由 NPC 进程自检 combat.enemies/busy 后自毁
          new_invader = %{invader | alive: false}
          new_state = %{state | invaders: Map.put(state.invaders, number, new_invader)}
          Process.exit(invader.pid, :shutdown)

          announce(
            "{color foreground=\"magenta\"}【 入  侵 】{/color} #{invader_nation_title(invader.nation, invader.level)}#{invader.name} 久候不遇，悻悻撤退了。\n"
          )

          {:noreply, new_state}
        else
          new_invader = %{invader | alive: false}
          new_state = %{state | invaders: Map.put(state.invaders, number, new_invader)}
          {:noreply, new_state}
        end

      true ->
        {:noreply, state}
    end
  end

  defp schedule_next_wave(state) do
    # 取消旧 timer
    if ref = state.timer_ref, do: :erlang.cancel_timer(ref)

    interval = Map.get(state, :wave_interval, @default_wave_interval)
    ref = :timer.send_interval(interval, :wave_tick)

    # 不把 ref 存回 state（GenServer 状态不跨进程），下次 tick 里再存
    # 这里只保证定时器存在；state.timer_ref 仅作 cancel 用，若 restart 会丢，可接受
    %{state | timer_ref: ref}
  end

  defp cancel_timers(state) do
    if ref = state.timer_ref do
      :erlang.cancel_timer(ref)
    end

    state
  end

  defp spawn_invaders(state, _opts) do
    # 每波动态抽取房间池（liuxi 区非 no_fight 房间）
    room_ids = pick_spawn_rooms()

    # 生成 24 个 {level, nation, number} 元组
    entries = build_invader_entries()

    # 为了避免瞬间并发压力，分批 50ms 启动
    Enum.each(entries, fn {level, nation, number} ->
      room_id = Enum.random(room_ids)

      Process.send_after(
        self(),
        {:spawn_one_invader, {level, nation, number, room_id}},
        50 * number
      )
    end)

    state
  end

  defp then_announce_spawned(state) do
    state
  end

  defp pick_spawn_rooms() do
    # ZoneCache.get/1 返回 {:ok, zone} | {:error, :not_found}（见 world.ex 等调用点）。
    # 原实现对裸 nil/%Zone{} 做匹配，两种返回值都不命中 → CaseClauseError，
    # 会让 start_wave 崩溃（A-5-c C1 暴露）。这里补齐元组分支与兜底。
    rooms =
      case ZoneCache.get("liuxi") do
        {:ok, %Kantele.World.Zone{rooms: rooms}} ->
          rooms
          |> Enum.filter(fn room ->
            room.flags && not Enum.member?(room.flags, "no_fight")
          end)
          |> Enum.map(& &1.id)

        _ ->
          []
      end

    if Enum.empty?(rooms), do: ["liuxi:guangchang"], else: rooms
  end

  defp build_invader_entries() do
    # 生成 24 个 {level, nation, number}（number 1..24）
    nations = [:japanese, :english, :european]

    @level_distribution
    |> Enum.flat_map(fn {level, count} ->
      Enum.map(1..count, fn _ -> {level, Enum.random(nations)} end)
    end)
    |> Enum.shuffle()
    |> Enum.with_index(1)
    |> Enum.map(fn {{level, nation}, number} -> {level, nation, number} end)
  end

  # 全歼大奖：在击杀房间掉落入侵徽记
  defp drop_invasion_badge(room_id, _killer_info) do
    case Kantele.World.Story.Gift.drop_to_room(
           room_id,
           "liuxi:misc/invasion-badge",
           "一枚入侵徽记落在地上，泛着寒光。\n"
         ) do
      :ok -> :ok
      {:error, _reason, _player} -> :ok
    end
  rescue
    e -> Logger.warn("invasion badge drop failed - #{Exception.message(e)}")
  end

  defp announce(text) do
    Communication.announce("waidi", text)
  rescue
    e -> Logger.warn("invasion announce failed - #{Exception.message(e)}")
  catch
    :exit, reason -> Logger.warn("invasion announce failed - #{inspect(reason)}")
  end

  # LPC cmds/std/invasion.c 编号恒为 1..24；EX 内部 invaders 键沿用 1..24。
  defp record_entries(state) do
    Enum.map(1..@total_invaders, fn number ->
      case Map.get(state.invaders, number) do
        nil ->
          %{number: number, title: "", name: "", exist: false, killer: nil}

        invader ->
          %{
            number: number,
            title: Map.get(invader, :title) || lpc_title(Map.get(invader, :level)),
            name: Map.get(invader, :name) || "",
            exist: !!Map.get(invader, :alive),
            killer: Map.get(invader, :killer)
          }
      end
    end)
  end

  # LPC invasiond.c:131 `HIY "异族联军" NOR + rank + NOR`。
  defp lpc_title(level) do
    rank = Map.get(@lpc_ranks, level, "")
    "{color foreground=\"yellow\"}异族联军{/color}#{rank}"
  end

  # LPC invader.c:169 `name + "(" + id + ")"`。
  defp killer_record(nil), do: nil
  defp killer_record(%{id: id, name: name}), do: "#{name}(#{id})"
  defp killer_record(name) when is_binary(name), do: name

  defp killer_name(nil), do: "无名侠士"
  defp killer_name(%{name: name}), do: name
  defp killer_name(name) when is_binary(name), do: name

  defp invader_nation_title(:japanese, _level), do: "倭寇·"
  defp invader_nation_title(:english, _level), do: "英夷·"
  defp invader_nation_title(:european, _level), do: "西洋·"
  defp invader_nation_title(nation, _level), do: "#{nation}·"
end
