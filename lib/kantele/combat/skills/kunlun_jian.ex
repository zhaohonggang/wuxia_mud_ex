defmodule Kantele.Combat.Skills.KunlunJian do
  @moduledoc """
  武学实装「kunlun-jian」（源 kunlun-jian.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/kunlun_jian/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N使一式「峭壁断云」，手中$w疾挥而下，幻出一道孤光刺向$n的$l",
      "force" => 90,
      "attack" => 30,
      "parry" => 25,
      "dodge" => 10,
      "damage" => 25,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "峭壁断云"
    },
    %{
      "action" => "$N错步上前，一招「无声无色」，剑意若有若无，$w淡淡刺向$n的$l",
      "force" => 140,
      "attack" => 60,
      "parry" => 25,
      "dodge" => 25,
      "damage" => 40,
      "lvl" => 40,
      "damage_type" => "刺伤",
      "skill_name" => "无声无色"
    },
    %{
      "action" => "$N一式「西域秋色」，纵身飘开数尺，又猛地错步上前，手中$w疾刺$n的$l",
      "force" => 180,
      "attack" => 60,
      "parry" => 28,
      "dodge" => 25,
      "damage" => 40,
      "lvl" => 80,
      "damage_type" => "刺伤",
      "skill_name" => "西域秋色"
    },
    %{
      "action" => "$N纵身轻轻跃起，一式「雪融昆仑」，剑光如雨点般的洒向$n",
      "force" => 220,
      "attack" => 75,
      "parry" => 35,
      "dodge" => 20,
      "damage" => 60,
      "lvl" => 120,
      "damage_type" => "刺伤",
      "skill_name" => "雪融昆仑"
    },
    %{
      "action" => "$N手中$w剑芒吞吐，挥洒而出，一式「大漠驼铃」，对准$n的$l直直刺出",
      "force" => 260,
      "attack" => 90,
      "parry" => 50,
      "dodge" => 25,
      "damage" => 70,
      "lvl" => 160,
      "damage_type" => "刺伤",
      "skill_name" => "大漠驼铃"
    },
    %{
      "action" => "$N大喝一声，$w逼出丈许剑芒刺向$n，正是一式「群山叠影」，欲求与$n同亡",
      "force" => 285,
      "attack" => 97,
      "parry" => 48,
      "dodge" => 31,
      "damage" => 73,
      "lvl" => 200,
      "damage_type" => "刺伤",
      "skill_name" => "群山叠影"
    }
  ]

  @impl true
  def id(), do: "kunlun-jian"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "sword"]

  @impl true
  def practice_cost(), do: %{qi: 100, neili: 55}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 120 ->
        {:error, "你的体力不够练昆仑剑法。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够练昆仑剑法。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 kunlun-jian.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      not is_nil(max_neili) and max_neili < 1000 ->
        {:error, "你的内力修为不够，无法学习昆仑剑法。\n"}

      Stats.skill(stats, "force") < 60 ->
        {:error, "你的内功火候太浅，无法学习昆仑剑法。\n"}

      Stats.skill(stats, "sword") < 60 ->
        {:error, "你的基本剑法火候太浅，无法学习昆仑剑法。\n"}

      Stats.skill(stats, "sword") < lvl ->
        {:error, "你的基本剑法水平有限，无法领会更高深的昆仑剑法。\n"}

      true ->
        :ok
    end
  end

  # LPC `hit_ob(me, victim, damage_bonus)`（kungfu/skill/kunlun-jian.c）：
  #   damage<120 || lvl<160 || random(2) || neili<500 || mapped sword != 昆仑剑 → 0
  #   lvl/2 + random(lvl) > 对手 parry 时：
  #     弹琴技法<200 → 自耗 80、追加 damage/2 气血创伤；
  #     琴艺大成 → 自耗 60、追加 damage/2 + random(弹琴/2) 的**精神**创伤。
  @impl true
  def hit_ob(attacker, victim, damage, _factor, rng) do
    lvl = Skill.skill_of(attacker, id())
    mapped = Map.get(attacker, :mapped) || %{}

    if damage < 120 or lvl < 160 or Skill.lpc_random(rng, 2) == 1 or
         (Map.get(attacker, :neili) || 0) < 500 or Map.get(mapped, "sword") != id() do
      {0, nil}
    else
      if div(lvl, 2) + Skill.lpc_random(rng, lvl) > Skill.skill_of(victim, "parry") do
        weapon = Map.get(attacker, :weapon_name) || ""
        tanqin = Skill.skill_of(attacker, "tanqin-jifa")

        if tanqin < 200 do
          {div(damage, 2),
           "$N手中#{weapon}犹如神助，从天而下，威不可挡地劈向$n，气势恢弘之极。\n", [],
           %{attacker_neili: 80}}
        else
          jing_wound = div(damage, 2) + Skill.lpc_random(rng, div(tanqin, 2))

          {0, "$N手中#{weapon}犹如神助，伴随渺渺琴音，不可挡地劈向$n，气势恢弘之极。\n", [],
           %{attacker_neili: 60, victim_jing_wound: jing_wound}}
        end
      else
        {0, nil}
      end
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
      "fanyin" => Kantele.Combat.Skills.Performs.KunlunJian.Fanyin
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
