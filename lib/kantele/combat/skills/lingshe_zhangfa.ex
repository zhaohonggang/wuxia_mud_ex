defmodule Kantele.Combat.Skills.LingsheZhangfa do
  @moduledoc """
  灵蛇杖法（对照 `kungfu/skill/lingshe-zhangfa.c`）

  杖法载体：`valid_enable("staff")` / `valid_enable("parry")`。

  绝招实现见 `lib/kantele/combat/skills/performs/lingshe_zhangfa/`。

  学习门槛 `valid_learn/2`（max_neili>=1000 / force>=150 / staff>=100 / staff>=self）与练招消耗
  `practice_cost`（qi 60 / neili 69）已按 LPC 迁移（2026-10-30）。须持杖检查由 practice 流程把关；
  招式动作表已从 `kungfu/skill/lingshe-zhangfa.c` 全量迁移（8 式，均 lvl=0，damage_type 挫伤）。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  # LPC `query_skill_name/1` 从 action 表随机取招式名（lingshe-zhangfa.c:82）。
  # LPC `query_action/2` 亦随机选表中任意一式。EX 用 pick_action/skill_name_random 对齐。
  @actions [
    %{
      "action" => "$N使出一招「灵蛇出洞」，手中$w大开大阖扫向$n的$l",
      "force" => 380,
      "attack" => 85,
      "dodge" => 35,
      "parry" => 50,
      "damage" => 85,
      "lvl" => 0,
      "damage_type" => "挫伤",
      "skill_name" => "灵蛇出洞"
    },
    %{
      "action" => "$N手中$w阵阵风响，一招「摇头摆尾」向$n的$l攻去",
      "force" => 370,
      "attack" => 87,
      "dodge" => 25,
      "parry" => 45,
      "damage" => 88,
      "lvl" => 0,
      "damage_type" => "挫伤",
      "skill_name" => "摇头摆尾"
    },
    %{
      "action" => "$N举起$w，居高临下使一招「灵蛇下涧」砸向$n的$l",
      "force" => 365,
      "attack" => 80,
      "dodge" => 35,
      "parry" => 43,
      "damage" => 80,
      "lvl" => 0,
      "damage_type" => "挫伤",
      "skill_name" => "灵蛇下涧"
    },
    %{
      "action" => "$N一招「灵蛇挺身」，手中$w猛烈扫向$n的$l",
      "force" => 410,
      "attack" => 85,
      "dodge" => 35,
      "parry" => 40,
      "damage" => 100,
      "lvl" => 0,
      "damage_type" => "挫伤",
      "skill_name" => "灵蛇挺身"
    },
    %{
      "action" => "$N使出一招「蛇游蟒走」，$w左右迂回向$n的$l扫去",
      "force" => 350,
      "attack" => 89,
      "dodge" => 35,
      "parry" => 50,
      "damage" => 95,
      "lvl" => 0,
      "damage_type" => "挫伤",
      "skill_name" => "蛇游蟒走"
    },
    %{
      "action" => "$N手中$w一挥，使出一招「蛇缠左右」，忽左忽右扫向$n的$l",
      "force" => 340,
      "attack" => 90,
      "dodge" => 45,
      "parry" => 35,
      "damage" => 110,
      "lvl" => 0,
      "damage_type" => "挫伤",
      "skill_name" => "蛇缠左右"
    },
    %{
      "action" => "$N使出一招「巨蟒下山」，高举手中$w，劈头砸向$n的$l",
      "force" => 390,
      "attack" => 97,
      "dodge" => 40,
      "parry" => 45,
      "damage" => 115,
      "lvl" => 0,
      "damage_type" => "挫伤",
      "skill_name" => "巨蟒下山"
    },
    %{
      "action" => "$N使出一招「灵蛇出洞」，手中$w猛一探，直扫$n的$l",
      "force" => 410,
      "attack" => 105,
      "dodge" => 45,
      "parry" => 45,
      "damage" => 135,
      "lvl" => 0,
      "damage_type" => "挫伤",
      "skill_name" => "灵蛇出洞"
    }
  ]

  @impl true
  def id(), do: "lingshe-zhangfa"

  @impl true
  def valid_enable(usage), do: usage in ["staff", "parry"]

  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      not is_nil(max_neili) and max_neili < 1000 ->
        {:error, "你的内力不够。\n"}

      Stats.skill(stats, "force") < 150 ->
        {:error, "你的内功火候不够。\n"}

      Stats.skill(stats, "staff") < 100 ->
        {:error, "你的基本杖法还不到家，不能学习灵蛇杖法。\n"}

      Stats.skill(stats, "staff") < Stats.skill(stats, id()) ->
        {:error, "你的基本杖法水平不够，无法领会更高深的灵蛇杖法。\n"}

      true ->
        :ok
    end
  end

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @doc "练招消耗：LPC practice_skill 扣 qi 60 / neili 69（须持杖，由 practice 流程把关）"
  @impl true
  def practice_cost(), do: %{qi: 60, neili: 69}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "staff" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你的体力不够练灵蛇杖法。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够练灵蛇杖法。\n"}

      true ->
        :ok
    end
  end

  @doc "LPC query_skill_name：随机返回灵蛇杖招式名"
  def query_skill_name(_level), do: Skill.skill_name_random(@actions)

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1), do: Skill.pick_action(@actions, level, rng)

  @impl true
  def query_action(level, rng, _attacker), do: query_action(level, rng)

  @impl true
  def perform_list() do
    %{
      "chan" => Kantele.Combat.Skills.Performs.LingsheZhangfa.Chan,
      "qianshe" => Kantele.Combat.Skills.Performs.LingsheZhangfa.Qianshe,
      "wanshi" => Kantele.Combat.Skills.Performs.LingsheZhangfa.Wanshi,
      "wuji" => Kantele.Combat.Skills.Performs.LingsheZhangfa.Wuji
    }
  end

  @doc "招式表数据（供 score/look/准备门槛等消费）"
  def actions(), do: @actions
end
