defmodule Kantele.Quest.Static do
  @moduledoc """
  静态任务定义注册表（对应 LPC `adm/daemons/quest/*.c` + `data/quest_d.o`）。

  与 `Kantele.QuestDaemon` 的开放任务不同，这里的 11 个任务是由 NPC 发布/交付的
  固定任务链。`data/static_quests.json` 由 LPC 源码逐项提取，保留文件 ID、名称、
  等级、详细说明、发布/交付 NPC、对白、奖励文本、击杀/物品要求、前置/后置条件、
  可重复与不可放弃标志。

  本模块只提供纯查询，不修改玩家状态；发布/交付流程由后续批次接入。
  """

  @data_path Path.expand("../../../data/static_quests.json", __DIR__)
  @external_resource @data_path
  @definitions @data_path |> File.read!() |> Jason.decode!(keys: :atoms)

  @doc "全部静态任务定义（按 LPC quest_d.o 注册顺序）"
  def all, do: @definitions

  @doc "按 LPC 任务文件 ID 查询定义"
  def get(file) when is_binary(file) do
    Enum.find(@definitions, &(&1.file == file))
  end

  def get(_), do: nil

  @doc "任务显示名（LPC getName）"
  def name(file), do: field(file, :name)

  @doc "任务等级（LPC getLevel）"
  def level(file), do: field(file, :level, 1)

  @doc "任务详细说明（LPC getDetail）"
  def detail(file), do: field(file, :detail, "")

  @doc "任务发布对白（LPC getAssignMessage）"
  def assign_messages(file), do: field(file, :assign_messages, [])

  @doc "任务完成对白（LPC getRewardMessage）"
  def reward_messages(file), do: field(file, :reward_messages, [])

  @doc "quest2 展示用奖励文本（LPC getReward）"
  def reward_text(file), do: field(file, :reward_text, "")

  @doc "任务发布/交付 NPC 的 LPC 文件 ID"
  def assigner(file), do: field(file, :assigner)
  def rewarder(file), do: field(file, :rewarder)

  @doc "任务发布/交付 NPC 的 EX 角色 ID"
  def assigner_id(file), do: field(file, :assigner_id)
  def rewarder_id(file), do: field(file, :rewarder_id)

  @doc "奖励发放方式：gift 走 GIFT_D->work_bonus，direct 走 player->add"
  def reward_mode(file), do: field(file, :reward_mode, "gift")

  @doc "该 EX NPC 是否可发布静态任务"
  def assigned_by_id?(npc_id) when is_binary(npc_id),
    do: Enum.any?(@definitions, &(&1.assigner_id == npc_id))

  def assigned_by_id?(_), do: false

  @doc "该 EX NPC 是否可交付静态任务"
  def rewarded_by_id?(npc_id) when is_binary(npc_id),
    do: Enum.any?(@definitions, &(&1.rewarder_id == npc_id))

  def rewarded_by_id?(_), do: false

  @doc "按 EX NPC ID 查询可发布的静态任务"
  def for_assigner_id(npc_id) when is_binary(npc_id),
    do: Enum.filter(@definitions, &(&1.assigner_id == npc_id))

  def for_assigner_id(_), do: []

  @doc "按 EX NPC ID 查询可交付的静态任务"
  def for_rewarder_id(npc_id) when is_binary(npc_id),
    do: Enum.filter(@definitions, &(&1.rewarder_id == npc_id))

  def for_rewarder_id(_), do: []

  @doc "击杀要求（LPC getKill），返回 `%{npc_file => count}`"
  def kill(file), do: normalize_id_map(field(file, :kill, %{}))

  @doc "物品要求（LPC getItem），返回 `%{item_id => count}`"
  def item(file), do: normalize_id_map(field(file, :item, %{}))

  @doc "接取前置条件（LPC preCondition）"
  def precondition(file), do: normalize_condition(field(file, :precondition, true))

  @doc "完成后置条件（LPC postCondition）"
  def postcondition(file), do: normalize_condition(field(file, :postcondition, true))

  @doc "奖励参数（LPC reward），含经验/潜能/阅历区间与附加效果"
  def reward(file), do: field(file, :reward, %{})

  @doc "直接发放型奖励的播报文案参数（茅十八/史松）"
  def reward_direct(file), do: field(file, :reward_direct, %{})

  @doc "任务要求中 NPC/物品 ID 的显示名（LPC load_object()->name()）"
  def labels(file), do: normalize_id_map(field(file, :labels, %{}))

  @doc "单个任务要求对象的显示名"
  def label(file, id) do
    Map.get(labels(file), to_string(id), to_string(id))
  end

  @doc "是否可重复完成（LPC isNewly）"
  def repeatable?(file), do: field(file, :repeatable, false) == true

  @doc "是否不可放弃（LPC noGiveUp）"
  def no_give_up?(file), do: field(file, :no_give_up, false) == true

  @doc "某 NPC 可发布的静态任务列表"
  def for_assigner(npc_file) when is_binary(npc_file) do
    Enum.filter(@definitions, &(&1.assigner == npc_file))
  end

  def for_assigner(_), do: []

  @doc "某 NPC 可交付的静态任务列表"
  def for_rewarder(npc_file) when is_binary(npc_file) do
    Enum.filter(@definitions, &(&1.rewarder == npc_file))
  end

  def for_rewarder(_), do: []

  defp field(file, key, default \\ nil) do
    case get(file) do
      nil -> default
      definition -> Map.get(definition, key, default)
    end
  end

  defp normalize_id_map(map) when is_map(map) do
    Map.new(map, fn {key, value} -> {to_string(key), value} end)
  end

  defp normalize_condition(%{op: op} = condition) when is_binary(op) do
    %{condition | op: String.to_atom(op)}
  end

  defp normalize_condition(%{all: list} = condition) when is_list(list) do
    %{condition | all: Enum.map(list, &normalize_condition/1)}
  end

  defp normalize_condition(condition), do: condition
end
