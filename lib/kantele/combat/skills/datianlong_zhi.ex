defmodule Kantele.Combat.Skills.DatianlongZhi do
  @moduledoc """
  武学实装「datianlong-zhi」（源 datianlong-zhi.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/datianlong_zhi/
  """

  use Kantele.Combat.Skill

  # LPC datianlong-zhi.c: string main_skill() { return "canhe-zhi"; }
  @impl true
  def main_skill, do: "canhe-zhi"


  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N一指点出，这一招「鲤贯龙门」中宫直进，指气将$n压得揣不过气来",
      "force" => 90,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 5,
      "damage" => 15,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "鲤贯龙门"
    },
    %{
      "action" => "$N身形不动，一招「盘龙踞虎」攻出。$n稍一犹豫，$N的中指已刺向自己",
      "force" => 140,
      "attack" => 5,
      "parry" => 5,
      "dodge" => 5,
      "damage" => 20,
      "lvl" => 40,
      "damage_type" => "刺伤",
      "skill_name" => "盘龙踞虎"
    },
    %{
      "action" => "只见$N一转身，正是一式「云龙三现」，一指由胁下穿出，疾刺$n的$l",
      "force" => 155,
      "attack" => 10,
      "parry" => 7,
      "dodge" => 5,
      "damage" => 30,
      "lvl" => 40,
      "damage_type" => "刺伤",
      "skill_name" => "云龙三现"
    },
    %{
      "action" => "只见$N一招「龙腾四海」，十指如穿花蝴蝶一般上下翻飞，全全笼罩$n",
      "force" => 170,
      "attack" => 20,
      "parry" => 11,
      "dodge" => 9,
      "damage" => 40,
      "lvl" => 60,
      "damage_type" => "点穴",
      "skill_name" => "龙腾四海"
    },
    %{
      "action" => "只见$N面带微笑，负手而立，一招「域外天蛟」，$n顿觉一道指力直扑而来",
      "force" => 190,
      "attack" => 30,
      "parry" => 12,
      "dodge" => 10,
      "damage" => 50,
      "lvl" => 80,
      "damage_type" => "刺伤",
      "skill_name" => "域外天蛟"
    },
    %{
      "action" => "忽听$N一声轻叱，一招「天龙神威」，左手划了个半弧，食指闪电般点向$n",
      "force" => 250,
      "attack" => 40,
      "parry" => 23,
      "dodge" => 25,
      "damage" => 57,
      "lvl" => 100,
      "damage_type" => "刺伤",
      "skill_name" => "天龙神威"
    }
  ]

  @impl true
  def id(), do: "datianlong-zhi"

  @impl true
  def valid_enable(usage), do: usage in ["finger", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 55, neili: 51}

  @impl true
  def practice_check(character) do
    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练大天龙指必须空手。\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太低了，无法练大天龙指。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够，无法练大天龙指。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 datianlong-zhi.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Stats.skill(stats, "canhe-zhi") > 0 ->
        {:error, "你已将这种指法融入参合指，不必再分开练习了。\n"}

      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练大天龙指必须空手。\n"}

      Stats.skill(stats, "force") < 120 ->
        {:error, "你的内功火候不够，无法学大天龙指。\n"}

      Stats.skill(stats, "finger") < 80 ->
        {:error, "你的基本指法火候不够，无法学大天龙指。\n"}

      not is_nil(max_neili) and max_neili < 1200 ->
        {:error, "你的内力太弱，无法练大天龙指。\n"}

      Stats.skill(stats, "finger") < lvl ->
        {:error, "你的基本指法太差，无法领会更高深的大天龙指。\n"}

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
