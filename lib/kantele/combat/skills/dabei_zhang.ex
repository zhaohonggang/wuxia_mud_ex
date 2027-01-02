defmodule Kantele.Combat.Skills.DabeiZhang do
  @moduledoc """
  武学实装「dabei-zhang」（源 dabei-zhang.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/dabei_zhang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N身形急晃，施出大悲掌「",
      "force" => 180,
      "attack" => 23,
      "parry" => 17,
      "dodge" => 25,
      "damage" => 19,
      "lvl" => 0,
      "damage_type" => "内伤",
      "skill_name" => "浪涛势"
    },
    %{
      "action" => "$N一招「",
      "force" => 240,
      "attack" => 41,
      "parry" => 27,
      "dodge" => 25,
      "damage" => 25,
      "lvl" => 30,
      "damage_type" => "内伤",
      "skill_name" => "深渊势"
    },
    %{
      "action" => "$N平掌为刀施展「",
      "force" => 330,
      "attack" => 58,
      "parry" => 35,
      "dodge" => 36,
      "damage" => 39,
      "lvl" => 60,
      "damage_type" => "内伤",
      "skill_name" => "鲸吞势"
    },
    %{
      "action" => "$N反转右掌陡然施一招「",
      "force" => 410,
      "attack" => 96,
      "parry" => 62,
      "dodge" => 81,
      "damage" => 53,
      "lvl" => 90,
      "damage_type" => "内伤",
      "skill_name" => "破穹势"
    },
    %{
      "action" => "$N手腕一翻，挥出一道无比凌厉的掌劲直斩$n，正是「",
      "force" => 460,
      "attack" => 125,
      "parry" => 47,
      "dodge" => 35,
      "damage" => 78,
      "lvl" => 120,
      "damage_type" => "内伤",
      "skill_name" => "翻海势"
    },
    %{
      "action" => "$N施出「",
      "force" => 520,
      "attack" => 110,
      "parry" => 40,
      "dodge" => 45,
      "damage" => 85,
      "lvl" => 150,
      "damage_type" => "内伤",
      "skill_name" => "滔天势"
    }
  ]

  @impl true
  def id(), do: "dabei-zhang"

  # LPC hit_ob：damage_bonus>=100 且 random(force) > 对手 force/2 时追加创伤并逼退
  @impl true
  def hit_ob(attacker, victim, damage_bonus, _factor, rng) do
    ap = Map.get(attacker.skills, "force", 0)
    dp = div(Map.get(victim.skills, "force", 0), 2)

    if damage_bonus >= 100 and rng.(max(ap, 1)) - 1 > dp do
      {div(damage_bonus - 100, 2), "只听「呼」的一声，$N掌锋划过，顿时将$n硬生生逼退数步！\n"}
    else
      {0, nil}
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  @impl true
  def practice_cost(), do: %{qi: 80, neili: 80}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练大悲神掌必须空手。\n"}

      character.meta.vitals.qi < 100 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 100 ->
        {:error, "你的内力不够练大悲神掌。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 dabei-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练大悲神掌必须空手。\n"}

      Stats.skill(stats, "force") < 240 ->
        {:error, "你的内功火候不够，无法练习大悲神掌。\n"}

      not is_nil(max_neili) and max_neili < 2500 ->
        {:error, "你的内力太弱，无法练习大悲神掌。\n"}

      Stats.skill(stats, "strike") < 180 ->
        {:error, "你的基本掌法火候不够，无法练习大悲神掌。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法水平有限，无法领会更高深的大悲神掌。\n"}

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
      "bei" => Kantele.Combat.Skills.Performs.DabeiZhang.Bei
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
