defmodule Kantele.Quest.StaticFlow do
  @moduledoc """
  静态任务流程的纯逻辑层（对应 LPC `mudcore/system/daemons/quest_d.c`）。

  本模块不直接改 `conn`，只做：任务规格构造、发布/完成条件判定、物品收取、
  奖励区间取值与文案拼装。事件层（`Kantele.Character.StaticQuestEvent`）负责把这些
  纯结果落到玩家进程、房间广播与持久化。

  LPC 与 EX 的两个关键差异在这里显式对齐：

  - LPC `getItemFile()` 返回完整路径（如 `/d/city/npc/shisong.c`），EX 静态任务
    数据使用完整角色 ID（如 `city:shisong`）；战斗击杀同时登记裸键与完整键。
  - LPC `GIFT_D->work_bonus()` 会按 `query_potential_limit()` 截断潜能，而
    `_1_mao18.c` / `_1_shisong.c` 直接 `player->add("potential", pot)` 不截断。
    `reward_mode` 字段保留这一差异。
  """

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Quest
  alias Kantele.Quest.Static
  alias Kantele.Util.ChineseNumber

  @quest_size 40

  @doc "静态任务的 `Quest` 规格（含 chain/mutex，供 set_todo 再校验一次）"
  def spec(file) when is_binary(file) do
    precondition = Static.precondition(file)

    %{
      file: file,
      kill: Static.kill(file) |> Map.keys(),
      item: Static.item(file) |> Map.keys(),
      level: Static.level(file),
      type: "static",
      repeatable: Static.repeatable?(file),
      chain: collect_ops(precondition, :solved),
      mutex: collect_ops(precondition, :not_todo_solved)
    }
  end

  def spec(_), do: nil

  @doc "NPC 是否可把该任务发布给当前玩家（LPC getQuestIndex）"
  def assignable?(file, character, quests) when is_binary(file) do
    spec = spec(file)

    is_map(spec) and is_nil(Quest.get_todo(quests, file)) and
      not (Quest.is_solved(quests, spec) and not Quest.repeatable?(spec)) and
      Quest.chain_open?(quests, spec) and Quest.mutex_open?(quests, spec) and
      precondition_met?(Static.precondition(file), character, quests) and
      Quest.get_size(quests) < @quest_size
  end

  def assignable?(_, _, _), do: false

  @doc "接受任务（LPC confirmAssign -> player->setToDo）"
  def accept(character, file, opts \\ []) when is_binary(file) do
    spec = spec(file)
    quests = PlayerMeta.quests(character.meta)
    now = Keyword.get(opts, :now, :os.system_time(:second))

    cond do
      not is_map(spec) ->
        {:error, :invalid}

      not precondition_met?(Static.precondition(file), character, quests) ->
        {:error, :precondition}

      true ->
        case Quest.set_todo(quests, spec, quest_size: @quest_size, now: now) do
          {:ok, new_quests} ->
            {:ok, %{character | meta: PlayerMeta.put_quests(character.meta, new_quests)}}

          {:error, reason} ->
            {:error, reason}
        end
    end
  end

  # ---- LPC preCondition / postCondition ----

  @doc "接取前置条件（LPC preCondition）"
  def precondition_met?(true, _character, _quests), do: true
  def precondition_met?(false, _character, _quests), do: false

  def precondition_met?(%{all: conditions}, character, quests) when is_list(conditions) do
    Enum.all?(conditions, &precondition_met?(&1, character, quests))
  end

  def precondition_met?(%{op: :combat_exp_lt, value: value}, character, _quests),
    do: combat_exp(character) < value

  def precondition_met?(%{op: :combat_exp_gt, value: value}, character, _quests),
    do: combat_exp(character) > value

  def precondition_met?(%{op: :solved, quest: file}, _character, quests),
    do: Quest.is_solved(quests, %{file: file})

  def precondition_met?(%{op: :not_todo_solved, quest: file}, _character, quests) do
    is_nil(Quest.get_todo(quests, file)) and not Quest.is_solved(quests, %{file: file})
  end

  def precondition_met?(_condition, _character, _quests), do: false

  @doc "完成后置条件（LPC postCondition）"
  def postcondition_met?(true, _character, _quests, _npc), do: true
  def postcondition_met?(false, _character, _quests, _npc), do: false

  def postcondition_met?(%{op: :mark_gte, key: key, value: value}, character, _quests, _npc) do
    mark_value(character, key) >= value
  end

  def postcondition_met?(%{op: :balance_gte, value: value}, character, _quests, _npc) do
    PlayerMeta.bank_coins(character.meta) >= value
  end

  def postcondition_met?(%{op: :map, key: key}, character, _quests, _npc) do
    # LPC 用 mapp() 判定，空 map 同样通过。
    case map_value(character, key) do
      map when is_map(map) -> true
      _ -> false
    end
  end

  def postcondition_met?(%{op: :quest_count_gte, value: value}, _character, quests, _npc) do
    Quest.quest_count(quests) >= value
  end

  def postcondition_met?(_condition, _character, _quests, _npc), do: false

  @doc "击杀要求是否达标（LPC checkKill）"
  def kills_met?(quests, file) when is_binary(file) do
    spec = spec(file)

    Static.kill(file)
    |> Enum.all?(fn {npc_id, need} -> Quest.get_killed(quests, spec, npc_id) >= need end)
  end

  @doc "收取物品（LPC checkItem）；无论是否满足都返回已收取后的角色与任务状态"
  def collect_items(character, file) when is_binary(file) do
    state = PlayerMeta.quests(character.meta)
    spec = spec(file)

    Enum.reduce(Static.item(file), {:ok, character, state, []}, fn {item_id, need},
                                                                   {status, char, acc_state,
                                                                    taken} ->
      have = Quest.get_item(acc_state, spec, item_id)
      remaining = need - have

      if remaining <= 0 do
        {status, char, acc_state, taken}
      else
        {amount, inventory} = take_inventory(char.inventory || [], item_id, remaining)

        if amount == 0 do
          {:missing, char, acc_state, taken}
        else
          {:ok, next_state} = Quest.add_item(acc_state, spec, item_id, amount)

          next_status = if status == :missing or have + amount < need, do: :missing, else: status

          {next_status, %{char | inventory: inventory}, next_state, taken ++ [item_id]}
        end
      end
    end)
    |> case do
      {:ok, char, state, taken} -> {:ok, char, state, taken}
      {:missing, char, state, taken} -> {:missing, char, state, taken}
    end
  end

  # ---- 奖励文案与取值 ----

  @doc "奖励区间取值；roller 收到区间宽度，返回 0..宽度-1"
  def reward_values(file, roller \\ &default_roller/1) when is_binary(file) do
    Static.reward(file)
    |> Enum.map(fn
      {key, [min, max]} when is_integer(min) and is_integer(max) and max >= min ->
        {key, min + roller.(max - min + 1)}

      {key, value} ->
        {key, value}
    end)
    |> Map.new()
  end

  @doc "GIFT_D->work_bonus 的播报文案（只列 exp/pot/score，门贡不播报）"
  def gift_reward_text(values) do
    parts =
      []
      |> append_part(Map.get(values, :exp, 0), "点经验、")
      |> append_part(Map.get(values, :potential, 0), "点潜能、")
      |> append_part(Map.get(values, :score, 0), "点江湖阅历、")

    "\n通过这次锻炼，你获得了" <> Enum.join(parts) <> "能力得到了提升。\n\n"
  end

  @doc "茅十八/史松直接 add 型奖励播报文案"
  def direct_reward_text(file, values) do
    direct = Static.reward_direct(file)
    who = Map.get(direct, :who, "对方")
    item = Map.get(direct, :item, "信物")

    "\n你成功的帮助#{who}弄到了#{item}！\n" <>
      "通过这次的历练，你获得了" <>
      ChineseNumber.to_chinese(Map.get(values, :exp, 0)) <>
      "点经验、" <>
      ChineseNumber.to_chinese(Map.get(values, :potential, 0)) <>
      "点潜能以及" <>
      ChineseNumber.to_chinese(Map.get(values, :score, 0)) <> "点江湖阅历。\n"
  end

  @doc "NPC 发布对白：$ME/$YOU 按 LPC boardcast 语义替换"
  def assign_messages(file, npc_name, you_name) do
    Static.assign_messages(file)
    |> Enum.map(&replace_speaker(&1, npc_name, you_name))
  end

  @doc "NPC 完成对白：$ME/$YOU 按 LPC boardcast 语义替换"
  def reward_messages(file, npc_name, you_name) do
    Static.reward_messages(file)
    |> Enum.map(&replace_speaker(&1, npc_name, you_name))
  end

  @doc "交互提示用物品名"
  def item_label(item_id) do
    case Kantele.World.Item.fetch(item_id) do
      {:ok, item} when is_binary(item.name) and item.name != "" -> item.name
      _ -> to_string(item_id)
    end
  end

  # ---- internal ----

  defp default_roller(width) when is_integer(width) and width > 0,
    do: :rand.uniform(width) - 1

  defp default_roller(_width), do: 0

  defp append_part(parts, value, suffix) when is_integer(value) and value > 0,
    do: parts ++ [ChineseNumber.to_chinese(value) <> suffix]

  defp append_part(parts, _value, _suffix), do: parts

  defp replace_speaker(text, npc_name, you_name) when is_binary(text) do
    text
    |> String.replace("$ME", to_string(npc_name))
    |> String.replace("$YOU", to_string(you_name))
  end

  defp combat_exp(character) do
    stats = character.meta.stats || %Stats{}
    Map.get(stats, :combat_exp) || 0
  end

  defp mark_value(character, key) do
    marks = character.meta.marks || %{}
    Map.get(marks, key) || 0
  end

  defp map_value(character, "family") do
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}

    Map.get(meta, :family) || Map.get(meta, "family") || Map.get(env, "family")
  end

  defp map_value(character, key) do
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}
    marks = Map.get(meta, :marks) || %{}
    temp = Map.get(meta, :temp) || %{}

    Map.get(env, key) || Map.get(marks, key) || Map.get(temp, key)
  end

  defp collect_ops(%{all: conditions}, op) when is_list(conditions),
    do: Enum.flat_map(conditions, &collect_ops(&1, op))

  defp collect_ops(%{op: map_op, quest: quest}, op) when map_op == op, do: List.wrap(quest)
  defp collect_ops(_condition, _op), do: []

  defp take_inventory(inventory, item_id, remaining) do
    Enum.reduce_while(inventory, {0, []}, fn instance, {taken, kept} ->
      if taken >= remaining do
        {:halt, {taken, [instance | kept]}}
      else
        if instance.item_id == item_id do
          amount = instance_amount(instance)
          step = min(remaining - taken, amount)
          taken = taken + step

          if step >= amount do
            {:cont, {taken, kept}}
          else
            meta = instance.meta || %{}
            key = amount_key(meta)
            meta = Map.put(meta, key, amount - step)
            {:cont, {taken, [%{instance | meta: meta} | kept]}}
          end
        else
          {:cont, {taken, [instance | kept]}}
        end
      end
    end)
    |> case do
      {taken, kept} -> {taken, Enum.reverse(kept)}
    end
  end

  defp instance_amount(instance) do
    meta = instance.meta || %{}

    case amount_key(meta) do
      nil -> 1
      key -> max(Map.get(meta, key, 1) || 1, 1)
    end
  end

  defp amount_key(meta) do
    cond do
      Map.has_key?(meta, :amount) -> :amount
      Map.has_key?(meta, "amount") -> "amount"
      true -> nil
    end
  end
end
