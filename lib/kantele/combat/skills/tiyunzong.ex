defmodule Kantele.Combat.Skills.Tiyunzong do
  @moduledoc """
  武学实装「tiyunzong」（源 tiyunzong.c，由 translate_skill.exs 生成）
  
  已自动化：静态招式 0 式、valid_enable、practice_cost。
  已迁移：`valid_learn`（dodge >= 80 且 max_neili >= 800）、
  `practice_check`（qi >= 70 / neili >= 60，LPC 原文案）、
  `query_effect_dodge`（50/100/150/200/250 五级阶梯）与
  `query_dodge_msg`（梯云纵专属七段闪避文案）。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  # LPC `string *dodge_msg`：七段文案逐条保真；第三项在源里由两个字符串拼接，
  # 这里合并为同一条，仍作为一个整体随机返回。
  @dodge_msgs [
    "只见$n一招「白鹤冲天」，身体向上笔直地纵起丈余，躲过了$N这一招。\n",
    "$n一个「鹞子翻身」，向后纵出数丈之远，避开了$N的凌厉攻势。\n",
    "$n使出「大鹏展翅」，向一旁飘然纵出，轻轻着地。\n但是$n身形飘忽，轻轻一纵，早已避开。\n",
    "$n身随意转，倏地往一旁挪开了三尺，避过了这一招。\n",
    "可是$n侧身一让，$N这一招扑了个空。\n",
    "却见$n足不点地，往旁窜开数尺，躲了开去。\n",
    "$n身形微晃，有惊无险地避开了$N这一招。\n"
  ]

  @impl true
  def id(), do: "tiyunzong"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 58, neili: 55}

  # LPC `valid_learn(object me)`（源 tiyunzong.c）
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      Stats.skill(stats, "dodge") < 80 ->
        {:error, "你基本轻功修为有限，难以修炼梯云纵。\n"}

      not is_nil(max_neili) and max_neili < 800 ->
        {:error, "你内力修为太浅，难以修炼梯云纵。\n"}

      true ->
        :ok
    end
  end

  # LPC `practice_skill(object me)`：先 qi / 后 neili，文案逐字保留。
  @impl true
  def practice_check(character) do
    vitals = vitals_of(character)

    cond do
      qi_of(vitals) < 70 -> {:error, "你的体力太差了，不能练梯云纵。\n"}
      neili_of(vitals) < 60 -> {:error, "你的内力太差了，不能练习梯云纵。\n"}
      true -> :ok
    end
  end

  # LPC `query_effect_dodge(object attacker, object me)`：读自身梯云纵等级。
  @impl true
  def query_effect_dodge(stats) do
    lvl = Stats.skill(stats, "tiyunzong")

    cond do
      lvl < 50 -> 0
      lvl < 100 -> 20
      lvl < 150 -> 30
      lvl < 200 -> 50
      lvl < 250 -> 70
      true -> 80
    end
  end

  # LPC `query_dodge_msg(string limb)`：固定七段随机， limb 不参与选择。
  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil

  defp vitals_of(%{meta: %{vitals: vitals}}) when is_map(vitals), do: vitals
  defp vitals_of(vitals) when is_map(vitals), do: vitals
  defp vitals_of(_character), do: %{}

  defp qi_of(vitals) when is_map(vitals), do: Map.get(vitals, :qi, 0)
  defp qi_of(_vitals), do: 0

  defp neili_of(vitals) when is_map(vitals), do: Map.get(vitals, :neili, 0)
  defp neili_of(_vitals), do: 0
end
