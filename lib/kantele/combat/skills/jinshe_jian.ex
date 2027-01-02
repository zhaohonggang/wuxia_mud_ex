defmodule Kantele.Combat.Skills.JinsheJian do
  @moduledoc """
  金蛇剑法（对照 `kungfu/skill/jinshe-jian.c`）

  剑法载体：`valid_enable("sword")` / `valid_enable("parry")`。

  绝招实现见 `lib/kantele/combat/skills/performs/jinshe_jian/`。

  学习门槛 `valid_learn/2`（int>=33 / dex>=33 / max_neili>=4000 / force>=200 / dodge>=240 / sword>=220 / martial-cognize>=220 / sword>=jinshe-jian）与
  练招消耗 `practice_cost`（LPC 扣 qi 70 / neili 70，须持剑）已按 LPC 迁移（2026-10-30）。
  LPC 的须持剑（weapon skill_type=="sword"）检查由 practice 流程把关；LPC 原文 `character`（alignment）门控为注释态，本仓未建模。招式表沿用基类占位 TODO。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # LPC 动作表（kungfu/skill/jinshe-jian.c:14-97）：8 式常规招式 + lvl=300 极意。
  # LPC `query_action` 为 action[random(sizeof(action))]（全表随机），`query_skill_name`
  # 亦随机取 skill_name。EX 按 codebase 约定用 pick_action/skill_name_random，
  # 极意（lvl 300）仅在等级 > 300 时进入选拔池，动态数值取高等级典型值。
  @actions [
    %{
      "action" => "$N使一招「金光蛇影」，手中的$w在一弹指间已向$n的$l连刺数剑",
      "force" => 190,
      "attack" => 95,
      "dodge" => 170,
      "parry" => 90,
      "damage" => 155,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "金光蛇影"
    },
    %{
      "action" => "$N使一招「蛇影万道」，手中$w狂风骤雨般地向$n的$l连攻数剑",
      "force" => 220,
      "attack" => 122,
      "dodge" => 210,
      "parry" => 120,
      "damage" => 177,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "蛇影万道"
    },
    %{
      "action" => "$N身形一转，陡地贴地跃起，手中$w灵动夭跃，一招「雪地飞蛇」疾刺$n的$l",
      "force" => 180,
      "attack" => 56,
      "dodge" => 160,
      "parry" => 70,
      "damage" => 105,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "雪地飞蛇"
    },
    %{
      "action" => "$N身形一转，一招「金蛇吞信」，手中的$w从左肋下向$n的$l戳了过去",
      "force" => 210,
      "attack" => 88,
      "dodge" => 180,
      "parry" => 90,
      "damage" => 112,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "金蛇吞信"
    },
    %{
      "action" => "$N手腕一抖，一招「金蛇狂舞」，$w挟著闪闪剑光，变幻无方逼向$n的$l",
      "force" => 240,
      "attack" => 82,
      "dodge" => 180,
      "parry" => 90,
      "damage" => 125,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "金蛇狂舞"
    },
    %{
      "action" => "$N心念电闪手腕疾振处，一招「灵蛇电闪」，$w以无法形容的速度直射$n的$l",
      "force" => 260,
      "attack" => 95,
      "dodge" => 180,
      "parry" => 100,
      "damage" => 130,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "灵蛇电闪"
    },
    %{
      "action" => "$N身形一矮，一招「蛇困愁城」，手中的$w由下往上刺向$n的$l",
      "force" => 300,
      "attack" => 102,
      "dodge" => 200,
      "parry" => 120,
      "damage" => 165,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "蛇困愁城"
    },
    %{
      "action" => "$N手中$w剑光暴长，一招「金蛇化龙」，如千年蛇蝎往$n$l咬去",
      "force" => 320,
      "attack" => 120,
      "dodge" => 220,
      "parry" => 140,
      "damage" => 200,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "金蛇化龙"
    },
    %{
      "action" => "$N凝神静气，使出极招「金蛇剑之极意」",
      "force" => 250,
      "attack" => 150,
      "dodge" => 100,
      "parry" => 100,
      "damage" => 150,
      "lvl" => 300,
      "damage_type" => "刺伤",
      "skill_name" => "极意"
    }
  ]

  @impl true
  def id(), do: "jinshe-jian"

  # LPC `hit_ob(me, victim)`（kungfu/skill/jinshe-jian.c:183，**活跃版本**）
  #
  # 源码里还有一个 arity-3 的 9 连击 `hit_ob`（109-179 行），但它整段在
  # `/* … */` 注释块内，是死代码，不实装。活跃版读 `query_temp("handing")`
  # （手持金蛇锥，EX 为 `Fighter.handing`），要求 throwing 且 jinshe-zhui≥100。
  # 过门后固定自耗 50 内力；`random(10)==1` → 攻击方忙 1、对手忙
  # `1+random(lvl2/50)`；否则 `random(6)==1` → 追加 `(lvl2-80)/2` 创伤 + 文案。
  # 两处文案 LPC 用 `weapon->name()` / `victim->name()` 显式拼接，这里同形。
  @coil_prefix "\n$N剑锋一转，手中"
  @coil_suffix "犹如灵蛇般地舞动着，竟将$n周身缠绕。\n"
  @wound_prefix "只见"
  @wound_suffix "脸色一变，皱了一下眉头！\n"

  @impl true
  def hit_ob(attacker, victim, _damage, _factor, rng) do
    weapon = Map.get(attacker, :weapon_name)
    handing = Map.get(attacker, :handing)
    lvl2 = Skill.skill_of(attacker, "jinshe-zhui")

    if (Map.get(attacker, :neili) || 0) < 300 or
         Map.get(attacker.mapped || %{}, "sword") != id() or
         not is_binary(weapon) or Map.get(attacker, :weapon_skill_type) != "sword" or
         not is_map(handing) or Map.get(handing, :skill_type) != "throwing" or lvl2 < 100 do
      {0, nil}
    else
      if Skill.lpc_random(rng, 10) == 1 do
        victim_busy = 1 + Skill.lpc_random(rng, div(lvl2, 50))

        {0, @coil_prefix <> weapon <> @coil_suffix, [{"busy", %{"rounds" => victim_busy}}],
         %{attacker_neili: 50, attacker_busy: 1}}
      else
        if Skill.lpc_random(rng, 6) == 1 do
          {div(lvl2 - 80, 2), @wound_prefix <> (Map.get(victim, :name) || "") <> @wound_suffix,
           [], %{attacker_neili: 50}}
        else
          {0, nil, [], %{attacker_neili: 50}}
        end
      end
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["sword", "parry"]

  # LPC valid_learn 要求 int>=33 / dex>=33 / max_neili>=4000 / force>=200 / dodge>=240 / sword>=220 / martial-cognize>=220 / sword>=jinshe-jian
  # （须持剑检查 weapon skill_type=="sword" 沿用 practice 流程把关；alignment 注释门控未建模）
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      Stats.int(stats) < 33 ->
        {:error, "你先天悟性不足，无法领悟金蛇剑法。\n"}

      Stats.dex(stats) < 33 ->
        {:error, "你先天身法不足，无法修习金蛇剑法。\n"}

      not is_nil(max_neili) and max_neili < 4000 ->
        {:error, "你的内力修为不够，没有办法练金蛇剑法。\n"}

      Stats.skill(stats, "force") < 200 ->
        {:error, "你的基本内功火候不够，没有办法练金蛇剑法。\n"}

      Stats.skill(stats, "dodge") < 240 ->
        {:error, "你的基本轻功火候不够，没有办法练金蛇剑法。\n"}

      Stats.skill(stats, "sword") < 220 ->
        {:error, "你的基本剑法火候不够，没有办法练金蛇剑法。\n"}

      Stats.skill(stats, "martial-cognize") < 220 ->
        {:error, "你的武学修养不足，没有办法领悟金蛇剑法。\n"}

      Stats.skill(stats, "sword") < Stats.skill(stats, id()) ->
        {:error, "你的基本剑法水平有限，无法领会更高深的金蛇剑法。\n"}

      true ->
        :ok
    end
  end

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @doc "练招消耗：LPC practice_skill 扣 qi 70 / neili 70（须持剑，由 practice 流程把关）"
  @impl true
  def practice_cost(), do: %{qi: 70, neili: 70}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你必须先找一把剑才能练剑法。\n"}

      character.meta.vitals.qi < 80 ->
        {:error, "你的气不够，没有办法练习金蛇剑法。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够，没有办法练习金蛇剑法。\n"}

      true ->
        :ok
    end
  end

  @doc "LPC query_skill_name：随机返回金蛇剑招式名"
  def query_skill_name(_level), do: Skill.skill_name_random(@actions)

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1), do: Skill.pick_action(@actions, level, rng)

  @impl true
  def query_action(level, rng, _attacker), do: query_action(level, rng)

  @impl true
  def perform_list() do
    %{
      "kun" => Kantele.Combat.Skills.Performs.JinsheJian.Kun,
      "shi" => Kantele.Combat.Skills.Performs.JinsheJian.Shi,
      "wan" => Kantele.Combat.Skills.Performs.JinsheJian.Wan
    }
  end

  @doc "招式表数据（供 score/look/准备门槛等消费）"
  def actions(), do: @actions
end
