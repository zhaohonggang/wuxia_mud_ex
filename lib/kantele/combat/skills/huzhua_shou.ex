defmodule Kantele.Combat.Skills.HuzhuaShou do
  @moduledoc """
  武学实装「huzhua-shou」（源 huzhua-shou.c，由 translate_skill.exs 生成）

  已自动化：静态招式 8 式、valid_enable、practice_cost、perform_list。
  已迁移：`valid_learn` 与 `practice_check`（空手 / qi >= 70 / neili >= 80，
  LPC 原文案）。perform_action_file 由 `perform_list/0` 的 `juehu` 映射承接。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "在呼呼风声中，$N使一招「虎口夺食」，双手如钩如戢，插向$n的$l",
      "force" => 100,
      "attack" => 28,
      "parry" => 0,
      "dodge" => 17,
      "damage" => 13,
      "lvl" => 0,
      "damage_type" => "抓伤",
      "skill_name" => "虎口夺食"
    },
    %{
      "action" => "$N身形一跃，费神扑上，使出一招「饿虎扑食」，右手直直抓向$n的$l",
      "force" => 130,
      "attack" => 35,
      "parry" => 5,
      "dodge" => 20,
      "damage" => 20,
      "lvl" => 10,
      "damage_type" => "抓伤",
      "skill_name" => "饿虎扑食"
    },
    %{
      "action" => "$N双手平伸，十指微微上下抖动，一招「山崩地裂」打向$n的$l",
      "force" => 160,
      "attack" => 39,
      "parry" => 10,
      "dodge" => 32,
      "damage" => 25,
      "lvl" => 20,
      "damage_type" => "抓伤",
      "skill_name" => "山崩地裂"
    },
    %{
      "action" => "$N使出一招「夜黑风高」，悄无声息的游走至$n身前，猛的一爪奋力抓向$n的$l",
      "force" => 172,
      "attack" => 42,
      "parry" => 19,
      "dodge" => 38,
      "damage" => 29,
      "lvl" => 40,
      "damage_type" => "抓伤",
      "skill_name" => "夜黑风高"
    },
    %{
      "action" => "$N双手平提胸前，左手护住面门，一招「损筋断骨」右手推向$n的$l",
      "force" => 187,
      "attack" => 45,
      "parry" => 21,
      "dodge" => 41,
      "damage" => 33,
      "lvl" => 60,
      "damage_type" => "抓伤",
      "skill_name" => "损筋断骨"
    },
    %{
      "action" => "$N使出「恶林虎啸」，低喝一声，双手化掌为爪，一前一后抓向$n的$l",
      "force" => 203,
      "attack" => 51,
      "parry" => 22,
      "dodge" => 49,
      "damage" => 36,
      "lvl" => 80,
      "damage_type" => "抓伤",
      "skill_name" => "恶林虎啸"
    },
    %{
      "action" => "$N右腿斜插$n二腿之间，一招「虎爪绝户」，上手取目，下手反勾$n的裆部",
      "force" => 245,
      "attack" => 56,
      "parry" => 27,
      "dodge" => 53,
      "damage" => 41,
      "lvl" => 100,
      "damage_type" => "抓伤",
      "skill_name" => "虎爪绝户"
    },
    %{
      "action" => "$N使出「困兽犹斗」，双爪如狂风骤雨般对准$n的$l连续抓出",
      "force" => 270,
      "attack" => 61,
      "parry" => 38,
      "dodge" => 58,
      "damage" => 45,
      "lvl" => 120,
      "damage_type" => "抓伤",
      "skill_name" => "困兽犹斗"
    }
  ]

  @impl true
  def id(), do: "huzhua-shou"

  @impl true
  def valid_enable(usage), do: usage in ["claw", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 60, neili: 69}

  # LPC `valid_learn(object me)`（源 huzhua-shou.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练虎抓绝户手必须空手。\n"}

      Stats.skill(stats, "force") < 50 ->
        {:error, "你的内功火候不够，无法学虎抓绝户手。\n"}

      not is_nil(max_neili) and max_neili < 250 ->
        {:error, "你的内力太弱，无法练虎抓绝户手。\n"}

      Stats.skill(stats, "claw") < 30 ->
        {:error, "你的基本爪法等级太低，无法学虎抓绝户手。\n"}

      Stats.skill(stats, "claw") < lvl ->
        {:error, "你的基本爪法火候水平有限，无法领会更高深的虎抓绝户手。\n"}

      true ->
        :ok
    end
  end

  # LPC `practice_skill(object me)`：先空手、再 qi、最后 neili，文案逐字保留。
  @impl true
  def practice_check(character) do
    vitals = vitals_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "你必须空手练习！\n"}

      qi_of(vitals) < 70 ->
        {:error, "你的体力太低了。\n"}

      neili_of(vitals) < 80 ->
        {:error, "你的内力不够练虎抓绝户手。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
  @doc "当前等级对应的最高招式名（query_skill_name）"
  def query_skill_name(level) do
    @actions
    |> Enum.reverse()
    |> Enum.find(fn action -> level >= Map.get(action, "lvl", 0) end)
    |> case do
      nil -> nil
      action -> Map.get(action, "skill_name")
    end
  end

  @impl true
  def perform_list() do
    %{
      "juehu" => Kantele.Combat.Skills.Performs.HuzhuaShou.Juehu
    }
  end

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
