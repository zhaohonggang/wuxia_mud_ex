defmodule Kantele.Combat.Skills.KongmingQuan do
  @moduledoc """
  武学实装「kongming-quan」（源 kongming-quan.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：perform_action_file, practice_skill, query_effect_parry
  - perform/exert 路由骨架见 tmp/perf_out/kongming_quan/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `kongming-quan.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 空明拳之极意 ",
    "lvl" => 200,
    "skill_name" => "极意",
    "damage_type" => "瘀伤"
  }

  @actions [
    %{
      "action" => "$N使一招「空屋住人」，双手轻飘飘地箍向$n$l",
      "force" => 250,
      "attack" => 55,
      "parry" => 60,
      "dodge" => 70,
      "damage" => 10,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N左掌一平，右掌一伸，一招「空碗盛饭」直拍$n的$l",
      "force" => 270,
      "attack" => 60,
      "parry" => 80,
      "dodge" => 80,
      "damage" => 15,
      "lvl" => 30,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N身形绕$n一转，双手上撩,一招「空钵装水」击向$n$l",
      "force" => 300,
      "attack" => 75,
      "parry" => 100,
      "dodge" => 100,
      "damage" => 20,
      "lvl" => 60,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N左掌一按，右掌一挥,一招「虚怀若谷」拍向$n的$l",
      "force" => 320,
      "attack" => 75,
      "parry" => 100,
      "dodge" => 110,
      "damage" => 25,
      "lvl" => 90,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N使一招「空山鸟语」，$n的$l已围在$N的重重掌影之下",
      "force" => 340,
      "attack" => 80,
      "parry" => 120,
      "dodge" => 130,
      "damage" => 30,
      "lvl" => 120,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N神色一敛，使出「我心空明」，围绕$n的$l接连出掌",
      "force" => 370,
      "attack" => 85,
      "parry" => 130,
      "dodge" => 140,
      "damage" => 40,
      "lvl" => 150,
      "damage_type" => "瘀伤"
    }
  ]

  @impl true
  def id(), do: "kongming-quan"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "unarmed"]

  @impl true
  def practice_cost(), do: %{qi: 50, neili: 60}

  @impl true
  def practice_check(character) do
    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练空明拳必须空手。\n"}

      character.meta.vitals.qi < 60 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够了。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 kongming-quan.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练空明拳必须空手。\n"}

      not is_nil(max_neili) and max_neili < 1500 ->
        {:error, "你的内力太弱，无法练空明拳。\n"}

      Stats.skill(stats, "force") < 150 ->
        {:error, "你的内功火候不够，无法练空明拳。\n"}

      Stats.skill(stats, "unarmed") < 120 ->
        {:error, "你的基本拳脚火候不够，无法练空明拳。\n"}

      Stats.skill(stats, "unarmed") < lvl ->
        {:error, "你的基本拳脚水平有限，无法领会更高深的空明拳。\n"}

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
    level = Stats.skill(stats, "kongming-quan")

    cond do
      level < 80 -> 0
      level < 200 -> 50
      level < 280 -> 80
      level < 350 -> 100
      true -> 120
    end
  end

  def query_effect_parry(_), do: 0

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "末式「极意」的静态部分（动态数值需角色上下文，见 `query_action/3`）"
  def ultimate(), do: @ultimate

  # LPC `query_action(object me, object weapon)` 末式按 me 的武学等级实时生成数值
  @impl true
  def query_action(level, rng, attacker) do
    Skill.pick_action_with_ultimate(
      @actions,
      level,
      attacker,
      @ultimate,
      &ultimate_values/2,
      rng
    )
  end

  # LPC：
  #   force  = query_skill("force")/2   + random(query_skill("force"))
  #   attack = query_skill("unarmed")/4     + random(query_skill("unarmed")/2)
  #   dodge  = query_skill("dodge")/4   + random(query_skill("force")/3)
  #   parry  = query_skill("parry")/4   + random(query_skill("parry")/3)
  #   damage = query_skill("force")/3   + random(query_skill("unarmed")/3)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "unarmed")
    dodge = Skill.skill_of(attacker, "dodge")
    parry = Skill.skill_of(attacker, "parry")
    r = &Skill.lpc_random(rng, &1)

    %{
      "force" => div(force, 2) + r.(force),
      "attack" => div(atk, 4) + r.(div(atk, 2)),
      "dodge" => div(dodge, 4) + r.(div(force, 3)),
      "parry" => div(parry, 4) + r.(div(parry, 3)),
      "damage" => div(force, 3) + r.(div(atk, 3))
    }
  end

  @impl true
  def valid_damage(attacker, victim, damage, _action, rng) do
    kongming = Map.get(victim.skills, "kongming-quan", 0)

    if kongming < 100 or not is_nil(victim.weapon_name) or not is_nil(attacker.weapon_name) do
      {damage, nil}
    else
      ap = Map.get(attacker.skills, "force", 0)
      dp = div(Map.get(victim.skills, "unarmed", 0), 2) + kongming

      if div(ap, 2) + rng.(max(ap, 1)) - 1 < dp do
        {0, kongming_msg(rng)}
      else
        {damage, nil}
      end
    end
  end

  defp kongming_msg(rng) do
    case rng.(2) - 1 do
      0 -> "$n双臂一格，$N登时觉得自己的力道全然落空。\n"
      _ -> "$n随意格挡，让$N只觉得自己全然捕捉不到$n的力道。\n"
    end
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @doc "当前等级对应的最高招式名（query_skill_name）"
  def query_skill_name(level), do: Kantele.Combat.Skill.skill_name_from(actions(), level)

  @impl true
  def perform_list() do
    %{
      "kong" => Kantele.Combat.Skills.Performs.KongmingQuan.Kong,
      "ruo" => Kantele.Combat.Skills.Performs.KongmingQuan.Ruo
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
