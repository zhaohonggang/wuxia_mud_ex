defmodule Kantele.World.PunishDaemon do
  @moduledoc """
  执法精灵守护进程（对应 LPC `adm/daemons/punishd.c`，Task #4 T2）。

  定时扫描在线玩家，按 `combat/need_punish` 与 `killer` 条件筛选追杀目标。
  实际派发惩罚者 NPC 由 T3 `Punisher` 行为模块负责；本守护进程只做扫描与筛选。

  ## 扫描周期

  `180_000 + :rand.uniform(60_000)` 毫秒（LPC `180 + random(60)` 秒）。

  ## 跳过条件

  - 启动同步期（`boot_sync?` 选项，默认 `false`，测试可注入）
  - PK 大赛进行中（`Kantele.Character.Pkd.is_pking/0`）

  ## 筛选规则

  | 类型 | 条件 |
  |---|---|
  | 屠戮惩罚 | `combat_exp >= 100000`、`combat/need_punish` 非空、非巫师、非鬼魂、非禁闭、有环境 |
  | 通缉抓捕 | `combat_exp < 300000`、`killer` 通缉条件、非巫师、非鬼魂、非禁闭、有环境 |

  屠戮惩罚目标按 `combat_exp` 降序排列。

  ## 依赖注入（测试用）

  `start_link/1` 接受 `:deps` 选项，传入模拟依赖的 map，键为：

  - `:is_pking` - `fun() -> bool`
  - `:characters` - `fun() -> [character]`
  - `:wizardp` - `fun(character) -> bool`
  - `:in_prison?` - `fun(id) -> bool`
  - `:wanted_killer_names` - `fun() -> [name]`
  - `:no_fight?` - `fun(room_id) -> bool`
  - `:active_punishers` - `fun() -> [punisher_id] | MapSet`
  - `:dispatch_family_punisher` - `fun(target, family, punisher_id) -> any`
  - `:dispatch_catcher` - `fun(target) -> any`

  后两项用于测试注入派发；未注入时仍走真实 NPC 启动流程。
  """

  use GenServer

  require Logger

  alias Kantele.Admin.Access
  alias Kantele.Admin.Prison
  alias Kantele.Character.Pkd
  alias Kantele.Character.Presence
  alias Kantele.Scheduler
  alias Kantele.World.FingerD
  alias Kantele.World.Room
  alias Kantele.World.Zone
  alias Kantele.World.ZoneCache

  alias Kalevala.Character
  alias Kalevala.World.CharacterSupervisor
  alias Kantele.Character.QuitView
  alias Kantele.Communication

  @default_round_interval 180_000
  @default_round_variance 60_000

  @min_combat_exp_punish 100_000
  @max_combat_exp_catch 300_000

  # LPC `find_object(file)` 对应：按 NPC id 前缀查仍在运行的惩罚者实例。
  defp active_punisher_ids do
    Presence.characters()
    |> Enum.flat_map(fn character ->
      case Regex.run(~r/^punisher:([^:]+):/, to_string(Map.get(character, :id) || "")) do
        [_, id] -> [id]
        _ -> []
      end
    end)
    |> MapSet.new()
  end

  defp no_fight_room?(room_id) when is_binary(room_id) do
    Room.flag?(room_id, "no_fight") or truthy?(Room.get_state_by_id(room_id, "no_fight"))
  end

  defp no_fight_room?(_room_id), do: false

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?("false"), do: false
  defp truthy?(_), do: true

  @default_deps %{
    is_pking: &Pkd.is_pking/0,
    characters: &Presence.characters/0,
    wizardp: &Access.wizardp/1,
    in_prison?: &Prison.in_prison?/1,
    wanted_killer_names: &FingerD.wanted_killer_names/0,
    no_fight?: &__MODULE__.no_fight_room?/1,
    active_punishers: &__MODULE__.active_punisher_ids/0,
    dispatch_generic_punisher: nil
  }

  # LPC punishd.c::family_punishers 的键**逐字保留**（含「少林寺」这一与背叛者
  # 键「少林派」不一致的历史写法；LPC 因此会直接清少林背叛记录而不派惩罚者）。
  # 值列表对应 LPC 的 ({ CLASS_D("misc") + "/..." }) 数组，随机取一个。
  @family_punishers %{
    "武当派" => ["punisher_wudang_chongxu"],
    "少林寺" => ["punisher_shaolin_fangsheng"],
    "华山派" => ["punisher_huashan_murenqing"],
    "峨嵋派" => ["punisher_emei_guoxiang"],
    "桃花岛" => ["punisher_taohua_taogu"],
    "神龙教" => ["punisher_shenlong_zhong"],
    "丐帮" => ["punisher_gaibang_wangjiantong"],
    "古墓派" => ["punisher_gumu_popo"],
    "全真教" => ["punisher_quanzhen_laodao"],
    "星宿派" => ["punisher_xingxiu_xiaoxian"],
    "逍遥派" => ["punisher_xiaoyao_liqiushui"],
    "大轮寺" => ["punisher_xueshan_laoseng"],
    "血刀门" => ["punisher_xuedao_hongri"],
    "灵鹫宫" => ["punisher_lingjiu_tonglao"],
    "红花会" => ["punisher_honghua_yuwanting"],
    "慕容世家" => ["punisher_murong_furen"],
    "欧阳世家" => ["punisher_ouyang_laonu"],
    "关外胡家" => ["punisher_keyidao_huyidao"],
    "段氏皇族" => ["punisher_dali_duansh"]
  }

  # LPC punishd.c::punishers：通用惩罚者（侠客岛张三/李四），负责屠戮惩罚。
  @generic_punishers ["punisher_xiakedao_zhangsan", "punisher_xiakedao_lisi"]

  defstruct [
    :round_interval,
    :round_variance,
    :timer_ref,
    :last_scan_at,
    :punish_targets,
    :catch_targets,
    :boot_sync?,
    :deps
  ]

  @doc false
  def child_spec(opts) do
    %{
      id: opts[:id] || __MODULE__,
      start: {__MODULE__, :start_link, [opts]},
      type: :worker,
      restart: :permanent,
      shutdown: 5000
    }
  end

  @doc """
  启动守护进程。

  ## 选项

  - `:round_interval` - 基础扫描间隔（毫秒），默认 180_000
  - `:round_variance` - 随机偏移量（毫秒），默认 60_000
  - `:boot_sync?` - 是否处于启动同步期，默认 `false`
  - `:deps` - 测试用依赖注入 map，默认使用真实模块
  """
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: opts[:name] || __MODULE__)
  end

  # ---- 公开 API ----

  @doc "立即执行一次扫描（测试/运维用），返回扫描结果"
  def scan(server \\ __MODULE__) do
    GenServer.call(server, :scan)
  end

  @doc "最近一轮的扫描结果"
  def status(server \\ __MODULE__) do
    GenServer.call(server, :status)
  end

  # ---- GenServer 回调 ----

  @impl true
  def init(opts) do
    deps = Keyword.get(opts, :deps, @default_deps)

    state = %__MODULE__{
      round_interval: Keyword.get(opts, :round_interval, @default_round_interval),
      round_variance: Keyword.get(opts, :round_variance, @default_round_variance),
      boot_sync?: Keyword.get(opts, :boot_sync?, false),
      deps: deps
    }

    # LPC punishd.c::create: CHANNEL_D->do_channel(this_object(), "sys", "执法精灵已经启动。")
    Communication.announce("sys", "执法精灵已经启动。")

    # 开机延迟后首轮
    state = schedule_next_scan(state)
    {:ok, state}
  end

  @impl true
  def handle_call(:scan, _from, state) do
    result = do_scan(state)

    state = %{
      state
      | last_scan_at: result.scanned_at,
        punish_targets: result.punish_targets,
        catch_targets: result.catch_targets
    }

    dispatch_round(state, result)

    {:reply, result, state}
  end

  @impl true
  def handle_call(:status, _from, state) do
    result = %{
      scanned_at: state.last_scan_at,
      punish_targets: state.punish_targets,
      catch_targets: state.catch_targets
    }

    {:reply, result, state}
  end

  @impl true
  def handle_info({:timeout, _ref}, state) do
    result = do_scan(state)

    state = %{
      state
      | last_scan_at: result.scanned_at,
        punish_targets: result.punish_targets,
        catch_targets: result.catch_targets
    }

    dispatch_round(state, result)

    state = schedule_next_scan(state)
    {:noreply, state}
  end

  # ---- 私有 ----

  defp schedule_next_scan(state) do
    ms = state.round_interval + :rand.uniform(state.round_variance)
    timer_ref = make_ref()

    Scheduler.schedule_once(ms, fn ->
      send(self(), {:timeout, timer_ref})
    end)

    %{state | timer_ref: timer_ref}
  end

  # 本轮真实扫描过才派发 NPC（PK 大赛/启动同步期返回 scanned_at=nil）。
  defp dispatch_round(state, result) do
    if is_nil(result.scanned_at) do
      :ok
    else
      characters = state.deps.characters.()
      family_punish(state, characters)
      dispatch_catchers(state, result.catch_targets)
      dispatch_generic_punishers(state, result.punish_targets)
    end
  end

  defp do_scan(state) do
    # 启动同步期与 PK 大赛期间跳过
    if state.deps.is_pking.() or state.boot_sync? do
      Logger.debug(
        "PunishDaemon: 跳过本轮扫描（boot_sync?=#{state.boot_sync?}, PK大赛=#{state.deps.is_pking.()})"
      )

      return_empty()
    else
      # LPC punishd.c::monitor: CHANNEL_D->do_channel(this_object(), "sys", "各大门派扫描所有在线玩家。")
      Communication.announce("sys", "各大门派扫描所有在线玩家。")

      characters = state.deps.characters.()
      scanned_at = div(System.system_time(:second), 86_400)

      {punish_targets, catch_targets} =
        Enum.reduce(characters, {[], []}, fn character, {punish_targets, catch_targets} ->
          id = Map.get(character, :id)
          name = Map.get(character, :name)
          room_id = Map.get(character, :room_id)

          # 必须有环境（在房间中）、非巫师、非鬼魂、非禁闭 —— 否则跳过
          cond do
            not (is_binary(room_id) and room_id != "") ->
              {punish_targets, catch_targets}

            state.deps.wizardp.(character) ->
              {punish_targets, catch_targets}

            ghost?(character) ->
              {punish_targets, catch_targets}

            state.deps.in_prison?.(id) ->
              {punish_targets, catch_targets}

            true ->
              combat_exp = Map.get(Map.get(character.meta, :stats) || %{}, :combat_exp, 0) || 0

              env = Map.get(character.meta, :env) || %{}
              need_punish = Map.get(env, "combat/need_punish")

              cond do
                combat_exp >= @min_combat_exp_punish and need_punish ->
                  {[{character, need_punish} | punish_targets], catch_targets}

                combat_exp < @max_combat_exp_catch and
                    state.deps.wanted_killer_names.() |> Enum.member?(name) ->
                  {punish_targets, [character | catch_targets]}

                true ->
                  {punish_targets, catch_targets}
              end
          end
        end)

      # 屠戮惩罚目标按 combat_exp 降序排列
      punish_targets =
        punish_targets
        |> Enum.sort_by(fn {character, _need_punish} ->
          neg_exp(character)
        end)

      %{
        scanned_at: scanned_at,
        punish_targets: punish_targets,
        catch_targets: catch_targets
      }
    end
  end

  # ---- T6：门派追杀（punishd.c::family_punish）----

  # LPC 筛选：combat_exp >= 100000 && !environment(ob)->query("no_fight")
  #          && mapp(ob->query("betrayer"))。
  defp family_punish(state, characters) do
    no_fight? = Map.get(state.deps, :no_fight?, &no_fight_room?/1)

    active_ids =
      case Map.get(state.deps, :active_punishers, &active_punisher_ids/0).() do
        %MapSet{} = set -> set
        list when is_list(list) -> MapSet.new(list)
        _ -> MapSet.new()
      end

    characters
    |> Enum.filter(fn character ->
      room_id = Map.get(character, :room_id)
      betrayer = betrayer_map(character)

      combat_exp(character) >= 100_000 and is_binary(room_id) and room_id != "" and
        not no_fight?.(room_id) and is_map(betrayer) and map_size(betrayer) > 0
    end)
    |> Enum.each(fn target ->
      # LPC `foreach (key in keys(betrayer))` 中派发成功后 `break`：每人每轮只派一个。
      Map.to_list(betrayer_map(target))
      |> Enum.reduce_while(:continue, fn {family, count}, _acc ->
        cond do
          family in ["times", :times] ->
            {:cont, :continue}

          not is_binary(family) ->
            {:cont, :continue}

          true ->
            case Map.get(@family_punishers, family) do
              nil ->
                # LPC: add("detach/<key>",1); add("detach/times",1);
                #      betrayer["times"] -= betrayer[key]; map_delete; times<1 -> delete
                notify_family_clear(target, family, integer(count))
                {:cont, :continue}

              candidates ->
                available = Enum.reject(candidates, &MapSet.member?(active_ids, &1))

                if available == [] do
                  # LPC: filter_array(punishers, (: ! find_object($1) :)) -> 空则 continue
                  {:cont, :continue}
                else
                  punisher_id = Enum.random(available)
                  dispatch = Map.get(state.deps, :dispatch_family_punisher)

                  if is_function(dispatch, 3) do
                    dispatch.(target, family, punisher_id)
                  else
                    spawn_punisher(state, target, family, punisher_id)
                  end

                  {:halt, :dispatched}
                end
            end
        end
      end)
    end)
  end

  # 通缉抓捕在 LPC 里由 monitor() 派发，不放进 family_punish；
  # EX 的 do_scan 已算出 catch_targets，这里按结果派发，避免与门派链耦合。
  defp dispatch_catchers(state, catch_targets) do
    Enum.each(catch_targets, fn target ->
      dispatch = Map.get(state.deps, :dispatch_catcher)

      if is_function(dispatch, 1) do
        dispatch.(target)
      else
        spawn_catcher(state, target)
      end
    end)
  end

  # ---- T2：屠戮惩罚通用惩罚者派发（对应 LPC punishd.c::monitor() 第 1 路）----

  defp dispatch_generic_punishers(state, punish_targets) do
    active_ids =
      case Map.get(state.deps, :active_punishers, &active_punisher_ids/0).() do
        %MapSet{} = set -> set
        list when is_list(list) -> MapSet.new(list)
        _ -> MapSet.new()
      end

    available =
      @generic_punishers
      |> Enum.reject(&MapSet.member?(active_ids, &1))

    dispatch_generic_punishers_loop(state, punish_targets, available)
  end

  defp dispatch_generic_punishers_loop(_state, [], _available), do: :ok
  defp dispatch_generic_punishers_loop(_state, [_ | _], []), do: :ok

  defp dispatch_generic_punishers_loop(state, [{target, need_punish} | rest], available) do
    punisher_id = Enum.random(available)
    remaining = available -- [punisher_id]

    dispatch = Map.get(state.deps, :dispatch_generic_punisher)

    if is_function(dispatch, 3) do
      dispatch.(target, need_punish, punisher_id)
    else
      spawn_generic_punisher(state, target, need_punish, punisher_id)
    end

    dispatch_generic_punishers_loop(state, rest, remaining)
  end

  defp spawn_generic_punisher(_state, target, need_punish, punisher_id)
       when is_binary(punisher_id) and punisher_id != "" do
    case ZoneCache.get("clone_lib") do
      {:ok, %Zone{characters: clone_chars}} ->
        punisher_char =
          Enum.find(clone_chars, fn c ->
            c.id == "clone_lib:#{punisher_id}"
          end)

        case punisher_char do
          nil ->
            Logger.warn("PunishDaemon: clone_lib 中找不到通用惩罚者 #{punisher_id}")

          %Character{} = npc_base ->
            npc_env = Map.get(npc_base.meta, :env) || %{}

            npc = %Character{
              npc_base
              | id: "punisher:#{punisher_id}:#{target.id}",
                room_id: target.room_id,
                meta: %{
                  npc_base.meta
                  | env:
                      Map.put(npc_env, :punish_ob, %{
                        id: target.id,
                        pid: target.pid,
                        name: target.name,
                        room_id: target.room_id
                      })
                      |> Map.put(:punishing_fam, "xiakedao")
                }
            }

            config = [
              supervisor_name: CharacterSupervisor.global_name(npc.meta.zone_id),
              communication_module: Communication,
              initial_controller: Kantele.Character.SpawnController,
              quit_view: {QuitView, "disconnected"}
            ]

            case Kalevala.World.start_character(npc, config) do
              {:ok, pid} ->
                send(
                  pid,
                  {:recv, :event,
                   %Kalevala.Event{
                     topic: "punisher/start_punish",
                     data: %{
                       target: target,
                       family: "xiakedao",
                       msg: need_punish
                     }
                   }}
                )

              {:error, reason} ->
                Logger.warn("PunishDaemon: 派发通用惩罚者 #{punisher_id} 失败 - #{inspect(reason)}")
            end
        end

      {:error, :not_found} ->
        Logger.warn("PunishDaemon: clone_lib 区未加载，无法派发通用惩罚者")

      {:error, reason} ->
        Logger.warn("PunishDaemon: 查找 clone_lib 失败 - #{inspect(reason)}")
    end
  end

  defp spawn_generic_punisher(_state, _target, _need_punish, _punisher_id) do
    Logger.warn("PunishDaemon: 无有效通用惩罚者 ID")
  end

  defp notify_family_clear(target, family, count) do
    if is_pid(Map.get(target, :pid)) do
      send(
        target.pid,
        %Kalevala.Event{
          from_pid: self(),
          topic: "family/punish_clear",
          data: %{family: family, count: count}
        }
      )
    end
  end

  defp betrayer_map(character) do
    env = Map.get(character.meta, :env) || %{}

    case Map.get(env, :betrayer) || Map.get(env, "betrayer") do
      map when is_map(map) -> map
      _ -> nil
    end
  end

  defp combat_exp(character) do
    Map.get(Map.get(character.meta, :stats) || %{}, :combat_exp, 0) || 0
  end

  defp integer(n) when is_integer(n), do: n
  defp integer(_), do: 0

  defp spawn_punisher(_state, target, family, punisher_id)
       when is_binary(punisher_id) and punisher_id != "" do
    case ZoneCache.get("clone_lib") do
      {:ok, %Zone{characters: clone_chars}} ->
        punisher_char =
          Enum.find(clone_chars, fn c ->
            c.id == "clone_lib:#{punisher_id}"
          end)

        case punisher_char do
          nil ->
            Logger.warn("PunishDaemon: clone_lib 中找不到惩罚者 #{family} (#{punisher_id})")

          %Character{} = npc_base ->
            npc_env = Map.get(npc_base.meta, :env) || %{}

            npc = %Character{
              npc_base
              | id: "punisher:#{punisher_id}:#{target.id}",
                room_id: target.room_id,
                meta: %{
                  npc_base.meta
                  | env:
                      Map.put(npc_env, :punish_ob, %{
                        id: target.id,
                        pid: target.pid,
                        name: target.name,
                        room_id: target.room_id
                      })
                      |> Map.put(:punishing_fam, family)
                }
            }

            config = [
              supervisor_name: CharacterSupervisor.global_name(npc.meta.zone_id),
              communication_module: Communication,
              initial_controller: Kantele.Character.SpawnController,
              quit_view: {QuitView, "disconnected"}
            ]

            case Kalevala.World.start_character(npc, config) do
              {:ok, pid} ->
                send(
                  pid,
                  {:recv, :event,
                   %Kalevala.Event{
                     topic: "punisher/start_punish",
                     data: %{
                       target: target,
                       family: family
                     }
                   }}
                )

              {:error, reason} ->
                Logger.warn("PunishDaemon: 派发惩罚者 #{family} 失败 - #{inspect(reason)}")
            end
        end

      {:error, :not_found} ->
        Logger.warn("PunishDaemon: clone_lib 区未加载，无法派发惩罚者")

      {:error, reason} ->
        Logger.warn("PunishDaemon: 查找 clone_lib 失败 - #{inspect(reason)}")
    end
  end

  defp spawn_punisher(_state, _target, family, _punisher_id) do
    Logger.warn("PunishDaemon: 门派 #{family} 无有效惩罚者 ID")
  end

  defp spawn_catcher(_state, target) do
    case ZoneCache.get("clone_lib") do
      {:ok, %Zone{characters: clone_chars}} ->
        catcher_char = Enum.find(clone_chars, fn c -> c.id == "clone_lib:catcher_zhang" end)

        case catcher_char do
          nil ->
            Logger.warn("PunishDaemon: clone_lib 中找不到捕快 catcher_zhang")

          %Character{} = npc_base ->
            npc_env = Map.get(npc_base.meta, :env) || %{}

            npc = %Character{
              npc_base
              | id: "catcher:zhang:#{target.id}",
                room_id: target.room_id,
                meta: %{
                  npc_base.meta
                  | env:
                      Map.put(npc_env, :catch_ob, %{
                        id: target.id,
                        pid: target.pid,
                        name: target.name,
                        room_id: target.room_id
                      })
                }
            }

            config = [
              supervisor_name: CharacterSupervisor.global_name(npc.meta.zone_id),
              communication_module: Communication,
              initial_controller: Kantele.Character.SpawnController,
              quit_view: {QuitView, "disconnected"}
            ]

            case Kalevala.World.start_character(npc, config) do
              {:ok, pid} ->
                send(
                  pid,
                  {:recv, :event,
                   %Kalevala.Event{
                     topic: "catcher/start_catch",
                     data: %{target: target}
                   }}
                )

              {:error, reason} ->
                Logger.warn("PunishDaemon: 派发捕快失败 - #{inspect(reason)}")
            end
        end

      {:error, :not_found} ->
        Logger.warn("PunishDaemon: clone_lib 区未加载，无法派发捕快")

      {:error, reason} ->
        Logger.warn("PunishDaemon: 查找 clone_lib 失败 - #{inspect(reason)}")
    end
  end

  defp neg_exp(character) do
    -Map.get(Map.get(character.meta, :stats) || %{}, :combat_exp, 0)
  end

  defp ghost?(character) do
    damage = Map.get(character.meta, :damage) || %{}
    env = Map.get(character.meta, :env) || %{}
    Map.get(damage, :ghost) == true or Map.get(env, :ghost) == true
  end

  defp return_empty do
    %{
      scanned_at: nil,
      punish_targets: [],
      catch_targets: []
    }
  end
end
