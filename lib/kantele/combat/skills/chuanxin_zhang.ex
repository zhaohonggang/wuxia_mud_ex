defmodule Kantele.Combat.Skills.ChuanxinZhang do
  @moduledoc """
  穿心掌法（对照 `kungfu/skill/chuanxin-zhang.c`）

  掌法载体：`valid_enable("strike")` / `valid_enable("parry")`。

  绝招实现见 `lib/kantele/combat/skills/performs/chuanxin_zhang/`。

  学习门槛 `valid_learn/2`（max_neili>=200 / strike>=30 / strike>=chuanxin-zhang）与
  练招消耗 `practice_cost`（LPC 扣 qi 45 / neili 48）已按 LPC 迁移（2026-10-30）。
  `practice_check/1` 已实现 LPC `practice_skill` 门控：必须空手、qi>=80、neili>=80；
  招式表已从 LPC 迁移。
  """

  use Kantele.Combat.Skill

  alias Kantele.Combat.Skill

  alias Kantele.Character.Stats


  @actions [
    %{
      "action" => "$N使出一招「破山刀」，运掌如飞，招招直打$n的$l",
      "force" => 60,
      "attack" => 25,
      "dodge" => 10,
      "parry" => 16,
      "damage" => 15,
      "lvl" => 0,
      "skill_name" => "破山刀"
    },
    %{
      "action" => "$N使出一招「碎石手」，双掌急运内力，带着凛冽的掌风直拍$n的$l",
      "force" => 80,
      "attack" => 55,
      "dodge" => 15,
      "parry" => 19,
      "damage" => 25,
      "lvl" => 20,
      "skill_name" => "碎石手"
    },
    %{
      "action" => "$N惨然一声长啸，一招「摄魄掌」，双掌猛然击下，直扑$n的要脉",
      "force" => 100,
      "attack" => 45,
      "dodge" => 20,
      "parry" => 18,
      "damage" => 50,
      "lvl" => 40,
      "skill_name" => "摄魄掌"
    },
    %{
      "action" => "$N骨骼暴响，双臂忽然暴长数尺，一招「追魂掌」直直攻向$n的$l",
      "force" => 130,
      "attack" => 40,
      "dodge" => 20,
      "parry" => 23,
      "damage" => 65,
      "lvl" => 80,
      "skill_name" => "追魂掌"
    },
    %{
      "action" => "$N施展出一招「撩阴掌」，双掌缤纷拍出，陡然间双掌已至$n跟前",
      "force" => 150,
      "attack" => 61,
      "dodge" => 32,
      "parry" => 35,
      "damage" => 80,
      "lvl" => 120,
      "skill_name" => "撩阴掌"
    }
  ]

  @impl true
  def id(), do: "chuanxin-zhang"

  @impl true
  def valid_enable(usage), do: usage in ["strike", "parry"]

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @doc "练招消耗：LPC practice_skill 扣 qi 45 / neili 48（空手）"
  @impl true
  def practice_cost(), do: %{qi: 45, neili: 48}

  # LPC practice_skill(object me)（源 chuanxin-zhang.c）：
  #   必须空手；qi<80 或 neili<80 拒绝；
  #   否则扣 qi45/neili48（由 practice 流程落地）
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练穿心掌必须空手。\n"}

      character.meta.vitals.qi < 80 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 chuanxin-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练穿心掌必须空手。\n"}

      not is_nil(max_neili) and max_neili < 200 ->
        {:error, "你的内力修为太浅，无法练习穿心掌。\n"}

      Stats.skill(stats, "strike") < 30 ->
        {:error, "你的基本掌法太差，无法领会穿心掌。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法火候不够，无法领会更高深的穿心掌。\n"}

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
    %{"zhui" => Kantele.Combat.Skills.Performs.ChuanxinZhang.Zhui}
  end
  def actions(), do: @actions

  @doc "当前等级对应的最高招式名（query_skill_name）"
  def query_skill_name(level), do: Kantele.Combat.Skill.skill_name_from(actions(), level)

end
