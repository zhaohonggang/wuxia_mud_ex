defmodule Kantele.World.LandscapeEventDaemon do
  @moduledoc """
  LPC `adm/daemons/eventd.c` 的 EX 对应实现。

  - 启动时延迟 15 秒收集五个景观事件（与 LPC `call_out_walltime(..., 15)` 一致）；
  - 链式 tick 每 60 秒比较一次游戏时钟键（LPC `set_heart_beat(60)`）；
  - 到期项**先从登记表删除再触发**，避免重入重复触发；
  - 触发结果由 `Kantele.World.LandscapeEvent` 纯函数给出，副作用（频道/角色事件）
    统一由本模块执行并捕获异常记日志，对应 LPC `catch(event->trigger_event())`。

  测试/运维可通过 opts 注入 `now` / `rng` / `find_targets` / `dispatch` /
  `announce` / `room_loaded?` / `collect_delay_ms` / `cycle_ms`，避免依赖真实时钟与在线玩家。
  """

  use GenServer

  require Logger

  alias Kalevala.Event
  alias Kantele.Character.Carry
  alias Kantele.Character.Presence
  alias Kantele.Communication
  alias Kantele.Scheduler
  alias Kantele.World.GameTime
  alias Kantele.World.LandscapeEvent

  @default_cycle_ms 60_000
  @default_collect_delay_ms 15_000

  defstruct [
    :cycle_ms,
    :collect_delay_ms,
    :now,
    :rng,
    :find_targets,
    :dispatch,
    :announce,
    :room_loaded,
    events: %{}
  ]

  @doc false
  def child_spec(opts) do
    %{id: __MODULE__, start: {__MODULE__, :start_link, [opts]}}
  end

  def start_link(opts) do
    case opts[:name] do
      :anonymous ->
        GenServer.start_link(__MODULE__, opts, [])

      _ ->
        GenServer.start_link(__MODULE__, opts, name: opts[:name] || __MODULE__)
    end
  end

  @doc "立即推进一档心跳（test/运维用）"
  def tick(server \\ __MODULE__), do: GenServer.call(server, :tick)

  @doc "立即收集全部事件（test/运维用；正常启动由 15 秒延迟消息触发）"
  def collect(server \\ __MODULE__), do: GenServer.call(server, :collect)

  @doc "当前待触发事件表（对应 LPC `query_event_list()`）"
  def query_event_list(server \\ __MODULE__), do: GenServer.call(server, :query_event_list)

  @impl true
  def init(opts) do
    case opts[:seed] do
      seed when is_integer(seed) -> :rand.seed(:exsss, {seed, 0, 0})
      _ -> :ok
    end

    state = %__MODULE__{
      cycle_ms: Keyword.get(opts, :cycle_ms, @default_cycle_ms),
      collect_delay_ms: Keyword.get(opts, :collect_delay_ms, @default_collect_delay_ms),
      now: Keyword.get(opts, :now, &GameTime.game_localtime/0),
      rng: Keyword.get(opts, :rng, &LandscapeEvent.default_rng/1),
      find_targets: Keyword.get(opts, :find_targets, &default_find_targets/1),
      dispatch: Keyword.get(opts, :dispatch, &default_dispatch/2),
      announce: Keyword.get(opts, :announce, &default_announce/2),
      room_loaded: Keyword.get(opts, :room_loaded?, &default_room_loaded?/1)
    }

    Process.send_after(self(), :collect_all_event, state.collect_delay_ms)
    {:ok, schedule_tick(state, self())}
  end

  @impl true
  def handle_call(:tick, _from, state) do
    {:reply, :ok, schedule_tick(maybe_trigger(state), self())}
  end

  def handle_call(:collect, _from, state) do
    {:reply, :ok, %{state | events: collect_events(state)}}
  end

  def handle_call(:query_event_list, _from, state) do
    {:reply, state.events, state}
  end

  @impl true
  def handle_info(:collect_all_event, state) do
    {:noreply, %{state | events: collect_events(state)}}
  end

  def handle_info(:tick, state) do
    {:noreply, schedule_tick(maybe_trigger(state), self())}
  end

  # ---------- 登记与触发 ----------

  defp collect_events(state) do
    now = LandscapeEvent.to_lpc_localtime(state.now.())

    Enum.reduce(LandscapeEvent.event_names(), %{}, fn name, acc ->
      Map.put(acc, name, LandscapeEvent.create_event(name, now))
    end)
  end

  defp maybe_trigger(state) do
    now_ex = state.now.()
    now = LandscapeEvent.to_lpc_localtime(now_ex)
    tnow = LandscapeEvent.current_time_key(now)

    due =
      Enum.filter(state.events, fn {_name, schedule} ->
        tnow >= LandscapeEvent.time_key(schedule.at)
      end)

    events = Map.drop(state.events, Enum.map(due, fn {name, _schedule} -> name end))

    new_events =
      Enum.reduce(due, events, fn {name, schedule}, acc ->
        # LPC：先 map_delete 再 catch(trigger_event)，这里已先 Map.drop。
        result = safe_trigger(state, name, schedule, now, now_ex)
        Map.put(acc, name, result.next)
      end)

    %{state | events: new_events}
  end

  defp safe_trigger(state, name, schedule, now, now_ex) do
    room_id = LandscapeEvent.room_id(name)

    targets =
      if state.room_loaded.(room_id) do
        state.find_targets.(room_id)
      else
        []
      end

    result =
      LandscapeEvent.trigger(name, schedule.para, now,
        targets: targets,
        rng: state.rng
      )

    Enum.each(result.actions, &execute_action(state, &1, now_ex))
    result
  rescue
    error ->
      Logger.error(
        "景观事件 #{name} 触发失败：#{Exception.message(error)} now=#{inspect(now_ex)}"
      )

      %{actions: [], next: LandscapeEvent.next_schedule(name, schedule.para, now)}
  catch
    kind, reason ->
      Logger.error("景观事件 #{name} 触发异常：#{inspect({kind, reason})}")
      %{actions: [], next: LandscapeEvent.next_schedule(name, schedule.para, now)}
  end

  defp execute_action(state, {:channel, channel, text}, _now_ex) do
    safe_apply(state.announce, [channel, text], "频道 #{channel} 广播失败")
  end

  defp execute_action(state, {:player, target, payload}, _now_ex) do
    safe_apply(state.dispatch, [target, payload], "角色事件投递失败")
  end

  defp execute_action(_state, unknown, _now_ex) do
    Logger.warning("景观事件未知 action：#{inspect(unknown)}")
    :ok
  end

  defp safe_apply(fun, args, label) do
    apply(fun, args)
  rescue
    error ->
      Logger.error("#{label}：#{Exception.message(error)}")
      :error
  catch
    kind, reason ->
      Logger.error("#{label}：#{inspect({kind, reason})}")
      :error
  end

  # ---------- 默认 IO 端口 ----------

  defp default_find_targets(room_id) when is_binary(room_id) do
    Presence.characters()
    |> Enum.filter(fn character ->
      player?(character) and Map.get(character, :room_id) == room_id and
        Carry.living?(character)
    end)
  rescue
    _ -> []
  end

  defp default_find_targets(_), do: []

  defp default_room_loaded?(room_id) when is_binary(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      nil -> false
      _pid -> true
    end
  end

  defp default_room_loaded?(_), do: false

  defp default_dispatch(%{pid: pid} = _target, payload) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "character/landscape_reward",
      data: payload
    })

    :ok
  end

  defp default_dispatch(_target, _payload), do: :offline

  defp default_announce(channel, text) when is_binary(channel) and is_binary(text),
    do: Communication.announce(channel, text)

  defp default_announce(_channel, _text), do: :ok

  defp player?(character) do
    case Map.get(character, :id) do
      id when is_binary(id) -> String.starts_with?(id, "player:")
      _ -> false
    end
  end

  defp schedule_tick(state, pid) do
    Scheduler.schedule_once(state.cycle_ms, fn -> send(pid, :tick) end)
    state
  end
end
