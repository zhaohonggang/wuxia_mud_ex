defmodule Kantele.Combat.Skills.KuihuaMogong do
  @moduledoc """
  武学实装「kuihua-mogong」（源 kuihua-mogong.c）

  葵花魔功（`inherit FORCE` 的绝学内功）。LPC 的招式表变量名是 **`actionf`** 而不是
  `action`（全库仅这 6 个绝学如此），`translate_skill.exs` 只认 `action`，所以
  生成时整表丢失 —— 本文件已按源补回：

  - `@actions`：`actionf`，空手时用（6 式）
  - `@actions_weapon`：`actionw`，持械时用（6 式）

  LPC 的选招是 `weapon ? actionw[random(sizeof(actionw))] : actionf[random(sizeof(actionw))]`
  —— 注意**两张表长度不同时用 `sizeof(actionw)` 索引 `actionf` 是源里的 off-by-one**，
  这里按各自表的长度选（`Kantele.Combat.Skill.pick_action_for/5`），不照抄该缺陷。

  `valid_combo(combo) == "kuihua-mogong"` 引擎暂无 combo 回调，未迁移。
  `valid_force` 恒 1、`double_attack` 恒 1（引擎默认）。

  未迁移：`perform`/`exert` 的具体效果、`difficult_level`、`practice_skill` 门槛
  （路由骨架已由 `perform_list`/`exert_list` 给出）。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions [
    %{
      "action" => "$N倏的近前，身形快极，手指戳向$n的$l",
      "force" => 410,
      "attack" => 182,
      "parry" => 60,
      "dodge" => 215,
      "damage" => 190,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N扑向前来，身形如同鬼魅，令人难以捉摸，手指忽的刺向$n的$l",
      "force" => 410,
      "attack" => 180,
      "parry" => 70,
      "dodge" => 224,
      "damage" => 200,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N身形一转，手指刺出，直指$n的$l",
      "force" => 430,
      "attack" => 175,
      "parry" => 50,
      "dodge" => 220,
      "damage" => 210,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N飘然远去，忽又进前，速度快的不可思议，一指如闪电般刺向$n的$l",
      "force" => 445,
      "attack" => 180,
      "parry" => 65,
      "dodge" => 255,
      "damage" => 190,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N身体一晃，突然飞起一脚，踢向$n的$l",
      "force" => 450,
      "attack" => 200,
      "parry" => 55,
      "dodge" => 250,
      "damage" => 200,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N足下疾走，身形变幻莫测，突然一指插向$n的$l",
      "force" => 450,
      "attack" => 215,
      "parry" => 55,
      "dodge" => 285,
      "damage" => 220,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
  ]

  @actions_weapon [
    %{
      "action" => "$N倏的近前，身形快极，手中的$w戳向$n的$l",
      "force" => 460,
      "attack" => 200,
      "parry" => 40,
      "dodge" => 150,
      "damage" => 300,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N扑向前来，身形如同鬼魅，令人难以捉摸，手中的$w忽的刺向$n的$l",
      "force" => 490,
      "attack" => 185,
      "parry" => 45,
      "dodge" => 160,
      "damage" => 300,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N身形一转，$w刺出，直指$n的$l",
      "force" => 465,
      "attack" => 210,
      "parry" => 45,
      "dodge" => 180,
      "damage" => 300,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N飘然远去，忽又进前，速度快的不可思议，$w如闪电般刺向$n的$l",
      "force" => 480,
      "attack" => 190,
      "parry" => 55,
      "dodge" => 195,
      "damage" => 300,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N身体一晃，突然飞起一脚踢向$n的下阴，蓦的又收回，反手$w刺向$n的$l",
      "force" => 500,
      "attack" => 220,
      "parry" => 57,
      "dodge" => 180,
      "damage" => 300,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N足下疾走，身形变幻莫测，突然一扬手，$w飞也似的插向$n的$l",
      "force" => 520,
      "attack" => 260,
      "parry" => 50,
      "dodge" => 195,
      "damage" => 300,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
  ]

  @impl true
  def id(), do: "kuihua-mogong"

  # LPC kuihua-mogong.c: int double_attack() { return 1; }
  @impl true
  def double_attack, do: true

  # LPC hit_ob（combatd.c:707 force 路径）：门控 busy、random(2)==0、对手非活物、
  # damage_bonus<120、neili<300、action_flag==0、skill<200 → 不触发。
  # 本引擎无 busy/action_flag/living 通道，按「非 busy、action_flag 已置、对手存活」近似。
  # LPC 实际效果是多段 COMBAT_D->do_attack 递归连击，单轮无此通道，仅还原文案
  # 「化分为无数身影」（hit_msg 去重标志未建模，按首次展示）。自耗内力未建模。
  @impl true
  def hit_ob(attacker, victim, db, _factor, rng) do
    lvl = Map.get(attacker.skills, id(), 0)

    if Kantele.Combat.Engine.rand(rng, 2) == 0 or db < 120 or
         attacker.neili < 300 or lvl < 200 do
      {0, nil}
    else
      name = if is_nil(attacker.weapon_name), do: "手指", else: "手中" <> attacker.weapon_name

      msg =
        "\n霎时间只见$N身子猛摆，顿时化分为无数身影，#{name}宛若流星般分从不同的方位同时刺向$n！\n"

      {0, msg, []}
    end
  end

  @impl true
  def valid_damage(attacker, victim, damage, _action, rng) do
    if Map.get(victim.skills, "kuihua-mogong", 0) < 210 or
         Map.get(victim.mapped, "dodge") != "kuihua-mogong" do
      {damage, nil}
    else
      mp = Map.get(attacker.skills, "count", 0)
      ap = Map.get(attacker.skills, "dodge", 0) + mp
      dp = div(Map.get(victim.skills, "dodge", 0), 2) + Map.get(victim.skills, "kuihua-mogong", 0)

      if div(ap, 2) + rng.(max(ap, 1)) - 1 < dp do
        {0, kuihua_msg(rng)}
      else
        if mp >= 100 do
          {damage, kuihua_fail_msg(rng)}
        else
          {damage, nil}
        end
      end
    end
  end

  defp kuihua_msg(rng) do
    case rng.(4) - 1 do
      0 -> "$N眼睛一花，$n已没了踪影。突然$n从身后拍了一下$N的头，轻轻跃开。\n"
      1 -> "$N眼前一花，似乎见到$n身形一晃，但随即又见$n回到原地，却似从未离开。\n"
      2 -> "$n尖啸一声，忽然身子一转已不见了踪影，$N只觉耳边风声不断，但随即又见$n回到了原地。\n"
      _ -> "忽然间，只见$n腰枝一摆，顿时出现无数个$n的影子，$N却无法辨别出$n的方位。\n"
    end
  end

  defp kuihua_fail_msg(rng) do
    case rng.(4) - 1 do
      0 -> "$N眼睛一花，$n已没了踪影。可是$N精通易理，丝毫不为所乱，尽自出招。\n"
      1 -> "$N眼前一花，似乎见到$n身形一晃。$N一声冷笑，已瞬间看破招中虚实。\n"
      2 -> "$n身形飘忽，有如鬼魅，转了几转，可是$N理也不理，连续数招径直攻出。\n"
      _ -> "突然间白影急晃，$n身形顿时化分成万千身影，可是$N不假思索，追身攻上，更是巧妙无方。\n"
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["unarmed", "sword", "dodge", "parry", "force"]

  # LPC `valid_learn(object me)`（源 kuihua-mogong.c）
  # 末段 `for (usage_skills)` 循环按数组顺序展开为 5 门（源内首命中即返回，
  # 展开后条件互斥顺序一致，行为等价）。
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    personality = personality_of(character)
    cognize = Stats.skill(stats, "martial-cognize")

    cond do
      stats.combat_exp < 3_000_000 ->
        {:error, "你觉得葵花魔功深奥之极，凭自己的战斗经验一时间难以领会。\n"}

      cognize < 150 ->
        {:error, "你觉得葵花魔功过于深奥之极，以自己的武学修养全然无法明白。\n"}

      personality != "阴险奸诈" and personality != "心狠手辣" and personality != "国士无双" ->
        {:error, "你看了葵花魔功这些阴险毒辣的武功，不由的心惊肉跳，难以领会。\n"}

      Stats.dex(stats) < 38 ->
        {:error, "你觉得自己的身法不够灵动，不可能掌握这么飘缈玄奇的葵花魔功。\n"}

      Stats.int(stats) < 34 ->
        {:error, "你觉得自己的先天悟性不够，不可能领悟这么高深玄奇的葵花魔功。\n"}

      cognize < lvl and cognize < 500 ->
        {:error, "你觉得自己的武学修养有限，难以领会更高深的葵花魔功。\n"}

      Stats.skill(stats, "unarmed") < lvl ->
        {:error, "你对基本拳脚的理解还不够，无法继续领会更高深的葵花魔功。\n"}

      Stats.skill(stats, "sword") < lvl ->
        {:error, "你对基本剑法的理解还不够，无法继续领会更高深的葵花魔功。\n"}

      Stats.skill(stats, "dodge") < lvl ->
        {:error, "你对基本轻功的理解还不够，无法继续领会更高深的葵花魔功。\n"}

      Stats.skill(stats, "parry") < lvl ->
        {:error, "你对基本招架的理解还不够，无法继续领会更高深的葵花魔功。\n"}

      Stats.skill(stats, "force") < lvl ->
        {:error, "你对基本内功的理解还不够，无法继续领会更高深的葵花魔功。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_effect_dodge(object attacker, object me)`：读自身葵花魔功等级。
  # 注意首段是 `lvl <= 200`（含 200），与常见 `<` 写法不同。
  @impl true
  def query_effect_dodge(stats) do
    lvl = Stats.skill(stats, "kuihua-mogong")

    cond do
      lvl <= 200 -> 70
      lvl < 250 -> 90
      lvl < 300 -> 100
      lvl < 350 -> 115
      true -> 130
    end
  end

  # LPC `query_neili_improve(object me)`（源 kuihua-mogong.c）：`lvl*lvl*18*15/100/200`，逐步整除。
  @impl true
  def query_neili_improve(stats, _character) do
    lvl = Stats.skill(stats, "kuihua-mogong")

    div(div(lvl * lvl * 18 * 15, 100), 200)
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n微微一动，已然远去，使$N的进攻全然无用。\n",
    "$n霎时间平移了数步，如鬼如魅，使$N全然无法掌握。\n",
    "$n忽的一退，闪去天下任何追击。\n",
    "$n足不离地，腰肢猛摆，居然将$N的进攻全部躲过。\n",
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  # LPC `int difficult_level()` → 1400（研修速度分母 100 + 本值）。
  @impl true
  def difficult_level(_stats), do: 1400

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action_for(@actions, @actions_weapon, level, nil, rng)
  end

  @impl true
  def query_action(level, rng, attacker) do
    Kantele.Combat.Skill.pick_action_for(@actions, @actions_weapon, level, attacker, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @doc "持械招式表（LPC `actionw`）"
  def weapon_actions(), do: @actions_weapon

  @impl true
  def perform_list() do
    %{
      "bian" => Kantele.Combat.Skills.Performs.KuihuaMogong.Bian,
      "qiong" => Kantele.Combat.Skills.Performs.KuihuaMogong.Qiong,
      "sheng" => Kantele.Combat.Skills.Performs.KuihuaMogong.Sheng,
      "tian" => Kantele.Combat.Skills.Performs.KuihuaMogong.Tian,
      "wswd" => Kantele.Combat.Skills.Performs.KuihuaMogong.Wswd
    }
  end

  @impl true
  def exert_list() do
    %{
      "powerup" => Kantele.Combat.Skills.Performs.KuihuaMogong.Powerup,
      "roar" => Kantele.Combat.Skills.Performs.KuihuaMogong.Roar,
      "shield" => Kantele.Combat.Skills.Performs.KuihuaMogong.Shield
    }
  end

  # LPC `me->query("character")`：天性。本端口未建模 register 流程 → 恒 nil，
  # 与 LPC 未设定时 `query()` 返回 0 等价（`nil == "X"` 假、`nil != "X"` 真）。
  defp personality_of(%{meta: meta}) when is_map(meta), do: Map.get(meta, :character)
  defp personality_of(_character), do: nil
end
