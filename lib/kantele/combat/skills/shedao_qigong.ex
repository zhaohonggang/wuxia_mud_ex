defmodule Kantele.Combat.Skills.ShedaoQigong do
  @moduledoc """
  武学实装「shedao-qigong」（源 shedao-qigong.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/shedao_qigong/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions [
    %{
      "action" => "$N使一招「仙鹤梳翎」手中$w一提，插向$n的$l",
      "force" => 90,
      "attack" => 0,
      "parry" => 40,
      "dodge" => 0,
      "damage" => 25,
      "lvl" => 0,
      "damage_type" => "挫伤",
      "skill_name" => "仙鹤梳翎"
    },
    %{
      "action" => "$N使出「灵蛇出洞」，身形微弓，手中$w倏的向$n的$l戳去",
      "force" => 140,
      "attack" => 0,
      "parry" => 10,
      "dodge" => 20,
      "damage" => 30,
      "lvl" => 30,
      "damage_type" => "刺伤",
      "skill_name" => "灵蛇出洞"
    },
    %{
      "action" => "$N身子微曲，左足反踢，乘势转身，使一招「贵妃回眸」，右手$w已戳向$n$l",
      "force" => 190,
      "attack" => 0,
      "parry" => 20,
      "dodge" => 30,
      "damage" => 40,
      "lvl" => 70,
      "damage_type" => "刺伤",
      "skill_name" => "贵妃回眸"
    },
    %{
      "action" => "$N使一式「飞燕回翔」，背对着$n，右足一勾，顺势在$w上一点，$w陡然向自己咽喉疾射，接着$N身子往下一缩，$w掠过其咽喉，急奔$n急射而来",
      "force" => 230,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 45,
      "damage" => 50,
      "lvl" => 100,
      "damage_type" => "刺伤",
      "skill_name" => "飞燕回翔"
    },
    %{
      "action" => "$N忽的在地上一个筋斗，使一招「小怜横陈」，从$n胯下钻过，手中$w直击$n",
      "force" => 270,
      "attack" => 0,
      "parry" => 30,
      "dodge" => 40,
      "damage" => 55,
      "lvl" => 120,
      "damage_type" => "刺伤",
      "skill_name" => "小怜横陈"
    },
    %{
      "action" => "$N大吼一声，使一招「子胥举鼎」，反手擒拿$n极泉要穴，欲将$n摔倒在地",
      "force" => 330,
      "attack" => 0,
      "parry" => -10,
      "dodge" => 45,
      "damage" => 60,
      "lvl" => 140,
      "damage_type" => "内伤",
      "skill_name" => "子胥举鼎"
    },
    %{
      "action" => "$N双腿一缩，似欲跪拜，一招「鲁达拨柳」左手抓向$n右脚足踝，右手$w直击$n小腹",
      "force" => 370,
      "attack" => 0,
      "parry" => -10,
      "dodge" => 50,
      "damage" => 65,
      "lvl" => 160,
      "damage_type" => "内伤",
      "skill_name" => "鲁达拨柳"
    },
    %{
      "action" => "$N突然一个倒翻筋斗，一招「狄青降龙」，双腿一分，跨在肩头，双掌直击$n",
      "force" => 400,
      "attack" => 0,
      "parry" => 30,
      "dodge" => 70,
      "damage" => 75,
      "lvl" => 180,
      "damage_type" => "内伤",
      "skill_name" => "狄青降龙"
    }
  ]

  @impl true
  def id(), do: "shedao-qigong"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "staff", "sword", "unarmed"]

  @impl true
  def practice_cost(), do: %{qi: 55, neili: 67}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够练蛇岛奇功。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 shedao-qigong.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Stats.skill(stats, "force") < 150 ->
        {:error, "你的内功火候不够，无法学蛇岛奇功.\n"}

      Stats.skill(stats, "shenlong-bashi") < 100 ->
        {:error, "你的神龙八式火候不够，无法学蛇岛奇功。\n"}

      not is_nil(max_neili) and max_neili < 1000 ->
        {:error, "你的内力太弱，无法学蛇岛奇功。\n"}

      Stats.skill(stats, "shenlong-bashi") < lvl ->
        {:error, "你的神龙八式水平有限，无法继续学蛇岛奇功。\n"}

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
      "chang1" => Kantele.Combat.Skills.Performs.ShedaoQigong.Chang1,
      "chang2" => Kantele.Combat.Skills.Performs.ShedaoQigong.Chang2,
      "chang3" => Kantele.Combat.Skills.Performs.ShedaoQigong.Chang3,
      "cui" => Kantele.Combat.Skills.Performs.ShedaoQigong.Cui,
      "fei" => Kantele.Combat.Skills.Performs.ShedaoQigong.Fei,
      "xian" => Kantele.Combat.Skills.Performs.ShedaoQigong.Xian
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
