defmodule Kantele.Combat.Skills.XiaoyaoJian do
  @moduledoc """
  武学实装「xiaoyao-jian」（源 xiaoyao-jian.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/xiaoyao_jian/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N一招「落叶飘飘」，$w似幻作无数道银索，四面八方的罩向$n",
      "force" => 110,
      "attack" => 35,
      "parry" => -25,
      "dodge" => -20,
      "damage" => 43,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "落叶飘飘"
    },
    %{
      "action" => "$N一招「水中浮萍」，剑锋乱指，攻向$n，$n根本不能分辩$w的来路",
      "force" => 155,
      "attack" => 43,
      "parry" => -34,
      "dodge" => -25,
      "damage" => 51,
      "lvl" => 20,
      "damage_type" => "刺伤",
      "skill_name" => "中浮萍"
    },
    %{
      "action" => "$N使出「飘然直去」，$w幻一条飞练，带着一股寒气划向$n的$l",
      "force" => 178,
      "attack" => 48,
      "parry" => -24,
      "dodge" => -28,
      "damage" => 62,
      "lvl" => 40,
      "damage_type" => "刺伤",
      "skill_name" => "飘然直去"
    },
    %{
      "action" => "$N身子向上弹起，左手下指，一招「千里不留行」，右手$w带着一团剑花，逼向$n的$l",
      "force" => 211,
      "attack" => 53,
      "parry" => -24,
      "dodge" => -22,
      "damage" => 84,
      "lvl" => 60,
      "damage_type" => "刺伤",
      "skill_name" => "千里不留行"
    },
    %{
      "action" => "$N一招「拂衣抹剑」，左脚跃步落地，右手$w幻成一条雪白的瀑布，扫向$n的$l",
      "force" => 238,
      "attack" => 69,
      "parry" => -35,
      "dodge" => -28,
      "damage" => 95,
      "lvl" => 80,
      "damage_type" => "刺伤",
      "skill_name" => "拂衣抹剑"
    },
    %{
      "action" => "$N右腿半屈般蹲，$w平指，一招「仙人何去」，剑尖无声无色的慢慢的刺向$n的$l",
      "force" => 268,
      "attack" => 73,
      "parry" => -15,
      "dodge" => -38,
      "damage" => 110,
      "lvl" => 100,
      "damage_type" => "刺伤",
      "skill_name" => "仙人何去"
    },
    %{
      "action" => "$N一招「梦里看剑」，剑锋乱指，攻向$n，$n根本不能分辩$w的来路",
      "force" => 255,
      "attack" => 71,
      "parry" => -24,
      "dodge" => -25,
      "damage" => 108,
      "lvl" => 120,
      "damage_type" => "刺伤",
      "skill_name" => "梦里看剑"
    },
    %{
      "action" => "$N使出「深山空谷」，$w幻一条飞练，带着一股寒气划向$n的$l",
      "force" => 270,
      "attack" => 78,
      "parry" => -19,
      "dodge" => -18,
      "damage" => 123,
      "lvl" => 140,
      "damage_type" => "刺伤",
      "skill_name" => "深山空谷"
    },
    %{
      "action" => "$N身子向上弹起，左手下指，一招「群仙聚会」，右手$w带着一团剑花，逼向$n的$l",
      "force" => 291,
      "attack" => 103,
      "parry" => -28,
      "dodge" => -23,
      "damage" => 141,
      "lvl" => 160,
      "damage_type" => "刺伤",
      "skill_name" => "群仙聚会"
    },
    %{
      "action" => "$N一招「飘飘不定」，左脚跃步落地，右手$w幻成一条雪白的瀑布，扫向$n的$l",
      "force" => 283,
      "attack" => 91,
      "parry" => -25,
      "dodge" => -22,
      "damage" => 155,
      "lvl" => 180,
      "damage_type" => "刺伤",
      "skill_name" => "飘飘不定"
    },
    %{
      "action" => "$N右腿半屈般蹲，$w平指，一招「千山万水」，剑尖无声无色的慢慢的刺向$n的$l",
      "force" => 300,
      "attack" => 97,
      "parry" => -37,
      "dodge" => -28,
      "damage" => 158,
      "lvl" => 200,
      "damage_type" => "刺伤",
      "skill_name" => "千山万水"
    },
    %{
      "action" => "$N一招「去留人间」，$w在$n的周身飞舞，令$n眼花缭乱，剑身在半空中突然停住刺向$n的$l",
      "force" => 328,
      "attack" => 118,
      "parry" => -27,
      "dodge" => -25,
      "damage" => 170,
      "lvl" => 220,
      "damage_type" => "刺伤",
      "skill_name" => "去留人间"
    }
  ]

  @impl true
  def id(), do: "xiaoyao-jian"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "sword"]

  @impl true
  def practice_cost(), do: %{qi: 0, neili: 82}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 60 ->
        {:error, "你的体力目前没有办法练习逍遥剑法。\n"}

      character.meta.vitals.neili < 90 ->
        {:error, "你的内力不够，无法练习逍遥剑法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 xiaoyao-jian.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Stats.int(stats) < 30 ->
        {:error, "你先天悟性不足，无法领悟逍遥剑法。\n"}

      not is_nil(max_neili) and max_neili < 2500 ->
        {:error, "你的内力修为不够，无法学习逍遥剑法。\n"}

      Stats.skill(stats, "force") < 120 ->
        {:error, "你的基本内功火候太浅，无法学习逍遥剑法。\n"}

      Stats.skill(stats, "dodge") < 120 ->
        {:error, "你的基本内功火候太浅，无法学习逍遥剑法。\n"}

      Stats.skill(stats, "sword") < 120 ->
        {:error, "你的基本剑法火候不够，无法学习逍遥剑法。\n"}

      Stats.skill(stats, "sword") < lvl ->
        {:error, "你的基本剑法水平有限，无法领会更高深的逍遥剑法。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc """
  命中回调（LPC `hit_ob`）
  
  门槛：`skill >= 130` / `skill / 2 + random(skill) >= 对方 dodge` /
  自身 neili >= 150 / 自身 dodge >= 180 / 自身 force >= 150 / 对方未 busy。
  命中则自耗内力 80、对方 `start_busy(2 + random(skill / 30))`。
  
  LPC 末尾 `return 1` 在 combatd 里是 `damage += 1`，此处以
  `plain_damage: 1` 等价表达。
  """
  @impl true
  def hit_ob(attacker, victim, damage_bonus, _factor, rng) do
    skill = Map.get(attacker.skills, "xiaoyao-jian", 0)
    neili = Map.get(attacker, :neili, 0)
    my_dodge = Map.get(attacker.skills, "dodge", 0)
    my_force = Map.get(attacker.skills, "force", 0)
    victim_dodge = Map.get(victim.skills, "dodge", 0)

    cond do
      skill < 130 ->
        {0, nil}

      div(skill, 2) + Skill.lpc_random(rng, skill) < victim_dodge ->
        {0, nil}

      neili < 150 ->
        {0, nil}

      my_dodge < 180 ->
        {0, nil}

      my_force < 150 ->
        {0, nil}

      Map.get(victim, :busy, 0) > 0 ->
        {0, nil}

      true ->
        rounds = 2 + Skill.lpc_random(rng, div(skill, 30))

        {0, "\n$N右手$w猛然旋转，剑光突现，刹那间已将$n退路全部封死。\n", [{"busy", %{"rounds" => rounds}}],
         %{attacker_neili: 80, plain_damage: 1}}
    end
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
      "fei" => Kantele.Combat.Skills.Performs.XiaoyaoJian.Fei,
      "kuai" => Kantele.Combat.Skills.Performs.XiaoyaoJian.Kuai,
      "qi" => Kantele.Combat.Skills.Performs.XiaoyaoJian.Qi
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
