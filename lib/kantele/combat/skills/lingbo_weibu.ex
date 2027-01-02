defmodule Kantele.Combat.Skills.LingboWeibu do
  @moduledoc """
    凌波微步（对照 `kungfu/skill/lingbo-weibu.c`）
  
    轻功载体：`valid_enable("dodge")`。
  
    绝招实现见 `lib/kantele/combat/skills/performs/lingbo_weibu/`。
  
    **已迁移**：`valid_learn/2` 门槛（LPC 要求 dex>=30、max_neili>=3000+lvl*15，lvl 上限 300）——
    已实现 `valid_learn(stats, character)`：dex>=30 / max_neili>=3000+lvl*15
    （取 character.meta.vitals.max_neili）。`practice_cost()` = `%{qi: 65, neili: 65}`
    （LPC 扣 qi65/neili65）。
  
    差异（核对说明）：
    - LPC `valid_damage`/`query_effect_dodge` 被动（身法幻影抵消伤害）与
      `dodge_msg` 未建模。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  @impl true
  def id(), do: "lingbo-weibu"

  @impl true
  def valid_damage(attacker, victim, damage, _action, rng) do
    if Map.get(victim.skills, "lingbo-weibu", 0) < 100 do
      {damage, nil}
    else
      mp = Map.get(attacker.skills, "count", 0)
      ap = Map.get(attacker.skills, "dodge", 0) + mp
      dp = div(Map.get(victim.skills, "dodge", 0), 2) + Map.get(victim.skills, "lingbo-weibu", 0)

      if div(ap, 2) + rng.(max(ap, 1)) - 1 < dp do
        {0, lingbo_msg(rng)}
      else
        if mp >= 100 do
          {damage, lingbo_fail_msg(rng)}
        else
          {damage, nil}
        end
      end
    end
  end

  defp lingbo_msg(rng) do
    case rng.(4) - 1 do
      0 -> "$n身子轻轻晃动，$N眼前顿时出现了无数个$n的幻影，令$N完全无法辨出虚实。\n"
      1 -> "$n往旁边歪歪斜斜的迈出一步，却恰好令$N的攻击失之毫厘。\n"
      2 -> "$N这一招来的好快，然后$n一闪，似乎不费半点力气，却将$N这一招刚好避开。\n"
      _ -> "$n轻轻一跃，已不见了踪影，$N心中大骇，却又见$n擦肩奔过，当真令人思索菲仪。\n"
    end
  end

  defp lingbo_fail_msg(rng) do
    case rng.(4) - 1 do
      0 -> "只见$n微微一笑，身子轻轻晃动，顿时出现了无数个$n的幻影，可是$N精通易理，将其中虚实辨得清清楚楚。\n"
      1 -> "$n往旁边歪歪斜斜的迈出一步，然而$N错步跟随，方位毫厘不差。\n"
      2 -> "$n一闪，似乎不费半点力气，却将$N这一招刚好避开，可是$N招中有招，进攻却是不止。\n"
      _ -> "但见$n轻轻一跃，已不见了踪影，$N不假思索，反身出招，更是巧妙无方。\n"
    end
  end

  @impl true
  def valid_enable(usage), do: usage == "dodge"

  # LPC valid_learn(object me)：dex>=30 + max_neili>=3000+lvl*15（lvl 上限 300）。
  # LPC 无空手要求（轻功可持械），故不加持械门。
  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @impl true
  def valid_learn(stats, character) do
    lvl = min(Stats.skill(stats, id()), 300)
    max_neili = max_neili_of(character)

    cond do
      Stats.dex(stats) < 30 ->
        {:error, "你先天身法太差，无法学习凌波微步。\n"}

      not is_nil(max_neili) and max_neili < 3000 + lvl * 15 ->
        {:error, "你试着走了两步，顿觉胸口烦恶之极，看来是内力不济。\n"}

      true ->
        :ok
    end
  end

  @doc "练习消耗：LPC practice_skill 扣 qi 65 / neili 65"
  @impl true
  def practice_cost(), do: %{qi: 65, neili: 65}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太差了，难以练习凌波微步。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够了，无法练习凌波微步。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_effect_dodge(object attacker, object me)`：读自身凌波微步等级，attacker 不参与。
  @impl true
  def query_effect_dodge(stats) do
    lvl = Stats.skill(stats, "lingbo-weibu")

    cond do
      lvl < 50 -> 0
      lvl < 100 -> 30
      lvl < 150 -> 50
      lvl < 200 -> 80
      lvl < 250 -> 100
      lvl < 300 -> 120
      lvl < 350 -> 140
      true -> 160
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "可是$n侧身一让，$N这一招扑了个空。\n",
    "却见$n足不点地，往旁窜开数尺，躲了开去。\n",
    "$n身形微晃，有惊无险地避开了$N这一招。\n",
    "$n跨出几步，落点怪异莫测，让$N这一招没有发挥任何作用。\n",
    "$n自顾自的走出几步，浑然不理$N出招攻向何处。\n",
    "$N这一招眼看就要击中，可是$n往旁边一让，去点之妙，实在是匪夷所思。\n",
    "$n往前一迈，忽然后退，恰恰避开$N这一招，有惊无险。\n"
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  @impl true
  def query_action(_level, _rng \\ &:rand.uniform/1), do: %{}

  @impl true
  def perform_list() do
    %{"ling" => Kantele.Combat.Skills.Performs.LingboWeibu.Ling}
  end
end
