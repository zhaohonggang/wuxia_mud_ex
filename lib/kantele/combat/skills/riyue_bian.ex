defmodule Kantele.Combat.Skills.RiyueBian do
  @moduledoc """
  日月鞭法（对照 `kungfu/skill/riyue-bian.c`）

  鞭法载体：`valid_enable("whip")`、`valid_enable("parry")`；
  `valid_force` 接受 日月心法/日月鞭法 共存。

  绝招：`perform_list/0` 提供 缠绕「chan」、合字诀「he」、伤字诀「shang」。

  学习门槛 `valid_learn/2`（int>=30 / con>=32 / max_neili>=1000 / force>=150 / whip>=100 / whip>=self）与
  练招消耗 `practice_cost`（qi 75 / neili 85）已按 LPC 迁移（2026-10-30）。须持鞭检查由 practice 流程把关。
  - 三个绝招的 `living(target)` 检查、chan 的目标 busy 先行拒绝 等目标侧门内断言
    视目标进程不可读而省略；he 的逐次 `do_attack` 折算为一次合计伤害（见模块文档）。
  """

  use Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N端坐不动，一招「裂石式」，手中$w抖得笔直，对准$n的胸腹要害连刺数鞭",
      "force" => 80,
      "attack" => 50,
      "dodge" => -5,
      "parry" => 15,
      "damage" => 40,
      "lvl" => 0,
      "skill_name" => "裂石式"
    },
    %{
      "action" => "$N身形一转，一招「断川式」，手中$w如矫龙般腾空一卷，猛地向$n劈头打下",
      "force" => 210,
      "attack" => 58,
      "dodge" => -20,
      "parry" => 50,
      "damage" => 90,
      "lvl" => 80,
      "skill_name" => "断川式"
    },
    %{
      "action" => "$N力贯鞭梢，一招「破云式」，手中$w舞出满天鞭影，排山倒海般扫向$n全身",
      "force" => 240,
      "attack" => 65,
      "dodge" => -10,
      "parry" => 55,
      "damage" => 120,
      "lvl" => 100,
      "skill_name" => "破云式"
    },
    %{
      "action" => "$N力贯鞭梢，一招「分海式」，手中$w舞出满天鞭影，排山倒海般扫向$n全身",
      "force" => 270,
      "attack" => 70,
      "dodge" => 5,
      "parry" => 60,
      "damage" => 150,
      "lvl" => 120,
      "skill_name" => "分海式"
    },
    %{
      "action" => "$N力贯鞭梢，一招「裂空式」，手中$w舞出满天鞭影，排山倒海般扫向$n全身",
      "force" => 310,
      "attack" => 77,
      "dodge" => 6,
      "parry" => 65,
      "damage" => 180,
      "lvl" => 140,
      "skill_name" => "裂空式"
    },
    %{
      "action" => "$N力贯鞭梢，一招「佛光普照」，手中$w舞出满天鞭影，排山倒海般扫向$n全身",
      "force" => 350,
      "attack" => 85,
      "dodge" => 12,
      "parry" => 70,
      "damage" => 200,
      "lvl" => 160,
      "skill_name" => "佛光普照"
    },
    %{
      "action" => "$N力贯鞭梢，一招「金刚伏魔」，手中$w舞出满天鞭影，排山倒海般扫向$n全身",
      "force" => 380,
      "attack" => 91,
      "dodge" => 17,
      "parry" => 75,
      "damage" => 220,
      "lvl" => 180,
      "skill_name" => "金刚伏魔"
    },
    %{
      "action" => "$N力贯鞭梢，一招「佛法无边」，手中$w舞出满天鞭影，排山倒海般扫向$n全身",
      "force" => 420,
      "attack" => 98,
      "dodge" => 20,
      "parry" => 85,
      "damage" => 250,
      "lvl" => 200,
      "skill_name" => "佛法无边"
    }
  ]

  alias Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @allowed_forces ~w(riyue-xinfa riyue-bian)

  @impl true
  def id(), do: "riyue-bian"

  @impl true
  def valid_enable(usage), do: usage in ["whip", "parry"]

  @impl true
  def valid_force(force), do: force in @allowed_forces

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @doc "练招消耗：LPC practice_skill 扣 qi 75 / neili 85（须持鞭，由 practice 流程把关）"
  @impl true
  def practice_cost(), do: %{qi: 75, neili: 85}

  @doc "练招门槛：LPC practice_skill 检查 weapon skill_type==\"whip\"，qi>=80，neili>=90"
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "whip" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 80 ->
        {:error, "你的体力不够练日月鞭法。\n"}

      character.meta.vitals.neili < 90 ->
        {:error, "你的内力不够练日月鞭法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 riyue-bian.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) and Skill.wielded_skill_type(character) != "whip" ->
        {:error, "你必须先找一条鞭子才能练鞭法。\n"}

      Stats.int(stats) < 30 ->
        {:error, "你觉得日月鞭法过于艰深，难以理解。\n"}

      Stats.con(stats) < 32 ->
        {:error, "你的先天根骨孱弱，无法运转日月鞭法。\n"}

      not is_nil(max_neili) and max_neili < 1000 ->
        {:error, "你的内力不足，没有办法练日月鞭法，多练些内力再来吧。\n"}

      Stats.skill(stats, "force") < 150 ->
        {:error, "你的内功火候太浅，没有办法练日月鞭法。\n"}

      Stats.skill(stats, "whip") < 100 ->
        {:error, "你的基本鞭法火候太浅，没有办法练日月鞭法。\n"}

      Stats.skill(stats, "whip") < lvl ->
        {:error, "你的基本鞭法水平还不够，无法领会更高深的日月鞭法。\n"}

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
    %{
      "chan" => Kantele.Combat.Skills.Performs.RiyueBian.Chan,
      "he" => Kantele.Combat.Skills.Performs.RiyueBian.He,
      "shang" => Kantele.Combat.Skills.Performs.RiyueBian.Shang
    }
  end

  def actions(), do: @actions

  @doc "当前等级对应的最高招式名（query_skill_name）"
  def query_skill_name(level), do: Kantele.Combat.Skill.skill_name_from(actions(), level)
end
