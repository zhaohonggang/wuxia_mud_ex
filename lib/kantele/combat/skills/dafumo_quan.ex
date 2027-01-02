defmodule Kantele.Combat.Skills.DafumoQuan do
  @moduledoc """
  武学实装「dafumo-quan」（源 dafumo-quan.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, query_effect_parry, valid_damage, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/dafumo_quan/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N使一招「伏魔式」，双手猛地袭向$n$l",
      "force" => 250,
      "attack" => 55,
      "parry" => 60,
      "dodge" => 70,
      "damage" => 20,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N左拳直出，钢劲有力，一招「天玄式」砸$n的$l",
      "force" => 270,
      "attack" => 60,
      "parry" => 80,
      "dodge" => 80,
      "damage" => 35,
      "lvl" => 30,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N左右双拳齐出，风声呼呼，一招「游龙式」击向$n$l",
      "force" => 310,
      "attack" => 75,
      "parry" => 100,
      "dodge" => 100,
      "damage" => 50,
      "lvl" => 60,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N一拳挥出，招式简单之极，但是这招却使得不卑不亢，气势雄浑，一招「魔惊式」拍向$n的$l",
      "force" => 330,
      "attack" => 75,
      "parry" => 100,
      "dodge" => 110,
      "damage" => 55,
      "lvl" => 90,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N使一招「大伏魔式」，$n心中一惊，已被$N双拳笼罩",
      "force" => 350,
      "attack" => 80,
      "parry" => 120,
      "dodge" => 130,
      "damage" => 66,
      "lvl" => 120,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N拳法顿快，使出「无诲式」，转眼间，数拳已袭向$n",
      "force" => 380,
      "attack" => 85,
      "parry" => 130,
      "dodge" => 140,
      "damage" => 80,
      "lvl" => 150,
      "damage_type" => "瘀伤"
    }
  ]

  @impl true
  def id(), do: "dafumo-quan"

  @impl true
  def valid_damage(attacker, victim, damage, _action, rng) do
    if Map.get(victim.skills, "dafumo-quan", 0) < 100 or
         not is_nil(victim.weapon_name) or not is_nil(attacker.weapon_name) do
      {damage, nil}
    else
      ap = Map.get(attacker.skills, "force", 0)
      dp = div(Map.get(victim.skills, "unarmed", 0), 2) + Map.get(victim.skills, "dafumo-quan", 0)

      if div(ap, 2) + rng.(max(ap, 1)) - 1 < dp do
        {0, dafumo_msg(rng)}
      else
        {damage, nil}
      end
    end
  end

  defp dafumo_msg(rng) do
    case rng.(3) - 1 do
      0 -> "$n左臂随意格挡，$N这招力道竟然落空。\n"
      1 -> "$n怒喝一声，出拳格挡，拳风呼呼，$N顿觉得双臂酸麻。\n"
      _ -> "$n不退反进，一拳直出，钢劲无比，$N连忙收招回缩，不敢硬碰。\n"
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["parry", "unarmed"]

  @impl true
  def practice_cost(), do: %{qi: 50, neili: 60}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练大伏魔拳必须空手。\n"}

      character.meta.vitals.qi < 60 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够了。\n"}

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
    level = Stats.skill(stats, "dafumo-quan")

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

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  @doc """
  学习门槛（对照 `dafumo-quan.c` valid_learn）
  
  - 必须空手（`query_temp("weapon") || query_temp("secondary_weapon")`）→ 拒绝
  - `me->query("str") < 32` → 臂力（派生根骨，Stats.query_str）
  - `me->query("max_neili") < 1500` → vitals（需 arity-2）
  - `me->query_skill("force") < 150` → 内功（有效等级）
  - `me->query_skill("unarmed", 1) < 120` / `< 本门` → 拳脚门槛
  LPC 以 `return 1` 收尾。
  """
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练大伏魔拳必须空手。\n"}

      Stats.query_str(stats) < 32 ->
        {:error, "你先天臂力太弱，无法练大伏魔拳。\n"}

      not is_integer(max_neili) or max_neili < 1500 ->
        {:error, "你的内力太弱，无法练大伏魔拳。\n"}

      Stats.effective(stats, "force") < 150 ->
        {:error, "你的内功火候不够，无法练大伏魔拳。\n"}

      Stats.skill(stats, "unarmed") < 120 ->
        {:error, "你的基本拳脚火候不够，无法练大伏魔拳。\n"}

      Stats.skill(stats, "unarmed") < Stats.skill(stats, id()) ->
        {:error, "你的基本拳脚水平有限，无法领会更高深的大伏魔拳。\n"}

      true ->
        :ok
    end
  end

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  def actions(), do: @actions
end
