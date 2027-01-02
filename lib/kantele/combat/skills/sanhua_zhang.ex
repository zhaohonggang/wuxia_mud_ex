defmodule Kantele.Combat.Skills.SanhuaZhang do
  @moduledoc """
  三花掌法（对照 `kungfu/skill/sanhua-zhang.c`）

  掌法载体：`valid_enable("strike")` / `valid_enable("parry")`。

  绝招实现见 `lib/kantele/combat/skills/performs/sanhua_zhang/`。

  学习门槛 `valid_learn/2`（force>=60 / max_neili>=300 / strike>=sanhua-zhang）与
  练招消耗 `practice_cost`（LPC 扣 qi 65 / neili 66，须空手）已按 LPC 迁移（2026-10-30）。
  LPC 的「须空手（weapon/secondary_weapon）」检查未在 `valid_learn` 建模
  （空手由 practice 流程把关）；  招式动作表已从 `kungfu/skill/sanhua-zhang.c` 全量迁移（4 式，均 lvl=0，damage_type 瘀伤）。
  """

  use Kantele.Combat.Skill

  alias Kantele.Combat.Skill

  alias Kantele.Character.Stats

  # LPC `query_skill_name/1` 从 action 表随机取招式名（sanhua-zhang.c:65）。
  # LPC `query_action/2` 亦随机选表中任意一式。EX 用 pick_action/skill_name_random 对齐。
  @actions [
    %{
      "action" => "$N合掌抱球，一式「春深芳草尽」，双掌变幻吞吐，缓缓推向$n的$l",
      "force" => 350,
      "attack" => 69,
      "dodge" => 75,
      "parry" => 50,
      "damage" => 25,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "春深芳草尽"
    },
    %{
      "action" => "$N五指绽开，一式「夏闲独兰馨」，左右掌穿插翻飞，疾向$n的$l拍去",
      "force" => 360,
      "attack" => 72,
      "dodge" => 60,
      "parry" => 65,
      "damage" => 20,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "夏闲独兰馨"
    },
    %{
      "action" => "$N使一式「秋酣菊霜清」，左掌虚托，右掌乍伸乍合，猛地插往$n的$l",
      "force" => 340,
      "attack" => 79,
      "dodge" => 55,
      "parry" => 70,
      "damage" => 32,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "秋酣菊霜清"
    },
    %{
      "action" => "$N双掌血红，一式「冬卧听梅吟」，幻成漫天梅花朵朵，雨点般向$n击去",
      "force" => 370,
      "attack" => 67,
      "dodge" => 50,
      "parry" => 60,
      "damage" => 35,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "冬卧听梅吟"
    }
  ]

  @impl true
  def id(), do: "sanhua-zhang"

  @impl true
  def valid_enable(usage), do: usage in ["strike", "parry"]

  # LPC valid_learn 要求 force>=60 / max_neili>=300 / strike>=sanhua-zhang
  # （空手检查 weapon/secondary_weapon 沿用 practice 流程把关，未在此建模）

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @doc "练招消耗：LPC practice_skill 扣 qi 65 / neili 66（须空手，由 practice 流程把关）"
  @impl true
  def practice_cost(), do: %{qi: 65, neili: 66}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "你必须空手练习！\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够练散花掌。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 sanhua-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练散花掌必须空手。\n"}

      Stats.skill(stats, "force") < 60 ->
        {:error, "你的内功火候不够，无法学散花掌。\n"}

      not is_nil(max_neili) and max_neili < 300 ->
        {:error, "你的内力太弱，无法练散花掌。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法火候水平有限，无法领会更高深的散花掌。\n"}

      true ->
        :ok
    end
  end

  @doc "LPC query_skill_name：随机返回三花掌招式名"
  def query_skill_name(_level), do: Skill.skill_name_random(@actions)

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1), do: Skill.pick_action(@actions, level, rng)

  @impl true
  def query_action(level, rng, _attacker), do: query_action(level, rng)

  @impl true
  def perform_list() do
    %{"san" => Kantele.Combat.Skills.Performs.SanhuaZhang.San}
  end

  @doc "招式表数据（供 score/look/准备门槛等消费）"
  def actions(), do: @actions
end
