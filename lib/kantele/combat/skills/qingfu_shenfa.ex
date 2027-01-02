defmodule Kantele.Combat.Skills.QingfuShenfa do
  @moduledoc """
  武学实装「qingfu-shenfa」（源 qingfu-shenfa.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, query_effect_dodge, valid_damage
  - perform/exert 路由骨架见 tmp/perf_out/qingfu_shenfa/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "qingfu-shenfa"

  @impl true
  def valid_damage(attacker, victim, damage, _action, rng) do
    if Map.get(victim.skills, "qingfu-shenfa", 0) < 100 or rng.(2) - 1 != 1 do
      {damage, nil}
    else
      mp = Map.get(attacker.skills, "count", 0)
      ap = Map.get(attacker.skills, "dodge", 0) + mp
      dp = div(Map.get(victim.skills, "dodge", 0), 2) + Map.get(victim.skills, "qingfu-shenfa", 0)

      if div(ap, 2) + rng.(max(ap, 1)) - 1 < dp do
        {0, qingfu_msg(rng)}
      else
        if mp >= 100 do
          {damage, qingfu_fail_msg(rng)}
        else
          {damage, nil}
        end
      end
    end
  end

  defp qingfu_msg(rng) do
    case rng.(2) - 1 do
      0 -> "只见$n长啸一声犹如一只蝙蝠一样纵身而起，于半空倒立，$N这招却扑了个空。\n"
      _ -> "但见$n身法轻盈无比，忽然跃高忽而落下，令$N完全无从攻击。\n"
    end
  end

  defp qingfu_fail_msg(rng) do
    case rng.(2) - 1 do
      0 -> "只见$n长啸一声犹如一只蝙蝠一样纵身而起，于半空倒立，可是$N精通易理，将其中虚实辨得清清楚楚。\n"
      _ -> "但见$n身法轻盈无比，忽然跃高忽而落下，$N不假思索，飞身出招，更是巧妙无方。\n"
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 50, neili: 55}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 60 ->
        {:error, "你的体力太低了，不能练青蝠身法。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的内力不够练青蝠身法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 qingfu-shenfa.c）
  @impl true
  def valid_learn(stats, _character) do
    cond do
      Stats.dex(stats) < 26 ->
        {:error, "你先天身法太差，无法学习青蝠身法。\n"}

      Stats.skill(stats, "dodge") < 100 ->
        {:error, "你轻功根基不足，无法学习青蝠身法。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_effect_dodge(object attacker, object me)`：读自身青蝠身法等级，attacker 不参与。
  @impl true
  def query_effect_dodge(stats) do
    lvl = Stats.skill(stats, "qingfu-shenfa")

    cond do
      lvl < 50 -> 0
      lvl < 100 -> 10
      lvl < 150 -> 20
      lvl < 200 -> 30
      lvl < 250 -> 40
      lvl < 300 -> 50
      lvl < 350 -> 60
      true -> 80
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "只见$n一招「福满乾坤」，身形陡然纵起，躲过了$N这一招。\n",
    "$n一式「五蝠献寿」，身形晃动，向一旁飘出，避开了$N这一招。。\n$n使出「洞天福地」，一个空心筋斗向后翻出，避开了$N的凌厉攻势。\n",
    "$n一招「云龙百蝠」，身随意转，$N只觉眼前一花，$n已绕至$N的身后。\n"
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
