defmodule Kantele.Combat.Skills.Houquan do
  @moduledoc """
  猴拳（对照 `kungfu/skill/houquan.c`）

  拳法载体：`valid_enable("cuff")` / `valid_enable("parry")`。

  绝招实现见 `lib/kantele/combat/skills/performs/houquan/`。

  学习门槛 `valid_learn/2`（force>=30 / max_neili>=200）与练招消耗 `practice_cost`
  （LPC 扣 qi 25 / neili 18，须空手）已按 LPC 迁移（2026-10-30）。
  `practice_check/1` 已实现 LPC `practice_skill` 门控：须空手（无 weapon/secondary_weapon）、
  qi>=40、neili>=20；招式表已从 LPC 迁移。
  """

  use Kantele.Combat.Skill

  alias Kantele.Combat.Skill

  alias Kantele.Character.Stats


  @actions [
    %{
      "action" => "$N单腿微曲，忽的向前扑出，一式「仙猴摘桃」，二爪直出，抓向$n的双眼",
      "force" => 180,
      "attack" => 41,
      "dodge" => 35,
      "parry" => 35,
      "damage" => 28,
      "lvl" => 0,
      "skill_name" => "横空出世",
      "damage_type" => "抓伤"
    },
    %{
      "action" => "$N左手虚晃，一式「灵猴攀枝」，右手直击，反扣$n的肩井大穴",
      "force" => 260,
      "attack" => 53,
      "dodge" => 45,
      "parry" => 45,
      "damage" => 36,
      "lvl" => 30,
      "skill_name" => "灵猴攀枝",
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N一臂前伸，一臂后指，一式「猿臂轻舒」，攻向$n的两肋",
      "force" => 310,
      "attack" => 64,
      "dodge" => 53,
      "parry" => 53,
      "damage" => 42,
      "lvl" => 60,
      "skill_name" => "猿臂轻舒",
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N忽然缩成一团，使一式「八方幻影」，双掌无形无定，一爪抓向$n的胸口",
      "force" => 360,
      "attack" => 75,
      "dodge" => 61,
      "parry" => 61,
      "damage" => 52,
      "lvl" => 90,
      "skill_name" => "八方幻影",
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N猛吸一口气，一弯腰，使一式「水中揽月」，双爪疾扣向$n的小腹",
      "force" => 430,
      "attack" => 84,
      "dodge" => 65,
      "parry" => 65,
      "damage" => 58,
      "lvl" => 120,
      "skill_name" => "水中揽月",
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N猛的向上高高跃起，一式「落地摘星」，居高临下，一爪罩向$n的头骨",
      "force" => 460,
      "attack" => 91,
      "dodge" => 67,
      "parry" => 69,
      "damage" => 65,
      "lvl" => 150,
      "skill_name" => "落地摘星",
      "damage_type" => "抓伤"
    }
  ]

  @impl true
  def id(), do: "houquan"

  @impl true
  def valid_enable(usage), do: usage in ["cuff", "parry"]

  # LPC valid_learn 要求 force>=30 / max_neili>=200
  # （空手检查 weapon/secondary_weapon 沿用 practice 流程把关，未在此建模）

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @doc "练招消耗：LPC practice_skill 扣 qi 25 / neili 18（须空手，由 practice 流程把关）"
  @impl true
  def practice_cost(), do: %{qi: 25, neili: 18}

  # LPC practice_skill(object me)（源 houquan.c）：
  #   须空手（无 weapon/secondary_weapon）；qi<40 或 neili<20 拒绝；
  #   否则扣 qi25/neili18（由 practice 流程落地）
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练猴拳必须空手。\n"}

      character.meta.vitals.qi < 40 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 20 ->
        {:error, "你的内力不够练猴拳。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 houquan.c）
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练猴拳必须空手。\n"}

      Stats.skill(stats, "force") < 30 ->
        {:error, "你的基本内功火候不够，无法学猴拳。\n"}

      not is_nil(max_neili) and max_neili < 200 ->
        {:error, "你的内力太弱，无法练猴拳。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Skill.pick_action(@actions, level, rng)
  end

  @impl true
  def query_action(level, rng, _attacker), do: query_action(level, rng)

  @impl true
  def perform_list() do
    %{"zhen" => Kantele.Combat.Skills.Performs.Houquan.Zhen}
  end
  def actions(), do: @actions

  @doc "当前等级对应的招式名（query_skill_name）"
  def query_skill_name(level), do: Kantele.Combat.Skill.skill_name_from(actions(), level)

end
