defmodule Kantele.NPC.Yanluo do
  @moduledoc """
  十殿阎罗 NPC 问询处理器（对应 LPC `d/death/npc/yanluo.c` 的 `ask_zhuan`）。

  `ask 阎罗 转世` 不再无条件置位 `HellZhenPass`，而是按 LPC 真正**开启十八层
  地狱试炼**：

  1. `check/3` 走 `Kantele.World.HellZhen.gate_error/1` 的九道前置门
     （combat_exp / ultrap / animaout / couple / bunch / brothers / league /
     HellZhenPass / SomeonePassing）；
  2. `execute/3` 置全局 `SomeonePassing` 锁、把玩家送进 `death:emptyroom`、
     发「十八层地狱」传闻，并按 `call_out(message_ob, 2)` +
     `call_out(round_1, 3)` 起两条定时节拍；
  3. 后续 18 层由 `Kantele.Character.HellZhenEvent` 逐层推进；只有
     `winning` 才置位 `HellZhenPass`，失败则 `failed` + 落回武庙。

  `over_quest/hell_quest/锁阳丹`（四味药引任务）已按 LPC `yanluo.c` 全量移植：

  - `ask 阎罗 锁阳丹`（及其余七个 `ask_quest` 别名）：`check/3` 按 LPC 原序
    判定，`execute/3` 只发问并置 `to_answer`；玩家 `accept` 后才置
    `hell_quest/锁阳丹` 在办；
  - 四味药引（`longdan`/`hugu`/`yumao`/`jiake`）交付由 `Kantele.World.SuoyangdanAccept`
    处理，全部到齐后置位 `over_quest/hell_quest/锁阳丹` 并发放 `tianjing`（寰宇天晶）
    等奖励；
  - `gate_error/1` 第九门 `锁阳丹` 现为硬门，需任务已解方可通过（见
    `Kantele.World.HellZhen`）。

  LPC `ask_quest()`（八个别名键：`锁阳丹`/`炼制`/`炼丹`/`任务`/`交差`/`期限`/
  `原料`/`药引`）本批一并落地：按 LPC 原序判 `to_answer`/已办/在办/阳人/
  NPC `over`/`count`/`combat_exp` 七道门，逐字发问并起 2 秒 `answer` 提示；
  玩家 `accept` 后由 `Kantele.Character.AcceptCommand` 接 `accept_quest/1`
  完成领任务 + 2 秒后发一千两黄金（对应 `do_accept` / `give_gold`）。
  """

  @behaviour Kantele.NPC.AskHandler

  alias Kalevala.Event
  alias Kantele.Admin.Access
  alias Kantele.Communication
  alias Kantele.Character.PlayerMeta
  alias Kantele.Quest
  alias Kantele.Scheduler
  alias Kantele.World.HellZhen
  alias Kantele.World.Room

  # LPC d/death/npc/yanluo.c:92-100 的八个 ask_quest 别名
  @quest_keywords ~w(锁阳丹 炼制 炼丹 任务 交差 期限 原料 药引)
  @quest_file "hell_quest/锁阳丹"
  @quest_ingredients ["longdan", "hugu", "yumao", "jiake"]
  @quest_temp :yanluo_quest
  @yanluo_room "death:youmingdian"

  @impl true
  def ask_specs do
    %{
      "转世" => %{
        check: fn asker, _npc ->
          case HellZhen.gate_error(asker) do
            nil -> :ok
            msg -> {:error, msg}
          end
        end,
        execute: fn asker, _npc ->
          case HellZhen.gate_error(asker) do
            nil -> start_trial(asker)
            msg -> {:error, msg}
          end
        end,
        effects: []
      }
    }
    |> put_quest_aliases()
  end

  defp put_quest_aliases(specs) do
    Enum.reduce(@quest_keywords, specs, fn keyword, acc ->
      Map.put(acc, keyword, quest_spec())
    end)
  end

  # LPC yanluo.c:154-193 ask_quest()：七道门 + message_vision/say/whisper
  # + call_out("answer", 2) + set_temp("to_answer")，本进程只做判定和文案，
  # 角色状态由 meta.temp 承载（PlayerMeta.put_temp）。
  defp quest_spec do
    %{
      check: fn asker, _npc -> quest_check(asker) end,
      execute: fn asker, npc -> quest_execute(asker, npc) end,
      effects: []
    }
  end

  defp quest_check(asker) do
    quests = PlayerMeta.quests(asker.meta) || Quest.new()
    spec = %{file: @quest_file}

    cond do
      PlayerMeta.get_temp(asker.meta, @quest_temp) ->
        {:error, "你这人怎么这么罗嗦，到底干还是不干啊？"}

      Quest.is_solved(quests, spec) ->
        {:error, "上次的事情真是多谢谢你了。"}

      Map.has_key?(Quest.get_todo_list(quests), @quest_file) ->
        {:error, "我要的原料你都备齐了吗？你这人怎么这么罗嗦？"}

      not ghost?(asker) and not Access.wizardp(asker) ->
        {:error, "咦？阳人怎么到这里来了？"}

      npc_state("yanluo/over", 0) > 1 ->
        {:error, "东西我都已经准备好了，不需要你的帮忙了。"}

      npc_state("yanluo/count", 1) < 1 ->
        {:error, "够了，我已经派人做去了。"}

      combat_exp(asker) < 10_000_000 ->
        {:error, "……唉……你能力太低了，是帮不了我的。"}

      true ->
        :ok
    end
  end

  defp quest_execute(asker, npc) do
    room_id = Map.get(npc, :room_id) || asker.room_id

    tell_room(room_id, "\n十殿阎罗仔细的打量了#{asker.name}好一阵。\n")
    tell_room(room_id, "十殿阎罗说道：不错，不错。\n")

    tell_room(
      room_id,
      "十殿阎罗低声对#{asker.name}说道：你是刚从阳间来的吧？看你的样子似乎武功不坏，" <>
        "能够帮我个忙吗？地藏王限我在今年内为他炼制锁阳丹，炼制这锁阳丹的千魂和万魄" <>
        "我已经准备齐了，可是尚差龙胆、虎骨、朱羽和玄武甲壳来做药引，你能帮我去弄吗？" <>
        "事成之后自然有你的好处。\n"
    )

    meta =
      PlayerMeta.put_temp(asker.meta, @quest_temp, %{
        npc_id: Map.get(npc, :id) || "death:yanluo",
        room_id: room_id,
        stage: :to_answer
      })

    character = %{asker | meta: meta}

    # LPC call_out("answer", 2, me)：只私发提问者，不广播
    if is_pid(character.pid) do
      Scheduler.schedule_once(2_000, fn ->
        send(character.pid, {:room_message, "\n你愿意接受(accept)十殿阎罗的请求吗？\n"})
      end)
    end

    {:ok, :silent, character}
  end

  @doc """
  LPC `do_accept()`：接下锁阳丹差事。

  由 `Kantele.Character.AcceptCommand` 在玩家进程内调用，避免跨进程改 `meta`。
  返回 `:passthrough` 表示本次 `accept` 与阎罗无关，交由命令原有分支处理。
  """
  def accept_quest(character) do
    case PlayerMeta.get_temp(character.meta, @quest_temp) do
      %{npc_id: "death:yanluo"} = session ->
        quests = PlayerMeta.quests(character.meta) || Quest.new()
        spec = %{file: @quest_file, item: @quest_ingredients}

        case Quest.set_todo(quests, spec) do
          {:ok, new_quests} ->
            meta =
              character.meta
              |> Map.put(:quests, new_quests)
              |> PlayerMeta.delete_temp(@quest_temp)

            character = %{character | meta: meta}

            room_id = Map.get(session, :room_id) || @yanluo_room

            Room.put_state_by_id(
              room_id,
              "yanluo/count",
              max(0, npc_state("yanluo/count", 1, room_id) - 1)
            )

            {:ok, character}

          {:error, reason} ->
            {:error, reason_text(reason)}
        end

      _ ->
        :passthrough
    end
  end

  defp tell_room(nil, _text), do: :ok

  defp tell_room(room_id, text) when is_binary(room_id) do
    Room.tell_room(%{id: room_id}, text)
  end

  defp npc_state(key, default, room_id \\ @yanluo_room) do
    case Room.get_state_by_id(room_id, key) do
      nil -> default
      value -> value
    end
  end

  defp ghost?(character) do
    damage = character.meta.damage || %{}
    env = character.meta.env || %{}

    Map.get(damage, :ghost) == true or Map.get(env, :ghost) == true or
      Map.get(env, "ghost") == true
  end

  defp combat_exp(character) do
    stats = character.meta.stats
    if is_map(stats), do: Map.get(stats, :combat_exp) || 0, else: 0
  end

  defp reason_text(:duplicate), do: "这差事你已在办，何必再问？\n"
  defp reason_text(:done), do: "这桩差事你早已办妥，无需重复。\n"
  defp reason_text(:full), do: "你手头要办的事已经够多了，先了结几桩再来说话。\n"
  defp reason_text(:chain_blocked), do: "欲成此事，须先把前头的差事办妥，一步一个脚印，方是正理。\n"
  defp reason_text(:mutex_blocked), do: "你正有相涉的要事在身，眼下接不得这桩差事。\n"
  defp reason_text(:invalid), do: "这差事不似真的，恕老夫不相托付。\n"
  defp reason_text(other), do: "#{inspect(other)}\n"

  @impl true
  def check(asker, npc, keyword), do: dispatch(:check, asker, npc, keyword)

  @impl true
  def execute(asker, npc, keyword), do: dispatch(:execute, asker, npc, keyword)

  @impl true
  def effects(asker, npc, keyword), do: dispatch(:effects, asker, npc, keyword)

  # LPC ask_zhuan()：set_temp("SomeonePassing") → rumor → who->move(emptyroom)
  # → call_out(message_ob, 2) / call_out(round_1, 3)。
  defp start_trial(asker) do
    token = HellZhen.new_token()
    character = HellZhen.put_token(asker, token)

    HellZhen.set_someone_passing(character.id, token)

    if is_pid(character.pid) do
      # 位移必须走玩家进程的 TeleportEvent（NPC/命令进程没有玩家 conn）。
      # 与 TeleportEvent / EnterWorldEvent 的跨进程约定一致。
      send(
        character.pid,
        %Event{
          from_pid: self(),
          topic: "character/teleport",
          data: %{room_id: HellZhen.empty_room_id()}
        }
      )

      send(
        character.pid,
        {:room_message, "十殿阎罗双手拍了一下，你脚下突然陷了下去。。。\n"}
      )
    end

    Communication.announce(
      "rumor",
      "【阴曹地府】#{character.name}要闯俺幽冥地府十八层地狱，哼！等着收尸吧！\n"
    )

    %{message_ob_s: message_ob_s, round_1_s: round_1_s} = HellZhen.opening_timings()

    if is_pid(character.pid) do
      HellZhen.schedule_step(
        character.pid,
        HellZhen.step_data(token, "opening"),
        message_ob_s
      )

      HellZhen.schedule_step(
        character.pid,
        HellZhen.step_data(token, "round", %{round: 1}),
        round_1_s
      )
    end

    # 令牌落进 meta.temp；dispatch_ask_specs/4 会把这个角色 put_character 回 conn
    {:ok, character}
  end

  defp dispatch(fn_name, asker, npc, keyword) do
    case ask_specs()[keyword] do
      nil ->
        if fn_name == :check do
          {:error, "十殿阎罗闭目不语。"}
        else
          {:error, "无此问询。"}
        end

      spec ->
        spec[fn_name].(asker, npc)
    end
  end
end
