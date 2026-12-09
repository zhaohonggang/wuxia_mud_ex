defmodule Kantele.Combat.Skills.YuenvJian do
  @moduledoc """
  武学实装「yuenv-jian」（源 yuenv-jian.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/yuenv_jian/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `yuenv-jian.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 越女剑之极意 ",
    "lvl" => 350,
    "skill_name" => "极意",
    "damage_type" => "刺伤"
  }

  @actions [
    %{
      "action" => "$N手中$w轻轻点向$n的$l，迅疾无比",
      "force" => 100,
      "attack" => 130,
      "parry" => 12,
      "dodge" => 120,
      "damage" => 70,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N长跃而起，手中的$w挽了一个剑花，猛然刺向$n",
      "force" => 120,
      "attack" => 140,
      "parry" => 15,
      "dodge" => 125,
      "damage" => 84,
      "lvl" => 20,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N使出回身侧步，手中的$w斜刺$n的$l",
      "force" => 140,
      "attack" => 140,
      "parry" => 10,
      "dodge" => 130,
      "damage" => 100,
      "lvl" => 50,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N却身提步，手中的$w似挡飞挡，似进非进，忽的直刺$n",
      "force" => 160,
      "attack" => 160,
      "parry" => 10,
      "dodge" => 138,
      "damage" => 110,
      "lvl" => 75,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N手中$w颤动的极快，只幌得$n眼花撩乱，浑不知从何攻来",
      "force" => 180,
      "attack" => 180,
      "parry" => 12,
      "dodge" => 145,
      "damage" => 125,
      "lvl" => 100,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N剑柄提起，剑尖下指，有如提壶斟酒，直挥$n的$l",
      "force" => 200,
      "attack" => 185,
      "parry" => 18,
      "dodge" => 150,
      "damage" => 130,
      "lvl" => 130,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N手中$w由内自外一刺，没有任何花巧，然而来是快得不可思议",
      "force" => 220,
      "attack" => 210,
      "parry" => 15,
      "dodge" => 155,
      "damage" => 140,
      "lvl" => 160,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N轻叹一声，手中的$w化作一到长弧点向$n",
      "force" => 240,
      "attack" => 230,
      "parry" => 22,
      "dodge" => 170,
      "damage" => 150,
      "lvl" => 200,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N一抖手中的$w，挽出数个剑花，笼罩了$n",
      "force" => 260,
      "attack" => 250,
      "parry" => 25,
      "dodge" => 185,
      "damage" => 155,
      "lvl" => 225,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N一声轻笑，手中$w幻化作满天星点，不知刺向$n的何处",
      "force" => 320,
      "attack" => 280,
      "parry" => 30,
      "dodge" => 220,
      "damage" => 180,
      "lvl" => 250,
      "damage_type" => "刺伤"
    }
  ]

  @impl true
  def id(), do: "yuenv-jian"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "sword"]

  # LPC `hit_ob(me, victim, damage_bonus, i, attack_time)`（kungfu/skill/yuenv-jian.c:165）
  #
  # `attack_time = lvl/40`（上限 7）。七道门（busy / neili<200 /
  # `sword*3/5 + random(sword) < 对手 dodge` / `is_attacking` /
  # 映射剑法不是 yuenv-jian / lvl<120）任一成立 → 0。
  # 过门后：峨嵋弟子 `count = lvl/10`（**非峨嵋 count 保持 0**）；临时
  # `apply/attack` 与 `apply/damage` 各加 `count`；`start_busy(1+random(attack_time/2))`、
  # 自耗 `attack_time*20` 内力；循环 `attack_time` 次 `do_attack(me, victim, weapon, 0)`，
  # 每轮开打前若对手不忙且 `random(2)` 成立则令其忙 1 轮。末尾 `return 1`。
  #
  # **LPC 缺陷（有意不复现）**：收尾写的是 `add_temp("apply/attack", count)`（应为
  # `-count`），照抄会让攻击加成永久累积。本引擎的临时加成只作用于追加轮次，
  # 故按**本意**回滚，差异已登记在 `docs/skill-hit_ob-移植计划.zh-CN.md` §2.1。
  @multi_msg_prefix "\n霎那间，只见$N手中"
  @multi_msg_suffix "轻盈灵动，优美华丽，不带一丝尘俗之气，却将$n攻得无暇反击！\n"

  @impl true
  def hit_ob(attacker, victim, _damage, _factor, rng) do
    lvl = Skill.skill_of(attacker, id())
    neili = Map.get(attacker, :neili) || 0
    # LPC 读的是基本技能原始等级（不含 enable 映射叠加）
    sword = Skill.raw_skill_of(attacker, "sword")
    dodge = Skill.raw_skill_of(victim, "dodge")

    attack_time = min(div(lvl, 40), 7)

    cond do
      (Map.get(attacker, :busy) || 0) > 0 ->
        {0, nil}

      true ->
        # LPC `ap*3/5 + random(ap) < dp`：random 在 neili/mapped 两道门之前求值
        roll = Skill.lpc_random(rng, sword)

        if neili < 200 or div(sword * 3, 5) + roll < dodge or
             Map.get(attacker, :is_attacking, false) or
             Map.get(attacker.mapped || %{}, "sword") != id() or lvl < 120 or
             attack_time < 1 do
          {0, nil}
        else
          count = if Map.get(attacker, :family_name) == "峨嵋派", do: div(lvl, 10), else: 0
          busy = 1 + Skill.lpc_random(rng, div(attack_time, 2))
          weapon = Map.get(attacker, :weapon_name) || "长剑"

          {0, @multi_msg_prefix <> weapon <> @multi_msg_suffix, [],
           %{
             attacker_neili: attack_time * 20,
             extra_attacks: %{
               count: attack_time,
               attack: count,
               damage: count,
               busy: busy,
               victim_busy: true
             }
           }}
        end
    end
  end

  @impl true
  def practice_cost(), do: %{qi: 64, neili: 65}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你的体力不够练越女剑术。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不足以练越女剑术。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 yuenv-jian.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)
    gender = gender_of(character)

    cond do
      gender != "女性" ->
        {:error, "你练来练去觉得这个剑法还是适合女性练习！\n"}

      Stats.dex(stats) < 36 ->
        {:error, "你先天身法不足，无法修炼越女剑术。\n"}

      Stats.skill(stats, "dodge") < 200 ->
        {:error, "你的轻功火候不到，无法运用越女剑术。\n"}

      Stats.skill(stats, "sword") < 200 ->
        {:error, "你的剑术功底不行，难以领会越女剑术。\n"}

      not is_nil(max_neili) and max_neili < 1200 ->
        {:error, "你的内力太差，无法学习越女剑术。\n"}

      Stats.skill(stats, "sword") < lvl ->
        {:error, "你的基本剑法水平有限，无法领会更高深的越女剑术。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "末式「极意」的静态部分（动态数值需角色上下文，见 `query_action/3`）"
  def ultimate(), do: @ultimate

  # LPC `query_action(object me, object weapon)` 末式按 me 的武学等级实时生成数值
  @impl true
  def query_action(level, rng, attacker) do
    Skill.pick_action_with_ultimate(
      @actions,
      level,
      attacker,
      @ultimate,
      &ultimate_values/2,
      rng
    )
  end

  # LPC：
  #   force  = query_skill("force",1)/2  + random(query_skill("force",1))
  #   attack = query_skill("sword",1)/4    + random(query_skill("sword",1)/2)
  #   dodge  = query_skill("dodge",1)/6  + random(query_skill("force",1)/3)
  #   parry  = query_skill("parry",1)/6  + random(query_skill("parry",1)/3)
  #   damage = query_skill("force",1)/4  + random(query_skill("sword",1)/2)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "sword")
    dodge = Skill.skill_of(attacker, "dodge")
    parry = Skill.skill_of(attacker, "parry")
    r = &Skill.lpc_random(rng, &1)

    %{
      "force" => div(force, 2) + r.(force),
      "attack" => div(atk, 4) + r.(div(atk, 2)),
      "dodge" => div(dodge, 6) + r.(div(force, 3)),
      "parry" => div(parry, 6) + r.(div(parry, 3)),
      "damage" => div(force, 4) + r.(div(atk, 2))
    }
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def perform_list() do
    %{
      "xin" => Kantele.Combat.Skills.Performs.YuenvJian.Xin
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil

  # LPC `me->query("gender")`
  defp gender_of(%{meta: %{env: %{gender: gender}}}), do: gender
  defp gender_of(_character), do: "男性"
end
