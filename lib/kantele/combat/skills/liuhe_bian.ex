defmodule Kantele.Combat.Skills.LiuheBian do
  @moduledoc """
  武学实装「liuhe-bian」（源 liuhe-bian.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/liuhe_bian/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N手中$w斜指，一招「展鞭诀」，反身一顿，一鞭向$n的$l撩去",
      "force" => 20,
      "attack" => 0,
      "parry" => 25,
      "dodge" => 10,
      "damage" => 5,
      "lvl" => 0,
      "damage_type" => "割伤",
      "skill_name" => "展鞭诀"
    },
    %{
      "action" => "$N一招「抹鞭诀」，左右腿虚点，$w一提一收，平刃挥向$n的颈部",
      "force" => 30,
      "attack" => 0,
      "parry" => 40,
      "dodge" => 30,
      "damage" => 10,
      "lvl" => 20,
      "damage_type" => "割伤",
      "skill_name" => "抹鞭诀"
    },
    %{
      "action" => "$N展身虚步，提腰跃落，一招「剁鞭诀」，鞭锋一卷，拦腰斩向$n",
      "force" => 40,
      "attack" => 0,
      "parry" => 45,
      "dodge" => 35,
      "damage" => 15,
      "lvl" => 40,
      "damage_type" => "割伤",
      "skill_name" => "剁鞭诀"
    },
    %{
      "action" => "$N一招「钩鞭诀」，$w大开大阖，自上而下划出一个大弧，笔直劈向$n",
      "force" => 60,
      "attack" => 0,
      "parry" => 45,
      "dodge" => 45,
      "damage" => 20,
      "lvl" => 60,
      "damage_type" => "割伤",
      "skill_name" => "钩鞭诀"
    },
    %{
      "action" => "$N手中$w一沉，一招「砍鞭诀」，双手持刃拦腰反切，砍向$n的胸口",
      "force" => 80,
      "attack" => 0,
      "parry" => 55,
      "dodge" => 50,
      "damage" => 25,
      "lvl" => 80,
      "damage_type" => "割伤",
      "skill_name" => "砍鞭诀"
    },
    %{
      "action" => "$N挥舞$w，使出一招「劈鞭诀」，上劈下撩，左挡右开，齐齐罩向$n",
      "force" => 90,
      "attack" => 0,
      "parry" => 55,
      "dodge" => 65,
      "damage" => 30,
      "lvl" => 100,
      "damage_type" => "割伤",
      "skill_name" => "劈鞭诀"
    },
    %{
      "action" => "$N一招「六合总诀」，左脚跃步落地，$w顺势往前，挟风声劈向$n的$l",
      "force" => 120,
      "attack" => 0,
      "parry" => 85,
      "dodge" => 75,
      "damage" => 35,
      "lvl" => 120,
      "damage_type" => "割伤",
      "skill_name" => "六合总诀"
    },
    %{
      "action" => "$N盘身驻地，一招「六势合一」，挥出一片流光般的鞭影，向$n的全身涌去",
      "force" => 140,
      "attack" => 0,
      "parry" => 90,
      "dodge" => 90,
      "damage" => 40,
      "lvl" => 140,
      "damage_type" => "割伤",
      "skill_name" => "六势合一"
    }
  ]

  @impl true
  def id(), do: "liuhe-bian"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "whip"]

  @impl true
  def practice_cost(), do: %{qi: 45, neili: 43}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "whip" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 60 ->
        {:error, "你的体力不够练六合鞭法。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的内力不够练六合鞭法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 liuhe-bian.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Stats.con(stats) < 28 ->
        {:error, "你的先天根骨暗弱无法修炼六合鞭。\n"}

      not is_nil(max_neili) and max_neili < 2000 ->
        {:error, "你的内力修为不够。\n"}

      Stats.skill(stats, "force") < 180 ->
        {:error, "你的内功火候太浅。\n"}

      Stats.skill(stats, "whip") < 150 ->
        {:error, "你的基本鞭法火候太浅。\n"}

      Stats.skill(stats, "whip") < lvl ->
        {:error, "你的基本鞭法水平有限，无法领会更高深的六合鞭法。\n"}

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
      "lianhuan" => Kantele.Combat.Skills.Performs.LiuheBian.Lianhuan
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
