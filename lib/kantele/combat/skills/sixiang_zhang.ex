defmodule Kantele.Combat.Skills.SixiangZhang do
  @moduledoc """
  武学实装「sixiang-zhang」（源 sixiang-zhang.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/sixiang_zhang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N划身错步，一式「逆流捧沙」，双掌内拢外托，攻向$n的左肩",
      "force" => 70,
      "attack" => 5,
      "parry" => 38,
      "dodge" => 38,
      "damage" => 1,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "逆流捧沙"
    },
    %{
      "action" => "$N一式「雷洞霹雳」，双掌以迅雷不及掩耳之势，劈向$n的两额太阳穴",
      "force" => 95,
      "attack" => 8,
      "parry" => 43,
      "dodge" => 43,
      "damage" => 4,
      "lvl" => 30,
      "damage_type" => "瘀伤",
      "skill_name" => "雷洞霹雳"
    },
    %{
      "action" => "$N使一式「摘星换斗」，劲气弥漫，双掌如轮，一环环向$n的后背斫去",
      "force" => 120,
      "attack" => 13,
      "parry" => 51,
      "dodge" => 51,
      "damage" => 8,
      "lvl" => 60,
      "damage_type" => "瘀伤",
      "skill_name" => "摘星换斗"
    },
    %{
      "action" => "$N一式「梵心降魔」，双掌似让非让，似顶非顶，气浪如急流般使$n陷身其中",
      "force" => 140,
      "attack" => 15,
      "parry" => 65,
      "dodge" => 65,
      "damage" => 12,
      "lvl" => 100,
      "damage_type" => "瘀伤",
      "skill_name" => "梵心降魔"
    }
  ]

  @impl true
  def id(), do: "sixiang-zhang"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  @impl true
  def practice_cost(), do: %{qi: 20, neili: 40}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的内力不够练习四象掌法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 sixiang-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练四象掌法必须空手。\n"}

      Stats.skill(stats, "force") < 20 ->
        {:error, "你的内功火候不够，不能练四象掌法。\n"}

      not is_nil(max_neili) and max_neili < 50 ->
        {:error, "你的内力太弱，无法练四象掌法。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法太差，无法领会更高深的四象掌法。\n"}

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
      "xing" => Kantele.Combat.Skills.Performs.SixiangZhang.Xing
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
