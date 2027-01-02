defmodule Kantele.Combat.Skills.LiuxingChui do
  @moduledoc """
  武学实装「liuxing-chui」（源 liuxing-chui.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/liuxing_chui/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N一招「星光灿烂」，$w连连闪动，攻向$n的$l",
      "force" => 120,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 10,
      "damage" => 2,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "星光灿烂"
    },
    %{
      "action" => "$N一招「流星赶月」，$w气势如虹，击向$n的$l",
      "force" => 140,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 12,
      "damage" => 5,
      "lvl" => 20,
      "damage_type" => "瘀伤",
      "skill_name" => "流星赶月"
    },
    %{
      "action" => "$N身影飘动，一招「星过长空」，$w快速砸向$n的$l",
      "force" => 150,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 16,
      "damage" => 15,
      "lvl" => 40,
      "damage_type" => "瘀伤",
      "skill_name" => "星过长空"
    },
    %{
      "action" => "$N一招「群星闪烁」，$w数分数合，$n只觉无处躲避",
      "force" => 160,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 18,
      "damage" => 30,
      "lvl" => 60,
      "damage_type" => "瘀伤",
      "skill_name" => "群星闪烁"
    },
    %{
      "action" => "$N突然猛跨两步，$w陡出，迅如崩雷，一招「流星火雨」击向$n的前胸",
      "force" => 220,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 22,
      "damage" => 50,
      "lvl" => 100,
      "damage_type" => "瘀伤",
      "skill_name" => "流星火雨"
    }
  ]

  @impl true
  def id(), do: "liuxing-chui"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "whip"]

  @impl true
  def practice_cost(), do: %{qi: 36, neili: 18}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 30 ->
        {:error, "你的内力不够练流星锤法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 liuxing-chui.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) and Skill.wielded_skill_type(character) != "whip" ->
        {:error, "练流星锤的武器不对呀。\n"}

      Stats.skill(stats, "force") < 50 ->
        {:error, "你的内功火候不够，无法练流星锤法。\n"}

      not is_nil(max_neili) and max_neili < 150 ->
        {:error, "你的内力太弱，无法练流星锤法。\n"}

      Stats.skill(stats, "whip") < 50 ->
        {:error, "你的基本鞭法火候太浅。\n"}

      Stats.skill(stats, "whip") < lvl ->
        {:error, "你的基本鞭法水平有限，无法领会更高深的流星锤法。\n"}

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

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
