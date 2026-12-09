defmodule Kantele.Combat.Skills.JiashaFumogong do
  @moduledoc """
  武学实装「jiasha-fumogong」（源 jiasha-fumogong.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/jiasha_fumogong/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N左手虚按，右腿使一招「一步等天」，向$n的$l踢去",
      "force" => 70,
      "attack" => 30,
      "parry" => 99,
      "dodge" => 42,
      "damage" => 22,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "一步等天"
    },
    %{
      "action" => "$N左手虚出，右手使一招「袈裟拦雀」，向$n的$l袭去",
      "force" => 85,
      "attack" => 40,
      "parry" => 102,
      "dodge" => 81,
      "damage" => 42,
      "lvl" => 30,
      "damage_type" => "瘀伤",
      "skill_name" => "袈裟拦雀"
    },
    %{
      "action" => "$N使一招「直冲拳」，左手回撤，有拳向$n的$l直击而去",
      "force" => 100,
      "attack" => 50,
      "parry" => 105,
      "dodge" => 88,
      "damage" => 44,
      "lvl" => 140,
      "damage_type" => "瘀伤",
      "skill_name" => "直冲拳"
    },
    %{
      "action" => "$N忽地分开右手上左手下，一招「双风贯耳」，向$n的$l和面门打去",
      "force" => 125,
      "attack" => 30,
      "parry" => 119,
      "dodge" => 86,
      "damage" => 45,
      "lvl" => 160,
      "damage_type" => "瘀伤",
      "skill_name" => "双风贯耳"
    },
    %{
      "action" => "$N左手由胸前向下，右臂微曲，使一招「伏魔式」，向$n的$l推去",
      "force" => 150,
      "attack" => 56,
      "parry" => 115,
      "dodge" => 94,
      "damage" => 52,
      "lvl" => 180,
      "damage_type" => "瘀伤",
      "skill_name" => "伏魔式"
    },
    %{
      "action" => "$N双手回收，一式「反云手」，向$n的$l推去",
      "force" => 185,
      "attack" => 54,
      "parry" => 122,
      "dodge" => 102,
      "damage" => 83,
      "lvl" => 200,
      "damage_type" => "瘀伤",
      "skill_name" => "反云手"
    },
    %{
      "action" => "$N身体向后腾出，左手略直，右臂微曲，使一招「镇魔拳」，向$n的$l和面门打去",
      "force" => 215,
      "attack" => 70,
      "parry" => 0,
      "dodge" => 132,
      "damage" => 82,
      "lvl" => 220,
      "damage_type" => "瘀伤",
      "skill_name" => "镇魔拳"
    },
    %{
      "action" => "$N双手伸开，招「镇魂式」，将$n浑身上下都笼罩在重重掌影之中",
      "force" => 260,
      "attack" => 81,
      "parry" => 145,
      "dodge" => 154,
      "damage" => 92,
      "lvl" => 230,
      "damage_type" => "瘀伤",
      "skill_name" => "镇魂式"
    },
    %{
      "action" => "$N双手握拳，左手猛地向前推出，一招「荡魔式」，直奔$n心窝而去",
      "force" => 285,
      "attack" => 90,
      "parry" => 175,
      "dodge" => 166,
      "damage" => 100,
      "lvl" => 240,
      "damage_type" => "瘀伤",
      "skill_name" => "荡魔式"
    },
    %{
      "action" => "$N飞身而起，半空中双拳翻滚而出，一招「降妖伏魔」，一股劲风直逼$n",
      "force" => 340,
      "attack" => 120,
      "parry" => 185,
      "dodge" => 178,
      "damage" => 120,
      "lvl" => 250,
      "damage_type" => "瘀伤",
      "skill_name" => "降妖伏魔"
    }
  ]

  @impl true
  def id(), do: "jiasha-fumogong"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "unarmed"]

  # LPC `hit_ob(me, victim, damage_bonus)`（kungfu/skill/jiasha-fumogong.c:154）
  #
  # 七道门：`damage<150` / 技能<180 / neili<300 / 持主手或副手兵刃 /
  # 映射内功不是 yijinjing / `query_skill_prepared("unarmed")` 不是本技能。
  # 注意最后一项是 **`query_skill_prepared`（预备绝招）**，与
  # `query_skill_prepare()`（组合键）不是同一张表；EX 用 `Fighter.prepared`。
  # 过门：自耗 30 内力 + `(damage-100)/4` 气血创伤 + 文案（LPC 原文「的的」照抄）。
  @impl true
  def hit_ob(attacker, _victim, damage, _factor, _rng) do
    prepared = Map.get(attacker, :prepared) || %{}

    if damage < 150 or Skill.skill_of(attacker, id()) < 180 or
         (Map.get(attacker, :neili) || 0) < 300 or
         is_binary(Map.get(attacker, :weapon_name)) or
         is_binary(Map.get(attacker, :secondary_weapon_name)) or
         Map.get(attacker.mapped || %{}, "force") != "yijinjing" or
         Map.get(prepared, "unarmed") != id() do
      {0, nil}
    else
      {div(damage - 100, 4), "$N内力猛催，突然间一股浑厚无比的的内力透体而入，只听$n一声闷哼！\n", [], %{attacker_neili: 30}}
    end
  end

  @impl true
  def practice_cost(), do: %{qi: 65, neili: 59}

  # LPC `valid_learn(object me)`（源 jiasha-fumogong.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练袈裟伏魔功必须空手。\n"}

      Stats.str(stats) < 30 ->
        {:error, "你先天臂力不足，无法修炼袈裟伏魔功。\n"}

      Stats.skill(stats, "force") < 280 ->
        {:error, "你的内功火候不够，无法学袈裟伏魔功。\n"}

      not is_nil(max_neili) and max_neili < 1800 ->
        {:error, "你的内力太弱，无法练袈裟伏魔功。\n"}

      Stats.skill(stats, "ruying-suixingtui") < 160 ->
        {:error, "你的如影随形腿火候不够，无法学袈裟伏魔功。\n"}

      Stats.skill(stats, "unarmed") < 120 ->
        {:error, "你的基本拳脚火候不够，无法学袈裟伏魔功。\n"}

      Stats.skill(stats, "unarmed") < lvl ->
        {:error, "你的基本拳脚水平有限，无法领会更高深的袈裟伏魔功。\n"}

      Stats.skill(stats, "ruying-suixingtui") < lvl ->
        {:error, "你的如影随形腿水平有限，无法领会更高深的袈裟伏魔功。\n"}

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
      "zhe" => Kantele.Combat.Skills.Performs.JiashaFumogong.Zhe
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练袈裟伏魔功必须空手。\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够练袈裟伏魔功。\n"}

      true ->
        :ok
    end
  end
end
