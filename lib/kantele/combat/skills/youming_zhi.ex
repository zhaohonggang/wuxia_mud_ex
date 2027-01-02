defmodule Kantele.Combat.Skills.YoumingZhi do
  @moduledoc """
  武学实装「youming-zhi」（源 youming-zhi.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/youming_zhi/
  """

  use Kantele.Combat.Skill

  # LPC youming-zhi.c: string main_skill() { return "canhe-zhi"; }
  @impl true
  def main_skill, do: "canhe-zhi"

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N左手轻轻拨动，五指徐徐弹出拨，一式「元神出窍」，拂向$n全身经脉",
      "force" => 90,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 5,
      "damage" => 15,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "元神出窍"
    },
    %{
      "action" => "$N俯身掠向$n，一式「鬼魅穿心」，化掌成指，汹涌袭向$n，正是其要脉所在",
      "force" => 140,
      "attack" => 5,
      "parry" => 5,
      "dodge" => 5,
      "damage" => 20,
      "lvl" => 40,
      "damage_type" => "刺伤",
      "skill_name" => "鬼魅穿心"
    },
    %{
      "action" => "$N双手扭曲如灵蛇，一式「血鬼锁心」施出，左右并用，陡然插向$n的双目",
      "force" => 155,
      "attack" => 10,
      "parry" => 7,
      "dodge" => 5,
      "damage" => 30,
      "lvl" => 40,
      "damage_type" => "刺伤",
      "skill_name" => "血鬼锁心"
    },
    %{
      "action" => "$N一式「炼狱鬼嚎」，左手抽回，右手前探，戟指点向$n的脑后脊髓",
      "force" => 170,
      "attack" => 20,
      "parry" => 11,
      "dodge" => 9,
      "damage" => 40,
      "lvl" => 60,
      "damage_type" => "刺伤",
      "skill_name" => "炼狱鬼嚎"
    },
    %{
      "action" => "$N使一式「孤魂驭魔」，身影变幻不定地掠至$n身后，猛地拍向$n左前胸",
      "force" => 190,
      "attack" => 30,
      "parry" => 12,
      "dodge" => 10,
      "damage" => 50,
      "lvl" => 80,
      "damage_type" => "刺伤",
      "skill_name" => "孤魂驭魔"
    },
    %{
      "action" => "$N两臂大开大阖，一式「妖风袭体」，劲力透彻，顿时激出数道劲气逼向$n",
      "force" => 220,
      "attack" => 40,
      "parry" => 21,
      "dodge" => 15,
      "damage" => 55,
      "lvl" => 100,
      "damage_type" => "刺伤",
      "skill_name" => "妖风袭体"
    }
  ]

  @impl true
  def id(), do: "youming-zhi"

  @impl true
  def valid_enable(usage), do: usage in ["finger", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 55, neili: 51}

  @impl true
  def practice_check(character) do
    cond do
      Stats.skill(character.meta.stats, "canhe-zhi") > 0 ->
        {:error, "你已将这种指法融入参合指，不必再分开练习了。\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太低了，无法练幽冥指。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够，无法练幽冥指。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 youming-zhi.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Stats.skill(stats, "canhe-zhi") > 0 ->
        {:error, "你已将这种指法融入参合指，不必再分开练习了。\n"}

      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练幽冥指必须空手。\n"}

      Stats.skill(stats, "force") < 80 ->
        {:error, "你的内功火候不够，无法学幽冥指。\n"}

      Stats.skill(stats, "finger") < 60 ->
        {:error, "你的基本指法火候不够，无法学幽冥指。\n"}

      not is_nil(max_neili) and max_neili < 800 ->
        {:error, "你的内力太弱，无法练幽冥指。\n"}

      Stats.skill(stats, "finger") < lvl ->
        {:error, "你的基本指法太差，无法领会更高深的幽冥指。\n"}

      true ->
        :ok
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

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
