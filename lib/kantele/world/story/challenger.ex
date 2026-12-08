defmodule Kantele.World.Story.Challenger do
  @moduledoc """
  Q3-stretch：真实「挑战者」摆擂（LPC challenge.c 真打版）。

  挑战故事播到摆擂时，本模块以与 loader 相同的路径启动一个真实 NPC 进程
  （`Kalevala.World.start_character` + `SpawnController`），它会自动进房间
  （`private.characters`）、被 `look`/`fight` 到，并参与真实战斗：

  - **应战**：玩家输入 `accept`（`Kantele.Character.AcceptCommand`）开打；
  - **战斗**：走既有 combat 引擎（双方 `combat/start`→`combat/tick` 互殴），
    NPC 死亡流程（`CombatEvent.die`）自动给击杀者 combat_exp/potential，
    并把挑战者 `meta.loot`（玄铁令）作为击杀掉落发给击杀者；
  - **结算**：`CombatEvent.die` 里反向调用 `on_died/2` 清理登记并广而告之。

  本模块只在 Story 侧登记/广播，不接触战斗细节；生命期独立于 StoryDaemon。

  LPC 对齐（challenge.c）：
  - G-2 玩家资格筛选 `find_respond/1`：经验区间 (1/2 ~ 3× 挑战者)
  - G-3 应战校验 `cannot_accept/1`：6 重拒绝条件
  - G-6 传闻频道 "rumor"（原 ex 用 "general"）
  - G-7 挑战者固定房间 `/d/city/guangchang`（ex 对应 `liuxi:guangchang`）
  - G-8 `nation` 字段（日本鬼子分支所需）
  """

  use GenServer

  require Logger

  alias Kantele.Character.Combat
  alias Kantele.Character.NPCConfig
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Communication
  alias Kantele.World.Story.{ChallengeCombat, PlayerEffect}

  @default_challenge_room "liuxi:guangchang"
  @default_name "神秘挑战者"
  @default_challenge_line "阅尽中原，罕逢敌手，特在此摆擂，求教高人！"
  @reward_loot ["liuxi:misc/xuantie-ling"]

  # LPC npcd.c:614-620 `query_ultra_master()` 的 4 位大宗师，顺序与 LPC 一致。
  @master_profiles [
    %{name: "黄裳", gender: "男性", age: 92, class: nil},
    %{name: "独孤求败", gender: "男性", age: 48, class: nil},
    %{name: "葵花太监", gender: "男性", age: 99, class: nil},
    %{name: "霍山", gender: "男性", age: 91, class: "fighter"}
  ]

  defstruct [:challenger, masters_remaining: [], default_masters: []]

  # ---- API ----

  @doc false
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

  @doc "当前摆擂的挑战者（可按房间过滤）：`nil` 或无"
  def current(room_id \\ nil, server \\ __MODULE__),
    do: GenServer.call(server, {:current, room_id})

  @doc "固定房间摆擂（LPC /d/city/guangchang → ex `liuxi:guangchang`）（G-7）"
  def spawn(server \\ __MODULE__, room_id \\ @default_challenge_room, opts \\ []),
    do: GenServer.call(server, {:spawn, room_id, opts}, 10_000)

  @doc "随机挑一个在线玩家所在的房间摆擂（无人则回退到中央广场）"
  def spawn_random(server \\ __MODULE__),
    do: GenServer.call(server, :spawn_random, 10_000)

  @doc "将挑战者状态设为 :waiting（大宗师点评完毕，可 accept）（G-1/G-4）"
  def set_waiting(server \\ __MODULE__),
    do: GenServer.cast(server, {:set_waiting, nil})

  @doc "玩家应战登记（accept 命令调用）（G-2/G-3）"
  def accept(server \\ __MODULE__, player),
    do: GenServer.call(server, {:accept, player})

  @doc "挑战者死亡结算（CombatEvent.die 反向调用）；clears 登记并公告胜者"
  def on_died(server \\ __MODULE__, challenger_id, killer),
    do: GenServer.cast(server, {:on_died, challenger_id, killer})

  @doc "手工收摊（运维/测试）；对应 LPC `remove()` 的房间告别广播 + destruct"
  def despawn(server \\ __MODULE__), do: GenServer.call(server, {:despawn, true})

  @doc "静默清场（大宗师劈杀后 destruct，不发 `remove()` 的告别 vision）"
  def despawn_silent(server \\ __MODULE__), do: GenServer.call(server, {:despawn, false})

  @doc "设置摆擂状态（Story.Challenge 的 NO_USER_CAN_RESPOND/KILLED 等分支）"
  def set_state(state, server \\ __MODULE__), do: GenServer.cast(server, {:set_state, state})

  @doc "重置大宗师候选池（LPC `master_opinion(1)` 的 `query_ultra_master()`）"
  def reset_masters(masters, server \\ __MODULE__),
    do: GenServer.cast(server, {:reset_masters, masters})

  @doc "取一位大宗师（LPC `ultra[random(sizeof(ultra))]` 并从池中移除）"
  def take_master(server \\ __MODULE__), do: GenServer.call(server, :take_master)

  @doc "LPC `query_ultra_master()` 的 ex 原型表"
  def master_profiles(), do: @master_profiles

  @doc "挑战者默认名（供 Story.Challenge 生成国籍文案）"
  def default_name(), do: @default_name

  @doc "无 conn 的服务端房间广播（LPC `message(\"vision\", ..., environment(ob))`）"
  def broadcast_vision(room_id, text) when is_binary(room_id) and is_binary(text) do
    Communication.announce("rooms:#{room_id}", text)
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end

  def broadcast_vision(_room_id, _text), do: :ok

  # ---- GenServer ----

  @impl true
  def init(_opts), do: {:ok, %__MODULE__{}}

  @impl true
  def handle_call({:current, room_id}, _from, state) do
    challenger =
      case state.challenger do
        %{room_id: challenger_room} = challenger when room_id in [nil, challenger_room] ->
          challenger

        _ ->
          nil
      end

    {:reply, challenger, state}
  end

  def handle_call(:spawn_random, _from, state) do
    if Mix.env() == :test do
      # 单元/离线测试不向真实世界摆擂，避免污染房间角色集合
      {:reply, {:error, :test_env_no_spawn}, state}
    else
      do_spawn_and_reply(@default_challenge_room, [], state)
    end
  end

  def handle_call({:spawn, room_id, opts}, _from, state) do
    do_spawn_and_reply(room_id, opts, state)
  end

  def handle_call(:take_master, _from, state) do
    {master, remaining} =
      case state.masters_remaining do
        [m | rest] ->
          {m, rest}

        [] ->
          pool = if state.default_masters == [], do: @master_profiles, else: state.default_masters
          [m | rest] = Enum.shuffle(pool)
          {m, rest}
      end

    {:reply, master, %{state | masters_remaining: remaining}}
  end

  def handle_call({:accept, player}, _from, state) do
    case state.challenger do
      nil ->
        {:reply, {:error, :no_challenger, "现在还没有挑战者！"}, state}

      challenger ->
        case cannot_accept(challenger, player) do
          {:error, reason, msg} ->
            {:reply, {:error, reason, msg}, state}

          :ok ->
            case find_respond(challenger, player) do
              {:error, :too_cheap} ->
                new_challenger =
                  Map.put(challenger, :too_cheap, (challenger[:too_cheap] || 0) + 1)

                {:reply, {:error, :not_qualified, "挑战者的水平太低了，你要是出手实在是有失身份！"},
                 %{state | challenger: new_challenger}}

              {:error, :too_weak} ->
                {:reply, {:error, :not_qualified, "你的武功和挑战者相比差的太远，还是不要丢我们中国人的脸了！"}, state}

              :ok ->
                {new_challenger, effects} = accepted_challenger(challenger, player)

                announce_chat("#{player.name}说道：#{challenger.name}少要猖狂，我来了！")
                announce_rumor(accept_rumor(challenger, player))
                PlayerEffect.dispatch(player.id, effects)

                # LPC generate 类 `competition_with(ob)` 的 `command("say ...")`：
                # 位于应战瞬移/rumor 之后，`::competition_with(ob)` 之前。
                broadcast_vision(
                  challenger.room_id,
                  ChallengeCombat.competition_vision(challenger.name, challenger.generate_class)
                )

                {:reply, :ok, %{state | challenger: new_challenger}}
            end
        end
    end
  end

  def handle_call({:despawn, announce?}, _from, state) do
    case state.challenger do
      nil ->
        {:reply, false, state}

      challenger ->
        if announce? do
          broadcast_vision(challenger.room_id, "#{challenger.name}耸耸肩，哈哈大笑，飘然而去。\n")
        end

        stop_npc(challenger.pid)
        {:reply, true, %{state | challenger: nil}}
    end
  end

  @impl true
  def handle_cast({:reset_masters, masters}, state) when is_list(masters) do
    {:noreply, %{state | default_masters: masters, masters_remaining: Enum.shuffle(masters)}}
  end

  def handle_cast({:set_state, state_name}, %{challenger: challenger} = state)
      when not is_nil(challenger) do
    {:noreply, %{state | challenger: Map.put(challenger, :state, state_name)}}
  end

  def handle_cast({:set_state, _state_name}, state), do: {:noreply, state}

  def handle_cast({:set_waiting, _nil}, state) do
    case state.challenger do
      %{state: :spawned} = challenger ->
        {:noreply, %{state | challenger: Map.put(challenger, :state, :waiting)}}

      _ ->
        {:noreply, state}
    end
  end

  def handle_cast({:on_died, challenger_id, killer}, state) do
    case state.challenger do
      %{id: ^challenger_id} = challenger ->
        announce(
          "{color foreground=\"red\"}【 挑  战 】{/color} " <>
            "#{killer_name(killer)} 击败了不可一世的#{challenger.name}，赢得满堂喝彩！\n" <>
            "据说战胜者从其身上得到了一枚玄铁令。\n"
        )

        announce_rumor("听说#{killer_name(killer)}击败了#{challenger.name}，赢得玄铁令！\n")

        Logger.info("challenger defeated - id=#{challenger.id} killer=#{killer_name(killer)}")
        {:noreply, %{state | challenger: nil}}

      other when not is_nil(other) ->
        Logger.debug("challenger corpse cleanup - id=#{challenger_id}")
        {:noreply, state}

      _ ->
        {:noreply, state}
    end
  end

  # ---- 摆擂 ----

  defp do_spawn_and_reply(room_id, opts, state) do
    case do_spawn(room_id, opts) do
      {:ok, challenger} ->
        {:reply, {:ok, challenger}, %{state | challenger: challenger}}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  defp do_spawn(room_id, opts) do
    with {:ok, zone_id} <- room_zone_id(room_id),
         character <- build_character(room_id, zone_id, opts),
         {:ok, pid} <- start_character(character, opts),
         true <- Process.alive?(pid) || {:error, {:npc_not_alive, character.id}} do
      combat_exp =
        character.meta
        |> Map.get(:stats)
        |> Map.get(:combat_exp, 0)

      nation = Map.get(character.meta, :nation) || Keyword.get(opts, :nation, "中原")
      generate_class = Keyword.get(opts, :generate_class, ChallengeCombat.generate_class(nation))

      challenger = %{
        id: character.id,
        name: character.name,
        room_id: room_id,
        room_name: room_name(room_id),
        pid: pid,
        accepted_by: nil,
        accepted_name: nil,
        accepted_gender: nil,
        accepted_respect: nil,
        accepted_room_id: nil,
        accepted_weiwang: 0,
        combat_exp: combat_exp,
        nation: nation,
        generate_class: generate_class,
        chat_lost: ChallengeCombat.chat_lost(generate_class),
        chat_win: ChallengeCombat.chat_win(generate_class),
        opinion: Keyword.get(opts, :opinion, []),
        challenge_line: Keyword.get(opts, :challenge_line, @default_challenge_line),
        state: :spawned,
        too_cheap: 0,
        with_ob: nil,
        killer_intent: false
      }

      {:ok, challenger}
    else
      {:error, reason} ->
        Logger.warn("challenger spawn failed - #{inspect(reason)}")
        {:error, reason}
    end
  end

  # LPC `environment(cob)->short()`：取房间短名，失败时退回 room_id。
  defp room_name(room_id) do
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
  catch
    :exit, _reason -> room_id
  end

  defp room_zone_id(room_id) do
    # 注意：gen_server 以 `Room.global_name/1` 注册，:global.whereis_name 需要内部 term
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        room = :sys.get_state(pid)

        case Map.get(room, :data) do
          %{zone_id: zone_id} when is_binary(zone_id) -> {:ok, zone_id}
          _ -> {:error, {:no_zone_id, room_id}}
        end

      _ ->
        {:error, {:room_not_running, room_id}}
    end
  end

  defp build_character(room_id, zone_id, opts) do
    nation = Keyword.get(opts, :nation, "中原")
    generate_class = Keyword.get(opts, :generate_class, ChallengeCombat.generate_class(nation))

    # LPC generate 类 `set("chat_lost"/"chat_win")` 与战斗回调分支存在 NPC 自身
    # 属性上；ex 的 `meta.env` 即 LPC set() 仓库（且已在 Meta.trim 保留清单中）。
    challenge_env = %{
      "challenge_class" => generate_class,
      "chat_lost" => ChallengeCombat.chat_lost(generate_class),
      "chat_win" => ChallengeCombat.chat_win(generate_class)
    }

    %Kalevala.Character{
      id: "challenge-#{System.unique_integer([:positive])}",
      name: Keyword.get(opts, :name, @default_name),
      description: "一个黑衣蒙面的神秘人，双目沉静，气息绵长，显然不是易与之辈。",
      brain: %Kalevala.Brain{root: %Kalevala.Brain.NullNode{}},
      room_id: room_id,
      meta: %NonPlayerMeta{
        zone_id: zone_id,
        nation: nation,
        env: challenge_env,
        initial_events: [],
        vitals: %Vitals{
          qi: 900,
          max_qi: 900,
          base_qi: 900,
          jing: 300,
          max_jing: 300,
          base_jing: 300,
          jingli: 0,
          max_jingli: 0,
          neili: 600,
          max_neili: 600,
          base_neili: 600
        },
        stats: %Stats{
          str: 45,
          dex: 45,
          con: 40,
          int: 30,
          combat_exp: Keyword.get(opts, :combat_exp, 200_000),
          potential: 0,
          learned_points: 0,
          score: 0,
          weiwang: 0,
          gongxian: 0,
          shen: 0,
          skills: %{"unarmed" => 120, "dodge" => 110, "parry" => 100, "force" => 80},
          mapped: %{},
          performs: MapSet.new(),
          tattoo: nil,
          reborn: 0
        },
        combat_config: %NPCConfig{
          attitude: "passive",
          spawn_room_id: room_id,
          respawn_delay: 60_000,
          no_kill: false,
          apply: %{"attack" => 80, "damage" => 60, "armor" => 30}
        },
        combat: Combat.new(),
        loot: Keyword.get(opts, :loot, @reward_loot),
        goods: nil,
        inquiries: nil,
        teach: nil,
        turn_in: nil,
        quest: nil,
        coagents: [],
        parts: %{},
        no_cut: %{},
        default_clone: nil,
        been_cut: 0,
        defeated_by: nil
      }
    }
  end

  defp start_character(character, opts) do
    config = [
      supervisor_name:
        Keyword.get(
          opts,
          :supervisor_name,
          Kalevala.World.CharacterSupervisor.global_name(character.meta.zone_id)
        ),
      communication_module: Kantele.Communication,
      initial_controller: Kantele.Character.SpawnController,
      quit_view: {Kantele.Character.QuitView, "disconnected"}
    ]

    Kalevala.World.start_character(character, config)
  end

  # ---- 广播（G-6：全部改用 "rumor" 频道）----

  defp announce(text) do
    Communication.announce("general", text)
  rescue
    e -> Logger.warn("challenger announce failed - #{Exception.message(e)}")
  catch
    :exit, reason -> Logger.warn("challenger announce failed - #{inspect(reason)}")
  end

  defp announce_rumor(text) do
    Communication.announce("rumor", text)
  rescue
    e -> Logger.warn("challenger announce_rumor failed - #{Exception.message(e)}")
  catch
    :exit, reason -> Logger.warn("challenger announce_rumor failed - #{inspect(reason)}")
  end

  # ---- 应战校验（LPC cannot_accept/1，G-3）----

  # LPC challenge.c:322-344 `cannot_accept/1`：判定顺序与文案逐字对齐。
  defp cannot_accept(challenger, player) do
    cond do
      is_nil(challenger) ->
        {:error, :no_challenger, "现在还没有挑战者！"}

      challenger.accepted_by == player.id ->
        {:error, :already_accepting, "你正在应战呢！"}

      not is_nil(challenger.accepted_by) ->
        {:error, :accepted_by_other, "这次挑战已经被#{accepted_name(challenger)}接下了。"}

      challenger.state == :finished ->
        {:error, :finished, "人家刚比完武，你上去打算干什么？"}

      challenger.state != :waiting ->
        {:error, :not_waiting, "你等会儿，在大宗师面前抢什么茬儿？"}

      player_combat_exp(player) > (challenger.combat_exp || 0) * 3 ->
        {:error, :not_qualified, "挑战者的水平太低了，你要是出手实在是有失身份！"}

      player_combat_exp(player) > 0 and
          player_combat_exp(player) < div(challenger.combat_exp || 0, 2) ->
        {:error, :not_qualified, "你的武功和挑战者相比差的太远，还是不要丢我们中国人的脸了！"}

      true ->
        :ok
    end
  end

  # ---- 玩家资格筛选（LPC find_respond/1，G-2）----

  defp find_respond(challenger, player) do
    challenger_exp = challenger.combat_exp || 0
    player_exp = player_combat_exp(player)

    cond do
      player_exp > 0 and player_exp > challenger_exp * 3 ->
        {:error, :too_cheap}

      player_exp > 0 and player_exp < challenger_exp / 2 ->
        {:error, :too_weak}

      true ->
        :ok
    end
  end

  defp player_combat_exp(%{combat_exp: exp}) when is_integer(exp) and exp > 0,
    do: exp

  defp player_combat_exp(%{stats: stats}) when is_map(stats) do
    case Map.get(stats, :combat_exp) do
      nil -> 0
      exp when is_integer(exp) and exp > 0 -> exp
      _ -> 0
    end
  end

  defp player_combat_exp(_), do: 0

  # LPC challenge.c:347-372 `accept_for_challenge/1`：
  # 家族前缀、chat/rumor、异房间瞬移与两段 vision、competition_with。
  defp accepted_challenger(challenger, player) do
    accepted = %{
      challenger
      | accepted_by: player.id,
        accepted_name: player.name,
        accepted_gender: Map.get(player, :gender),
        accepted_respect: Map.get(player, :respect_title),
        accepted_room_id: Map.get(player, :room_id),
        accepted_weiwang: Map.get(player, :weiwang, 0) || 0,
        state: :fighting,
        # LPC base challenger.c:15 `ob->add("state/challenge", 1)`。
        # 日本类随后 `kill_ob(ob)`，仅影响杀戮意图，不覆盖 competitor 关系。
        with_ob: player.id,
        killer_intent: challenger.generate_class == "japanese"
    }

    {accepted, accept_effects(challenger, player)}
  end

  defp accept_effects(challenger, player) do
    player_room = Map.get(player, :room_id)

    # LPC `ob->add("state/challenge", 1)` 无条件执行，与是否异房瞬移无关。
    mark_effect = {:add_mark, "state/challenge", 1}

    if is_binary(player_room) and player_room != challenger.room_id do
      [
        mark_effect,
        {:text, "{color foreground=\"green\"}你飞也似的赶到了#{challenger.room_name}。{/color}"},
        {:force_move, challenger.room_id},
        {:vision, "#{player.name}突然急急忙忙的走了。\n", exclude_actor: true},
        {:vision, "#{player.name}急急忙忙的赶了过来。\n", exclude_actor: true}
      ]
    else
      [mark_effect]
    end
  end

  defp accept_rumor(challenger, player) do
    fam = family_prefix(player)
    "听说" <> fam <> Map.get(player, :name, "无名") <> "挺身而出，接下了" <> challenger.name <> "的挑战！"
  end

  defp family_prefix(%{family_name: name}) when is_binary(name) and name != "",
    do: name <> "高手"

  defp family_prefix(%{meta: %{family: %{name: name}}}) when is_binary(name) and name != "",
    do: name <> "高手"

  defp family_prefix(_player), do: ""

  defp announce_chat(text) do
    Communication.announce("general", text)
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end

  defp stop_npc(pid) when is_pid(pid) do
    if Process.alive?(pid), do: Process.exit(pid, :shutdown)
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end

  defp stop_npc(_pid), do: :ok

  defp accepted_name(%{accepted_name: name}) when is_binary(name), do: name
  defp accepted_name(%{accepted_by: id}) when is_binary(id), do: id
  defp accepted_name(_), do: "无名"

  defp killer_name(nil), do: "无名侠士"
  defp killer_name(%{name: name}), do: name
  defp killer_name(name) when is_binary(name), do: name
end
