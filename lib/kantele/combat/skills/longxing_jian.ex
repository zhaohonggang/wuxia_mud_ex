defmodule Kantele.Combat.Skills.LongxingJian do
  @moduledoc """
  龙形剑法（对照 `kungfu/skill/longxing-jian.c`）

  剑法载体：`valid_enable("sword")` / `valid_enable("staff")` / `valid_enable("parry")`。

  绝招实现见 `lib/kantele/combat/skills/performs/longxing_jian/`。

  学习门槛 `valid_learn/2`（str>=24 / int>=30 / max_neili>=2000 / hunyuan-yiqi>=200 / sword>=200 / sword>=longxing-jian）与
  练招消耗 `practice_cost`（LPC 扣 qi 30 / neili 40）已按 LPC 迁移（2026-10-30）。
  LPC `practice_skill` 不检查武器（无持械门控）；招式动作表已从 `kungfu/skill/longxing-jian.c` 全量迁移（7 式，
  神龙初现 lvl=100，其余 lvl=0）。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  # LPC `query_skill_name/1` 按 lvl 倒序查 action 表（longxing-jian.c:92）。
  # LPC `query_action/2` 随机选表中任意一式。EX 用 skill_name_from/pick_action 对齐。
  @actions [
    %{
      "action" => "$N使一招「苍龙无形」手中$w一提，插向$n的$l",
      "force" => 150,
      "attack" => 0,
      "dodge" => 0,
      "parry" => 40,
      "damage" => 40,
      "lvl" => 0,
      "damage_type" => "挫伤",
      "skill_name" => "苍龙无形"
    },
    %{
      "action" => "$N使出「飞龙擎天」，身形微弓,手中$w倏的向$n的$l戳去",
      "force" => 250,
      "attack" => 0,
      "dodge" => 80,
      "parry" => 10,
      "damage" => 50,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "飞龙擎天"
    },
    %{
      "action" => "$N身子微曲，左足反踢，乘势转身，使一招「龙形万裂」，右手$w已戳向$n$l",
      "force" => 250,
      "attack" => 0,
      "dodge" => 80,
      "parry" => 20,
      "damage" => 60,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "龙形万裂"
    },
    %{
      "action" => "$N使一式「神龙初现」，身子往下一缩,$w掠过其咽喉,急奔$n急射而来",
      "force" => 450,
      "attack" => 0,
      "dodge" => 90,
      "parry" => 0,
      "damage" => 170,
      "lvl" => 100,
      "damage_type" => "刺伤",
      "skill_name" => "神龙初现"
    },
    %{
      "action" => "$N忽的在地上一个筋斗,使一招「金龙腾空」,从$n胯下钻过,手中$w直击$n",
      "force" => 350,
      "attack" => 0,
      "dodge" => 80,
      "parry" => 70,
      "damage" => 180,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "金龙腾空"
    },
    %{
      "action" => "$N双腿一缩，似欲跪拜，一招「龙飞凤舞」左手抓向$n右脚足踝，右手$w直击$n小腹",
      "force" => 400,
      "attack" => 0,
      "dodge" => 80,
      "parry" => -10,
      "damage" => 80,
      "lvl" => 0,
      "damage_type" => "内伤",
      "skill_name" => "龙飞凤舞"
    },
    %{
      "action" => "$N突然一个倒翻筋斗，一招「狄青降龙」，双腿一分，跨在肩头，双掌直击$n",
      "force" => 400,
      "attack" => 0,
      "dodge" => 90,
      "parry" => 30,
      "damage" => 90,
      "lvl" => 0,
      "damage_type" => "内伤",
      "skill_name" => "狄青降龙"
    }
  ]

  @impl true
  def id(), do: "longxing-jian"

  @impl true
  def valid_enable(usage), do: usage in ["sword", "staff", "parry"]

  # LPC valid_learn 要求 str>=24 / int>=30 / max_neili>=2000 / hunyuan-yiqi>=200 / sword>=200 / sword>=longxing-jian
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      Stats.str(stats) < 24 ->
        {:error, "你先天臂力不足。\n"}

      Stats.int(stats) < 30 ->
        {:error, "你先天悟性不足。\n"}

      not is_nil(max_neili) and max_neili < 2000 ->
        {:error, "你的内力修为不够，难以修炼龙形剑法。\n"}

      Stats.skill(stats, "hunyuan-yiqi") < 200 ->
        {:error, "你的内功火候太浅，难以修炼龙形剑法。\n"}

      Stats.skill(stats, "sword") < 200 ->
        {:error, "你的剑法根基不足，难以修炼龙形剑法。\n"}

      Stats.skill(stats, "sword") < Stats.skill(stats, id()) ->
        {:error, "你的基本剑法水平有限，无法领会更高深的龙形剑法。\n"}

      true ->
        :ok
    end
  end

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @doc "练招消耗：LPC practice_skill 扣 qi 30 / neili 40（LPC 原文不查武器）"
  @impl true
  def practice_cost(), do: %{qi: 30, neili: 40}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 50 ->
        {:error, "你的内力不够练龙形剑法。\n"}

      true ->
        :ok
    end
  end

  @doc "LPC query_skill_name：按等级取龙形剑最高招式名"
  def query_skill_name(level), do: Skill.skill_name_from(@actions, level)

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1), do: Skill.pick_action(@actions, level, rng)

  @impl true
  def query_action(level, rng, _attacker), do: query_action(level, rng)

  @impl true
  def perform_list() do
    %{
      "xian" => Kantele.Combat.Skills.Performs.LongxingJian.Xian,
      "kong" => Kantele.Combat.Skills.Performs.LongxingJian.Kong
    }
  end

  @doc "招式表数据（供 score/look/准备门槛等消费）"
  def actions(), do: @actions
end
