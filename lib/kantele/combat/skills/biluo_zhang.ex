defmodule Kantele.Combat.Skills.BiluoZhang do
  @moduledoc """
  武学实装「biluo-zhang」（源 biluo-zhang.c，由 translate_skill.exs 生成）

  **已迁移**：静态招式 10 式、valid_enable（strike/parry）、practice_cost（qi 40 / neili 25）、
  valid_learn（空手/force 30/max_neili 100/strike 20/strike 等级）、query_skill_name、
  perform_list（lian）。

  核对说明：
  - query_action/3 已实现 LPC NewRandom(i, 5, level/5)（biluo-zhang.c 使用 d=5）。
  - practice_check/1 已实现 LPC practice_skill 的 qi<50 / neili<50 门控及空手检查。
  - valid_combine("henshan-quan")：ex Skill behaviour 未建模此回调，记为核对说明。
  - perform_action_file：默认从 perform_list() 查，已对应 lian 一个 perform。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N一式「起手式」，左手带风，右手拍向$n的$l",
      "force" => 30,
      "attack" => 5,
      "parry" => 20,
      "dodge" => 15,
      "damage" => 10,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "起手式"
    },
    %{
      "action" => "$N右手微台，直出向前，一式「截手式」，疾向$n的$l击去",
      "force" => 45,
      "attack" => 8,
      "parry" => 35,
      "dodge" => 20,
      "damage" => 13,
      "lvl" => 10,
      "damage_type" => "瘀伤",
      "skill_name" => "截手式"
    },
    %{
      "action" => "$N使一式「逆风式」，左掌微拂，右掌顺势而进，猛地插往$n的$l",
      "force" => 60,
      "attack" => 12,
      "parry" => 20,
      "dodge" => 25,
      "damage" => 15,
      "lvl" => 25,
      "damage_type" => "瘀伤",
      "skill_name" => "逆风式"
    },
    %{
      "action" => "$N双掌隐隐泛出青气，一式「御气式」，掌风激劲，雨点般向$n击去",
      "force" => 76,
      "attack" => 15,
      "parry" => 25,
      "dodge" => 30,
      "damage" => 18,
      "lvl" => 38,
      "damage_type" => "瘀伤",
      "skill_name" => "御气式"
    },
    %{
      "action" => "$N双掌不断反转，使出一式「潜手式」，双掌并拢，笔直地向$n的$l袭去",
      "force" => 52,
      "attack" => 18,
      "parry" => 30,
      "dodge" => 33,
      "damage" => 25,
      "lvl" => 55,
      "damage_type" => "瘀伤",
      "skill_name" => "潜手式"
    },
    %{
      "action" => "$N身形一变，使一式「齐掌式」，双掌带着萧刹的劲气，猛地击往$n的$l",
      "force" => 90,
      "attack" => 20,
      "parry" => 35,
      "dodge" => 38,
      "damage" => 30,
      "lvl" => 65,
      "damage_type" => "瘀伤",
      "skill_name" => "齐掌式"
    },
    %{
      "action" => "$N使一式「青烟式」，双掌如梦似幻，同时向$n的$l击去",
      "force" => 120,
      "attack" => 22,
      "parry" => 38,
      "dodge" => 42,
      "damage" => 33,
      "lvl" => 72,
      "damage_type" => "瘀伤",
      "skill_name" => "青烟式"
    },
    %{
      "action" => "$N一式「流云式」，身法忽变，似流云飘忽，不觉已击到$n的$l上",
      "force" => 140,
      "attack" => 24,
      "parry" => 45,
      "dodge" => 45,
      "damage" => 38,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "流云式"
    },
    %{
      "action" => "$N突地一招「风雷式」，双掌挟着一阵风雷之势，猛地劈往$n的$l",
      "force" => 160,
      "attack" => 26,
      "parry" => 50,
      "dodge" => 50,
      "damage" => 50,
      "lvl" => 90,
      "damage_type" => "瘀伤",
      "skill_name" => "风雷式"
    }
  ]

  @impl true
  def id(), do: "biluo-zhang"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 25}

  # LPC `practice_skill(object me)`（源 biluo-zhang.c）：
  #   qi<50 或 neili<50 拒绝练习；否则扣 qi40/neili25（扣除由练习命令层落地）
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练碧罗掌法必须空手。\n"}

      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 50 ->
        {:error, "你的内力不够练碧罗掌法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 biluo-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练碧罗掌法必须空手。\n"}

      Stats.skill(stats, "force") < 30 ->
        {:error, "你的内功火候不够，无法学碧罗掌法。\n"}

      not is_nil(max_neili) and max_neili < 100 ->
        {:error, "你的内力太弱，无法碧罗掌法。\n"}

      Stats.skill(stats, "strike") < 20 ->
        {:error, "你的基本掌法火候太浅。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法水平有限，无法领会更高深的碧罗掌法。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    query_action(level, rng, nil)
  end

  @impl true
  def query_action(level, rng, _attacker) do
    # LPC: for (i = sizeof(action); i > 0; i--)
    #          if(level > action[i - 1]["lvl"])
    #              return action[NewRandom(i, 5, level / 5)];
    # biluo-zhang.c 使用 d=5。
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
      "lian" => Kantele.Combat.Skills.Performs.BiluoZhang.Lian
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
