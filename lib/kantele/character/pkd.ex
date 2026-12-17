defmodule Kantele.Character.Pkd do
  @moduledoc """
  屠人场 daemon（PK_D）——LPC `adm/daemons/pkd.c` 全量移植。

  ## 状态

  - `:none` —— SLEEPING（缺省）
  - `:ready` —— GET_READY（报名期）
  - `:starting` —— STARTING（正式比赛）
  - `:pking` —— 历史别名，等同 `:starting`（旧 EX API 仍可写）

  运行态放在 public ETS 表（进程内有效、不落盘，重启清空），与 LPC 的
  `nosave` 变量语义一致。GenServer 只负责 30s/1s 心跳调度。

  ## 纯状态机

  `heartbeat/3` 与 `join_competition/3` 把「状态迁移」与「副作用」分开：
  返回 `{state, effects}`，由 `tick/1` 执行 effects。测试可以注入时间、
  在线角色、广播和事件投递函数，确定性覆盖周日四场状态机。

  effects 形状：

  - `{:announce, text}` —— rumor 频道
  - `{:send, pid, topic, data}` —— 发到角色进程（由 `PkdEvent` 落地）
  - `{:tell_room, room_id, text}` —— 房间广播

  ## LPC 时间窗

  | # | 名称 | 时间 | 经验区间 |
  |---|---|---|---|
  | 0 | 屠人热身赛 | 18:00-18:10 | 100000-500000 |
  | 1 | 屠人准备赛 | 19:00-19:10 | 100000-2000000 |
  | 2 | 屠人选拔赛 | 20:00-20:10 | 100000-5000000 |
  | 3 | 屠人大赛 | 21:00-21:10 | 100000-2000000000 |

  仅周日（`real_localtime/1` weekday == 0）开赛；每场每天只触发一次。
  """

  use GenServer

  alias Kalevala.Event
  alias Kantele.Admin.Access
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Presence
  alias Kantele.Character.SpouseSadness
  alias Kantele.Communication
  alias Kantele.Scheduler
  alias Kantele.Util.ChineseNumber
  alias Kantele.World.GameTime.Calendar
  alias Kantele.World.Room

  @table :kantele_pkd

  @entry_room "pk:entry"
  @ready_room "pk:ready"
  @pk_room_prefix "pk:turen"
  @ready_time_seconds 180
  @free_join_exp 800_000
  @sleep_tick_ms 30_000
  @active_tick_ms 1_000

  @tlist [
    %{
      name: "屠人热身赛",
      from: 1800,
      to: 1810,
      exp_low: 100_000,
      exp_high: 500_000
    },
    %{
      name: "屠人准备赛",
      from: 1900,
      to: 1910,
      exp_low: 100_000,
      exp_high: 2_000_000
    },
    %{
      name: "屠人选拔赛",
      from: 2000,
      to: 2010,
      exp_low: 100_000,
      exp_high: 5_000_000
    },
    %{
      name: "屠人大赛",
      from: 2100,
      to: 2110,
      exp_low: 100_000,
      exp_high: 2_000_000_000
    }
  ]

  @default %{
    state: :none,
    competitors: %{},
    selected: 0,
    ready_time: nil,
    last_days: [0, 0, 0, 0]
  }

  # ---- 进程 ----

  @doc "启动 daemon（会随应用监督树启动；测试也可 ensure!/0 临时拉起）。"
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: opts[:name] || __MODULE__)
  end

  @doc "确保 daemon + ETS 表存在；测试可在本进程拉起临时实例。"
  def ensure! do
    case Process.whereis(__MODULE__) do
      nil ->
        _ = start_link()
        :ok

      _ ->
        :ok
    end

    if :ets.whereis(@table) == :undefined do
      try do
        :ets.new(@table, [:public, :named_table, read_concurrency: true])
        :ets.insert(@table, {@table, @default})
      rescue
        ArgumentError -> :ok
      end
    end

    :ok
  end

  @impl true
  def init(opts) do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:public, :named_table, read_concurrency: true])
    end

    :ets.insert(@table, {@table, @default})

    config = %{
      tick_enabled?: Keyword.get(opts, :tick_enabled?, true),
      deps: default_deps()
    }

    {:ok, schedule(config)}
  end

  @impl true
  def handle_info(:tick, config) do
    tick(deps: config.deps)
    {:noreply, schedule(config)}
  end

  defp schedule(%{tick_enabled?: false} = config), do: config

  defp schedule(config) do
    state = read_state()

    interval =
      if state.state in [:ready, :starting, :pking] or map_size(state.competitors) > 0 do
        @active_tick_ms
      else
        @sleep_tick_ms
      end

    Scheduler.schedule_once(interval, fn -> send(__MODULE__, :tick) end)
    config
  end

  # ---- 既有公共 API（保持兼容）----

  @doc "赛事是否处于报名期（GET_READY）。"
  def is_ready(), do: read_state().state == :ready

  @doc "比赛是否正在进行（STARTING，含历史别名 :pking）。"
  def is_pking(), do: read_state().state in [:starting, :pking]

  @doc "返回全部报名竞争者列表，每条至少含 id/name/combat_exp/pid/room_id。"
  def query_all_competitor(), do: Map.values(read_state().competitors)

  @doc "读取当前赛事状态（服务未启动时返回缺省）。"
  def read_state do
    case :ets.whereis(@table) do
      :undefined ->
        @default

      _table ->
        case :ets.lookup(@table, @table) do
          [{table_key, state}] when table_key == @table -> normalize_state(state)
          [] -> @default
        end
    end
  end

  @doc "切换赛事状态（:none/:ready/:starting/:pking）。"
  def set_state(state) when state in [:none, :ready, :starting, :pking] do
    current = read_state()
    write_state(%{current | state: state})
    :ok
  end

  def set_state(_state), do: {:error, :invalid_state}

  @doc "服务端手动跑一次心跳；opts 可注入 :now、:deps。"
  def tick(opts \\ []) do
    opts = Map.new(opts)
    deps = Map.merge(default_deps(), Map.get(opts, :deps, %{}))
    now = Map.get(opts, :now, deps.now.())
    state = read_state()
    {new_state, effects} = heartbeat(state, now, deps)
    write_state(new_state)
    Enum.each(effects, &apply_effect(&1, deps))
    new_state
  end

  # ---- LPC 门控 ----

  @doc """
  玩家报名门控（LPC `PK_D->reject_join(me)`）。

  返回 `nil` 表示可报名；返回字符串表示拒绝原因。
  """
  def reject_join(character, opts \\ []) do
    opts = Map.new(opts)
    deps = Map.merge(default_deps(), Map.get(opts, :deps, %{}))
    state = read_state()
    competition = competition(state.selected)
    exp = combat_exp(character)

    cond do
      state.state in [:starting, :pking] ->
        "现在#{competition.name}正在举行，你还是下次再来吧。"

      state.state != :ready ->
        "现在没要举行比赛啊？你跑来干什么？"

      exp < competition.exp_low ->
        "你还是算了吧，你这点经验就别进去现眼了。"

      exp > competition.exp_high ->
        "哦…您武功如此高强，这次还是别和小辈们争了。"

      true ->
        _ = deps
        nil
    end
  end

  @doc """
  自由进入屠人场（LPC `join_competition(ob)`，乌老大 `join` 动作）。

  仅 SLEEPING 可进；经验 >= 800000 或 `query_temp("team_fight")`；无 condition。
  """
  def join_competition(character, opts \\ []) do
    opts = Map.new(opts)
    deps = Map.merge(default_deps(), Map.get(opts, :deps, %{}))
    state = read_state()
    exp = combat_exp(character)
    team_fight? = temp_truthy?(character, "team_fight")
    conditions = Map.get(opts, :conditions) || temp_value(character, "conditions")

    cond do
      state.state != :none ->
        {:error, "现在屠人场正在举行活动，你还是等等再说吧。"}

      exp < @free_join_exp and not team_fight? ->
        {:error, "你这点本事就别进去啦。"}

      condition_present?(conditions) ->
        {:error, "你现在状态不佳，还是别进去了。"}

      true ->
        room_id = deps.random_pk_room.()
        entry = competitor_entry(character, room_id)

        new_state = %{
          state
          | competitors: Map.put(state.competitors, character.id, entry)
        }

        effects = [
          {:announce, join_announce_text(character)},
          {:send, character.pid, "pkd/enter", enter_data(entry, deps, false)}
        ]

        write_state(new_state)
        Enum.each(effects, &apply_effect(&1, deps))
        {:ok, :joined}
    end
  end

  @doc "旧 EX 扩展：`pkd join` 的报名捷径，走 LPC reject_join + ready 室传送。"
  def join(character, opts \\ []) do
    opts = Map.new(opts)
    deps = Map.merge(default_deps(), Map.get(opts, :deps, %{}))

    if Map.has_key?(read_state().competitors, character.id) do
      {:error, "你已经报名过了。"}
    else
      do_join(character, deps)
    end
  end

  defp do_join(character, deps) do
    case reject_join(character, deps: deps) do
      nil ->
        state = read_state()
        entry = competitor_entry(character, @ready_room)

        new_state = %{
          state
          | competitors: Map.put(state.competitors, character.id, entry)
        }

        effects = [
          {:send, character.pid, "pkd/teleport",
           %{room_id: @ready_room, room_name: deps.room_name.(@ready_room)}}
        ]

        write_state(new_state)
        Enum.each(effects, &apply_effect(&1, deps))
        {:ok, :joined}

      msg ->
        {:error, msg}
    end
  end

  @doc "退赛（旧 EX 扩展）。"
  def quit(character) do
    state = read_state()

    new_state = %{
      state
      | competitors: Map.delete(state.competitors, character.id)
    }

    write_state(new_state)
    {:ok, :quit}
  end

  @doc "乌老大手动开赛（LPC `start_by_others(n)`）。"
  def start_by_others(index, opts \\ [])

  def start_by_others(index, opts) when is_integer(index) and index >= 0 and index < 4 do
    opts = Map.new(opts)
    deps = Map.merge(default_deps(), Map.get(opts, :deps, %{}))
    now = Map.get(opts, :now, deps.now.())
    state = read_state()

    if state.state in [:ready, :starting, :pking] do
      {:error, if(is_pking(), do: "现在比赛正在进行中。\n", else: "现在比赛正在报名中。\n")}
    else
      {new_state, effects} = change_state(%{state | selected: index}, :ready, now, deps)
      write_state(new_state)
      Enum.each(effects, &apply_effect(&1, deps))
      :ok
    end
  end

  def start_by_others(_index, _opts), do: {:error, "没有这个等级的比赛(0-3)。\n"}

  @doc """
  淘汰（LPC `check_out(me)`）。返回是否命中比赛；命中时已更新 ETS 并投递事件。

  `emit_event: false` 供角色进程在 `die/3` 中自行落地（避免事件回投自己）。
  """
  def check_out(character, killer_name \\ nil, opts \\ []) do
    opts = Map.new(opts)
    deps = Map.merge(default_deps(), Map.get(opts, :deps, %{}))
    state = read_state()

    if competitor_in_pk_room?(state, character) do
      {new_state, effects} = drop_competitor(state, character.id, killer_name, deps)
      skip_pid = if Map.get(opts, :emit_event?, true), do: nil, else: character.pid
      apply_effects(effects, deps, skip_pid)

      {final_state, finish_effects} = resolve_finish(new_state, deps)
      write_state(final_state)
      apply_effects(finish_effects, deps, skip_pid)
      true
    else
      state =
        if Map.has_key?(state.competitors, character.id) do
          %{state | competitors: Map.delete(state.competitors, character.id)}
        else
          state
        end

      write_state(state)
      false
    end
  end

  @doc "临阵脱逃（LPC `check_quit(me)`）。"
  def check_quit(character, opts \\ []) do
    opts = Map.new(opts)
    deps = Map.merge(default_deps(), Map.get(opts, :deps, %{}))
    state = read_state()

    if Map.has_key?(state.competitors, character.id) do
      effects = [
        {:announce, "听说#{character.name}临阵脱逃，溜走了。"},
        {:send, character.pid, "pkd/check_quit", %{name: character.name, room_id: @entry_room}}
      ]

      new_state = %{state | competitors: Map.delete(state.competitors, character.id)}
      write_state(new_state)
      Enum.each(effects, &apply_effect(&1, deps))
      true
    else
      false
    end
  end

  # ---- 纯状态机（公开，便于定向测试）----

  @doc "四场赛事定义。"
  def competitions, do: @tlist

  def competition(index) when is_integer(index) and index >= 0 and index < 4 do
    Enum.at(@tlist, index)
  end

  def competition(_index), do: hd(@tlist)

  @doc "LPC `heart_beat()` 一轮；返回 `{new_state, effects}`。"
  def heartbeat(state, now, deps) do
    state = normalize_state(state)
    local = local_parts(now)

    if local.weekday != 0 do
      {state, []}
    else
      {state, effects} = advance_state(state, local, now, deps)

      if map_size(state.competitors) > 0 do
        auto_check(state, now, deps, effects)
      else
        {state, effects}
      end
    end
  end

  defp advance_state(state, local, now, deps) do
    case state.state do
      :none -> maybe_start_ready(state, local, now, deps)
      :ready -> maybe_start_competition(state, now, deps)
      _ -> {state, []}
    end
  end

  defp maybe_start_competition(state, now, deps) do
    if is_integer(state.ready_time) and now >= state.ready_time + @ready_time_seconds do
      change_state(state, :starting, now, deps)
    else
      {state, []}
    end
  end

  @doc "LPC `change_state(new_state)`；返回 `{new_state, effects}`。"
  def change_state(state, :ready, now, deps) do
    state = normalize_state(state)

    {state, kick_effects} = kickout_players(state, deps)

    state = %{state | state: :ready, ready_time: now}

    effects =
      kick_effects ++
        [
          {:announce, "听说一年一度的#{competition(state.selected).name}马上就要举行了，不知道今年的冠军是谁？"}
        ] ++ invite_effects(state, deps)

    {state, effects}
  end

  def change_state(state, :starting, now, deps) do
    state = normalize_state(state)
    comp = competition(state.selected)
    players = ready_room_players(deps)

    cond do
      length(players) < 2 ->
        {
          %{state | state: :none, competitors: %{}, ready_time: nil},
          [
            {:announce, "听说今年的#{comp.name}因故取消了，真是没劲。"}
          ]
        }

      couple_pair?(players) ->
        {
          %{state | state: :none, competitors: %{}, ready_time: nil},
          [
            {:send, hd(players).pid, "pkd/notice",
             %{
               text: "乌老大在外面喊道：“就你们夫妻俩个参加？还是算了吧。”\n"
             }}
          ]
        }

      true ->
        _ = now

        effects = [
          {:tell_room, @ready_room, "一个黑影走了过来，打开了门，冷冷道：“都进去吧！”\n"}
        ]

        {competitors, enter_effects} =
          Enum.reduce(players, {%{}, []}, fn character, {acc, eff} ->
            room_id = deps.random_pk_room.()
            entry = competitor_entry(character, room_id)

            {Map.put(acc, character.id, entry),
             eff ++ [{:send, character.pid, "pkd/enter", enter_data(entry, deps, true)}]}
          end)

        {
          %{state | state: :starting, competitors: competitors},
          effects ++
            enter_effects ++
            [
              {:announce,
               "听说今年的#{comp.name}吸引了#{ChineseNumber.to_chinese(length(players))}名高手！走...看看热闹去。"}
            ]
        }
    end
  end

  def change_state(state, :none, _now, _deps) do
    {
      %{normalize_state(state) | state: :none, competitors: %{}, ready_time: nil},
      []
    }
  end

  # ---- 内部：心跳分支 ----

  defp maybe_start_ready(state, local, now, deps) do
    ti = local.hour * 100 + local.minute
    day = div(now, 86_400)

    index =
      Enum.find_index(@tlist, fn comp ->
        ti >= comp.from and ti <= comp.to and Enum.at(state.last_days, comp_index(comp)) != day
      end)

    case index do
      nil ->
        {state, []}

      _ ->
        last_days = List.replace_at(state.last_days, index, day)
        change_state(%{state | selected: index, last_days: last_days}, :ready, now, deps)
    end
  end

  defp comp_index(comp), do: Enum.find_index(@tlist, &(&1 == comp))

  defp kickout_players(state, deps) do
    {kept, effects} =
      Enum.reduce(state.competitors, {%{}, []}, fn {id, entry}, {acc, eff} ->
        if pk_room?(entry.room_id) do
          {acc,
           eff ++
             [
               {:send, entry.pid, "pkd/kickout",
                %{
                  name: entry.name,
                  room_id: @entry_room,
                  room_name: deps.room_name.(@entry_room)
                }}
             ]}
        else
          {Map.put(acc, id, entry), eff}
        end
      end)

    {%{state | competitors: kept}, effects}
  end

  defp invite_effects(state, deps) do
    comp = competition(state.selected)

    deps.characters.()
    |> Enum.filter(fn character ->
      player_character?(character) and not Access.wizardp(character) and
        combat_exp(character) >= comp.exp_low and combat_exp(character) <= comp.exp_high
    end)
    |> Enum.map(fn character ->
      {:send, character.pid, "pkd/notice",
       %{
         text: "你收到了乌老大撒下的武林盟帖，邀请你参加这次#{comp.name}，有没有兴趣去显显身手？\n"
       }}
    end)
  end

  defp auto_check(state, _now, deps, effects) do
    online = Map.new(deps.characters.(), &{&1.id, &1})

    {state, lost, effects} =
      Enum.reduce(state.competitors, {state, [], effects}, fn {id, entry},
                                                              {acc_state, lost_acc, eff_acc} ->
        current = Map.get(online, id)

        cond do
          is_nil(current) or not pk_room?(current.room_id) ->
            new_state = %{acc_state | competitors: Map.delete(acc_state.competitors, id)}

            {new_state, lost_acc,
             eff_acc ++
               [
                 {:send, entry.pid, "pkd/restore",
                  %{room_id: @entry_room, room_name: deps.room_name.(@entry_room)}}
               ]}

          defeated?(current) ->
            killer_name = last_damage_name(current.meta)
            {acc_state, lost_acc ++ [{entry, killer_name}], eff_acc}

          true ->
            {acc_state, lost_acc, eff_acc}
        end
      end)

    {state, effects} =
      Enum.reduce(lost, {state, effects}, fn {entry, killer_name}, {acc_state, eff} ->
        {acc_state, new_effects} = drop_competitor(acc_state, entry.id, killer_name, deps)
        {acc_state, eff ++ new_effects}
      end)

    resolve_finish(state, deps, effects)
  end

  defp drop_competitor(state, id, killer_name, deps) do
    entry = Map.get(state.competitors, id)
    new_state = %{state | competitors: Map.delete(state.competitors, id)}

    rumor =
      if is_binary(killer_name) and killer_name != "" do
        "听说#{entry.name}惨遭#{killer_name}的毒手，被无情淘汰。"
      else
        "听说#{entry.name}运气不佳，本领有限、已经惨遭淘汰。"
      end

    effects = [
      {:announce, rumor},
      {:send, entry.pid, "pkd/check_out",
       %{
         name: entry.name,
         killer_name: killer_name,
         room_id: @entry_room,
         room_name: deps.room_name.(@entry_room)
       }}
    ]

    {new_state, effects}
  end

  defp resolve_finish(state, deps, effects \\ []) do
    cond do
      map_size(state.competitors) == 0 and state.state == :none ->
        change_state(state, :none, deps.now.(), deps)

      state.state in [:starting, :pking] and map_size(state.competitors) in [0, 1, 2] ->
        finish_competition(state, deps, effects)

      true ->
        {state, effects}
    end
  end

  defp finish_competition(state, deps, effects) do
    {announce_text, reward_pids} = finish_announcement(Map.values(state.competitors))

    if is_binary(announce_text) do
      new_effects = effects ++ [{:announce, announce_text}] ++ reward_effects(reward_pids)
      {new_state, _} = change_state(state, :none, deps.now.(), deps)
      {new_state, new_effects}
    else
      {state, effects}
    end
  end

  defp finish_announcement([]),
    do: {"听说屠人大赛参赛者死的死，逃的逃，现在一个人都没有啦！", []}

  defp finish_announcement([winner]),
    do: {"听说本次屠人大赛圆满结束，#{winner.name}成为屠人冠军！", [winner.pid]}

  defp finish_announcement([a, b]) do
    if couple_entries?(a, b) do
      {
        "听说本次屠人大赛圆满结束，#{a.name}和#{b.name}夫妻双双把家还。",
        [a.pid, b.pid]
      }
    else
      {nil, []}
    end
  end

  defp finish_announcement(_entries), do: {nil, []}

  defp reward_effects(pids),
    do: Enum.map(pids, fn pid -> {:send, pid, "pkd/reward", %{room_id: @entry_room}} end)

  # ---- 副作用执行 ----

  defp apply_effects(effects, deps, skip_pid \\ nil) do
    Enum.each(effects, fn
      {:send, pid, _topic, _data} = effect when pid == skip_pid and not is_nil(skip_pid) ->
        _ = effect
        :ok

      effect ->
        apply_effect(effect, deps)
    end)
  end

  defp apply_effect({:announce, text}, deps), do: deps.announce.(text)

  defp apply_effect({:send, pid, topic, data}, deps) when is_pid(pid) do
    deps.send_event.(pid, topic, data)
  end

  defp apply_effect({:send, _pid, _topic, _data}, _deps), do: :ok

  defp apply_effect({:tell_room, room_id, text}, deps), do: deps.tell_room.(room_id, text)

  defp apply_effect(_effect, _deps), do: :ok

  defp default_deps do
    %{
      now: fn -> :os.system_time(:second) end,
      characters: &Presence.characters/0,
      announce: fn text -> Communication.announce("rumor", text) end,
      tell_room: fn room_id, text -> Room.tell_room(%{id: room_id}, text) end,
      send_event: fn pid, topic, data ->
        send(pid, %Event{from_pid: self(), topic: topic, data: data})
      end,
      room_name: &__MODULE__.room_name/1,
      random_pk_room: fn -> "pk:turen#{:rand.uniform(12)}" end
    }
  end

  @doc "房间短名（LPC `environment(me)->short()`）。"
  def room_name(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        room = :sys.get_state(pid)
        data = Map.get(room, :data) || room
        Map.get(data, :name) || Map.get(data, "name") || room_id

      _ ->
        room_id
    end
  rescue
    _e -> room_id
  end

  # ---- 工具 ----

  defp normalize_state(state) when is_map(state) do
    Map.merge(@default, state)
    |> Map.update(:competitors, %{}, fn
      competitors when is_map(competitors) -> competitors
      _ -> %{}
    end)
    |> Map.update(:last_days, [0, 0, 0, 0], fn
      [_, _, _, _] = days -> days
      _ -> [0, 0, 0, 0]
    end)
  end

  defp write_state(state), do: :ets.insert(@table, {@table, normalize_state(state)})

  defp local_parts(now) do
    dt = Calendar.real_datetime(now)
    weekday = Map.get(Calendar.real_localtime(now), :weekday, 7)
    %{hour: dt.hour, minute: dt.minute, weekday: weekday}
  end

  defp ready_room_players(deps) do
    deps.characters.()
    |> Enum.filter(fn character ->
      character.room_id == @ready_room and player_character?(character) and
        not Access.wizardp(character)
    end)
  end

  defp player_character?(%{meta: %Kantele.Character.PlayerMeta{}}), do: true
  defp player_character?(_character), do: false

  defp pk_room?(room_id), do: is_binary(room_id) and String.starts_with?(room_id, @pk_room_prefix)

  defp competitor_in_pk_room?(state, character) do
    Map.has_key?(state.competitors, character.id) and pk_room?(character.room_id)
  end

  # PlayerMeta 是 struct 且不实现 Access，必须直接读字段（不能 get_in）。
  defp defeated?(character) do
    vitals = Map.get(character.meta || %{}, :vitals) || %{}
    (Map.get(vitals, :qi, 1) || 0) < 1 or (Map.get(vitals, :jing, 1) || 0) < 1
  end

  defp combat_exp(character) do
    stats = Map.get(character.meta || %{}, :stats) || %{}
    Map.get(stats, :combat_exp) || 0
  end

  defp last_damage_name(meta) do
    damage = Map.get(meta || %{}, :damage) || %{}
    Map.get(damage, :last_damage_name) || Map.get(meta || %{}, :last_damage_name)
  end

  defp temp_value(character, key) do
    PlayerMeta.get_temp(character.meta || %{}, key)
  end

  defp temp_truthy?(character, key) do
    case temp_value(character, key) do
      nil -> false
      false -> false
      0 -> false
      _ -> true
    end
  end

  defp condition_present?(conditions) when is_map(conditions), do: map_size(conditions) > 0
  defp condition_present?(conditions) when is_list(conditions), do: conditions != []
  defp condition_present?(_conditions), do: false

  defp competitor_entry(character, room_id) do
    %{
      id: character.id,
      name: character.name,
      pid: character.pid,
      room_id: room_id,
      combat_exp: combat_exp(character),
      spouse_id: spouse_id(character)
    }
  end

  defp enter_data(entry, deps, mark_pk?) do
    %{
      id: entry.id,
      name: entry.name,
      room_id: entry.room_id,
      room_name: deps.room_name.(entry.room_id),
      mark_pk?: mark_pk?,
      entry_room: @entry_room
    }
  end

  defp join_announce_text(character) do
    prefix =
      if ultrap?(character) do
        "大宗师"
      else
        ""
      end

    "#{prefix}#{character.name}进入屠人场。"
  end

  defp ultrap?(character) do
    env = Map.get(character.meta || %{}, :env) || %{}
    Map.get(env, "opinion/ultra") == true or Map.get(env, :ultrap) == true
  end

  # LPC `query("couple/id")` 兼容 env 与 spouse 两种存档形状。
  defp spouse_id(character), do: SpouseSadness.couple_id(character)

  # LPC auto_check/start_competition 只做单向判定：
  #   total[0]->query("couple/id") == total[1]->query("id")
  defp couple_pair?([a, b]), do: couple_pair?(a, b)
  defp couple_pair?(_), do: false

  defp couple_pair?(a, b), do: couple_entries?(%{spouse_id: spouse_id(a)}, %{id: b.id})

  defp couple_entries?(a, b) do
    spouse_id = Map.get(a, :spouse_id)
    other_id = Map.get(b, :id)

    is_binary(spouse_id) and spouse_id != "" and is_binary(other_id) and spouse_id == other_id
  end
end
