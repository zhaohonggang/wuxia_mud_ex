defmodule Kantele.Combat.Skills.KuimangDao do
  @moduledoc """
  蝰蟒刀法（对照 `kungfu/skill/kuimang-dao.c`）

  刀法载体：`valid_enable("blade")` / `valid_enable("parry")`。

  绝招实现见 `lib/kantele/combat/skills/performs/kuimang_dao/`。

  学习门槛 `valid_learn/2`（max_neili>=50 / force>=10 / blade>=kuimang-dao）与
  练招消耗 `practice_cost`（LPC 扣 qi 45 / neili 43，须持刀）已按 LPC 迁移（2026-10-30）。
  `practice_check/1` 已实现 LPC `practice_skill` 门控：须持刀（weapon skill_type=="blade"）、
  qi>=60、neili>=60；招式表已从 LPC 迁移。
  """

  use Kantele.Combat.Skill

  alias Kantele.Combat.Skill

  alias Kantele.Character.Stats


  @actions [
    %{
      "action" => "$N手中$w斜指，一招「蝰蛇翻身」，反身一顿，一刀向$n的$l撩去",
      "force" => 20,
      "dodge" => 10,
      "parry" => 25,
      "damage" => 5,
      "lvl" => 0,
      "skill_name" => "蝰蛇翻身"
    },
    %{
      "action" => "$N一招「巨蟒缠身」，左右腿虚点，$w一提一收，平刃挥向$n的颈部",
      "force" => 30,
      "dodge" => 30,
      "parry" => 10,
      "damage" => 10,
      "lvl" => 20,
      "skill_name" => "巨蟒缠身"
    },
    %{
      "action" => "$N展身虚步，提腰跃落，一招「蛇蜕于野」，刀锋一卷，拦腰斩向$n",
      "force" => 40,
      "dodge" => 35,
      "parry" => 25,
      "damage" => 11,
      "lvl" => 40,
      "skill_name" => "蛇蜕于野"
    },
    %{
      "action" => "$N一招「曲蛇吐信」，$w大开大阖，自上而下划出一个大弧，笔直劈向$n",
      "force" => 60,
      "dodge" => 36,
      "parry" => 25,
      "damage" => 17,
      "lvl" => 60,
      "skill_name" => "曲蛇吐信"
    },
    %{
      "action" => "$N手中$w一沉，一招「蛇鹤相争」，双手持刃拦腰反切，砍向$n的胸口",
      "force" => 80,
      "dodge" => 34,
      "parry" => 35,
      "damage" => 21,
      "lvl" => 80,
      "skill_name" => "蛇鹤相争"
    },
    %{
      "action" => "$N挥舞$w，使出一招「蝰蟒暴伸」，上劈下撩，左挡右开，齐齐罩向$n",
      "force" => 90,
      "dodge" => 41,
      "parry" => 38,
      "damage" => 27,
      "lvl" => 100,
      "skill_name" => "蝰蟒暴伸"
    }
  ]

  @impl true
  def id(), do: "kuimang-dao"

  @impl true
  def valid_enable(usage), do: usage in ["blade", "parry"]

  # LPC valid_learn 要求 max_neili>=50 / force>=10 / blade>=kuimang-dao
  # （须持刀检查 weapon skill_type=="blade" 沿用 practice 流程把关，未在此建模）
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      not is_nil(max_neili) and max_neili < 50 ->
        {:error, "你的内力修为不够。\n"}

      Stats.skill(stats, "force") < 10 ->
        {:error, "你的内功火候太浅。\n"}

      Stats.skill(stats, "blade") < Stats.skill(stats, id()) ->
        {:error, "你的基本刀法水平有限，无法领会更高深的蝰蟒刀法。\n"}

      true ->
        :ok
    end
  end

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @doc "练招消耗：LPC practice_skill 扣 qi 45 / neili 43（须持刀，由 practice 流程把关）"
  @impl true
  def practice_cost(), do: %{qi: 45, neili: 43}

  # LPC practice_skill(object me)（源 kuimang-dao.c）：
  #   须持刀（weapon skill_type=="blade"）；qi<60 或 neili<60 拒绝；
  #   否则扣 qi45/neili43（由 practice 流程落地）
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "blade" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 60 ->
        {:error, "你的体力不够练蝰蟒刀法。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的内力不够练蝰蟒刀法。\n"}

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
    %{"pan" => Kantele.Combat.Skills.Performs.KuimangDao.Pan}
  end
  def actions(), do: @actions

  @doc "当前等级对应的最高招式名（query_skill_name）"
  def query_skill_name(level), do: Kantele.Combat.Skill.skill_name_from(actions(), level)

end
