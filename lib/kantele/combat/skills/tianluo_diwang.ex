defmodule Kantele.Combat.Skills.TianluoDiwang do
  @moduledoc """
  武学实装「tianluo-diwang」（源 tianluo-diwang.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, query_effect_parry, valid_combine
  - perform/exert 路由骨架见 tmp/perf_out/tianluo_diwang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N左掌划一半圆，右掌划出另一半圆，呈合拢之势，疾拍$n的胸前大穴",
      "force" => 160,
      "attack" => 10,
      "parry" => 10,
      "dodge" => 10,
      "damage" => 10,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N左掌护胸，右拳凝劲后发，深吸一口气，缓缓推向$n的$l",
      "force" => 195,
      "attack" => 20,
      "parry" => 25,
      "dodge" => 15,
      "damage" => 15,
      "lvl" => 30,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N纵身向前扑去，一下急冲疾缩，就在两臂将合未合之际，双手抱向$n的$l",
      "force" => 230,
      "attack" => 30,
      "parry" => 30,
      "dodge" => 20,
      "damage" => 32,
      "lvl" => 60,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N两掌上下护胸，掌势突然一变，骤然化为满天掌雨，攻向$n",
      "force" => 260,
      "attack" => 40,
      "parry" => 40,
      "dodge" => 20,
      "damage" => 40,
      "lvl" => 90,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N长袖挥处，两股袖风扑出，$n只觉得密不透风，周身都是掌印，怎么也闪躲不开",
      "force" => 270,
      "attack" => 50,
      "parry" => 55,
      "dodge" => 35,
      "damage" => 65,
      "lvl" => 120,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N双臂飞舞，两只手掌宛似化成了千手千掌，任$n如何跃腾闪躲，始终飞不出",
      "force" => 300,
      "attack" => 65,
      "parry" => 70,
      "dodge" => 40,
      "damage" => 80,
      "lvl" => 150,
      "damage_type" => "瘀伤"
    }
  ]

  @impl true
  def id(), do: "tianluo-diwang"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  @impl true
  def practice_cost(), do: %{qi: 50, neili: 35}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 60 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 50 ->
        {:error, "你的内力不够了。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 tianluo-diwang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "你必须空手方能练习天罗地网掌。\n"}

      Stats.skill(stats, "force") < 80 ->
        {:error, "你的内功基础不够，无法修习天罗地网掌。\n"}

      Stats.skill(stats, "strike") < 40 ->
        {:error, "你的基本掌法水平太低，无法研习天罗地网掌。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法水平水平有限，无法研习更高深的天罗地网掌。\n"}

      true ->
        :ok
    end
  end

  # LPC query_effect_parry：持械时直接返回 0（空手专属）。
  @impl true
  def query_effect_parry(%{weapon_name: name})
      when is_binary(name) and name != "",
      do: 0

  def query_effect_parry(stats) when is_map(stats) do
    level = Stats.skill(stats, "tianluo-diwang")

    cond do
      level < 60 -> 0
      level < 160 -> 40
      level < 240 -> 60
      level < 320 -> 80
      true -> 100
    end
  end

  def query_effect_parry(_), do: 0

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @impl true
  def valid_damage(attacker, victim, damage, _action, rng) do
    tianluo = Map.get(victim.skills, "tianluo-diwang", 0)

    if tianluo < 100 or not is_nil(victim.weapon_name) do
      {damage, nil}
    else
      mp = Map.get(attacker.skills, "count", 0)
      ap = Map.get(attacker.skills, "force", 0) + mp
      dp = div(Map.get(victim.skills, "parry", 0), 2) + tianluo

      if div(ap, 2) + rng.(max(ap, 1)) - 1 < dp do
        {0, tianluo_msg(rng)}
      else
        {damage, nil}
      end
    end
  end

  defp tianluo_msg(rng) do
    case rng.(2) - 1 do
      0 -> "$n双臂飞舞，似有千掌拍出，密不透风，竟将$N的攻势化解。\n"
      _ -> "$n掌势突然一变，骤然化为满天掌雨，护于胸前，$N竟无从攻击。\n"
    end
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def perform_list() do
    %{
      "wang" => Kantele.Combat.Skills.Performs.TianluoDiwang.Wang
    }
  end
end
