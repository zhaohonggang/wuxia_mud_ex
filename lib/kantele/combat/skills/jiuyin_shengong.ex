defmodule Kantele.Combat.Skills.JiuyinShengong do
  @moduledoc """
  武学实装「jiuyin-shengong」（源 jiuyin-shengong.c）

  九阴神功（`inherit FORCE` 的绝学内功）。LPC 的招式表变量名是 **`actionf`** 而不是
  `action`（全库仅这 6 个绝学如此），`translate_skill.exs` 只认 `action`，所以
  生成时整表丢失 —— 本文件已按源补回：

  - `@actions`：`actionf`，空手时用（6 式）
  - `@actions_weapon`：`actionw`，持械时用（5 式）

  LPC 的选招是 `weapon ? actionw[random(sizeof(actionw))] : actionf[random(sizeof(actionw))]`
  —— 注意**两张表长度不同时用 `sizeof(actionw)` 索引 `actionf` 是源里的 off-by-one**，
  这里按各自表的长度选（`Kantele.Combat.Skill.pick_action_for/5`），不照抄该缺陷。

  **reborn 门控**：`usage_skills3` 只有 `force`，转世后才放开 `usage_skills` 的 9 项；
  `valid_enable/1` 走未转世分支（保守），`valid_enable/2` 读角色走完整分支。
  `valid_force` 恒 1、`double_attack` 恒 1（引擎默认）。

  未迁移：`perform`/`exert` 的具体效果、`difficult_level`、`practice_skill` 门槛
  （路由骨架已由 `perform_list`/`exert_list` 给出）。
  """

  use Kantele.Combat.Skill

  # LPC jiuyin-shengong.c: string main_skill() { return "jiuyin-shengong"; }
  @impl true
  def main_skill, do: "jiuyin-shengong"


  alias Kantele.Character.Stats

  @actions [
    %{
      "action" => "$N伸手一探，顿时气流呼啸而至，单手毫无花巧的插向$n$l",
      "force" => 510,
      "attack" => 190,
      "parry" => 90,
      "dodge" => 100,
      "damage" => 180,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N双手齐抓，幻出千万道耀眼的金光，齐齐照向$n的$l",
      "force" => 510,
      "attack" => 185,
      "parry" => 120,
      "dodge" => 90,
      "damage" => 175,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N身形一转，拳头携着疾速旋转的气流挥出，疾如闪电，势如雷霆，击向$n",
      "force" => 530,
      "attack" => 175,
      "parry" => 110,
      "dodge" => 90,
      "damage" => 200,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N移步向前，一掌不紧不慢的拍向$n的$l，空气中顿时传来一阵刺耳的暴响",
      "force" => 525,
      "attack" => 185,
      "parry" => 115,
      "dodge" => 85,
      "damage" => 185,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N身体一侧，一掌凌空劈出，一股凛冽的气流顿时澎湃涌至$n的$l处",
      "force" => 530,
      "attack" => 165,
      "parry" => 115,
      "dodge" => 90,
      "damage" => 200,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N双手合拳，蓦的张开，只听“嗤嗤”破空之声，十道劲气一齐射向$n的$l",
      "force" => 540,
      "attack" => 200,
      "parry" => 120,
      "dodge" => 115,
      "damage" => 280,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
  ]

  @actions_weapon [
    %{
      "action" => "$N攻势忽缓而不疏，$w变化无常，捉摸不定向$n慢慢卷去",
      "force" => 470,
      "attack" => 180,
      "parry" => 115,
      "dodge" => 75,
      "damage" => 225,
      "lvl" => 0,
      "damage_type" => "擦伤"
    },
    %{
      "action" => "$N手中的$w突焕气象森严，便似千军万马奔驰而来，$w就如棍棒一般横扫$n",
      "force" => 450,
      "attack" => 160,
      "parry" => 125,
      "dodge" => 85,
      "damage" => 210,
      "lvl" => 0,
      "damage_type" => "擦伤"
    },
    %{
      "action" => "$N卷起手中的$w，就如铁锤一般对着$n乱砍乱砸，没有半点章法",
      "force" => 460,
      "attack" => 175,
      "parry" => 125,
      "dodge" => 80,
      "damage" => 205,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N运用$w幻化做一个一个圆圈，似乎要将$n团团包围",
      "force" => 525,
      "attack" => 160,
      "parry" => 125,
      "dodge" => 65,
      "damage" => 190,
      "lvl" => 0,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N含笑回转$w，伸手一指，颇得拈花指之意，点向$n的$l",
      "force" => 540,
      "attack" => 180,
      "parry" => 120,
      "dodge" => 70,
      "damage" => 260,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
  ]

  @impl true
  def id(), do: "jiuyin-shengong"

  # LPC jiuyin-shengong.c: int double_attack() { return 1; }
  @impl true
  def double_attack, do: true

  # LPC hit_ob（combatd.c:707 force 路径）：空手、未 busy、random(2)!=0、damage_bonus>=120、
  # neili>=200、自身>=250 且 damage_bonus/4 > 对手 con 时，给对手追加
  # (damage_bonus-88)/2 的 qi 创伤并出文案（随机两句之一）。
  # 未建模：me->add("neili",-100) 自耗、victim->add("neili",-…) 抽干对手内力；
  # LPC 持械时返回 1（极小加成），本模型按「不触发」处理。
  @impl true
  def hit_ob(attacker, victim, db, _factor, rng) do
    lvl = Map.get(attacker.skills, id(), 0)

    if not is_nil(attacker.weapon_name) or attacker.busy > 0 or
         Kantele.Combat.Engine.rand(rng, 2) == 0 or db < 120 or attacker.neili < 200 or lvl < 250 do
      {0, nil}
    else
      if div(db, 4) > victim.con do
        extra = max(div(db - 88, 2), 0)

        msg =
          if Kantele.Combat.Engine.rand(rng, 2) == 1 do
            "$N招式陡然一变，右手成爪，猛然间抓向$n周身大穴。\n"
          else
            "$N快步上前，全身真气贯于左手食指，猛地刺$n胸口大穴！\n"
          end

        {extra, msg, []}
      else
        {0, nil}
      end
    end
  end

  @impl true
  def valid_damage(attacker, victim, damage, _action, rng) do
    if Map.get(victim.skills, "jiuyin-shengong", 0) < 150 or
         Map.get(victim.mapped, "parry") != "jiuyin-shengong" or
         Map.get(victim.mapped, "force") != "jiuyin-shengong" or
         victim.neili < 500 or not is_nil(attacker.weapon_name) or
         rng.(2) - 1 != 1 do
      {damage, nil}
    else
      ap = Map.get(attacker.skills, "force", 0) * 12 + attacker.max_neili
      dp = Map.get(victim.skills, "force", 0) * 12 + victim.neili

      if div(ap, 2) + rng.(max(ap, 1)) - 1 < dp do
        {0, jiuyin_msg(rng)}
      else
        if Map.get(attacker.skills, "count", 0) >= 100 do
          {damage, jiuyin_fail_msg(rng)}
        else
          {damage, nil}
        end
      end
    end
  end

  defp jiuyin_msg(rng) do
    case rng.(3) - 1 do
      0 -> "$n默运九阴神诀，护住全身。$N一招击中$n小腹，只觉落手处软绵绵的，力道竟消失得无影无踪。\n"
      1 -> "$N一招攻出，$n怒喝一声，不退反进，竟将$N这招逼回。\n"
      _ -> "$n面带微笑，轻描淡写间，已将$N所进攻招式全部封死。\n"
    end
  end

  defp jiuyin_fail_msg(rng) do
    case rng.(3) - 1 do
      0 -> "$n默运九阴神诀，护住全身。但是$N内力深厚无比，长叹一声，一招竟结实地打在$n身上。\n"
      1 -> "$n不退反进，试图将$N的招式逼回。但是$N招式陡然一变，$n顿时一惊，却已然中招。\n"
      _ -> "$n面带微笑，轻描淡写间欲将$N的进攻招式封死。但是$N早已看去其中玄虚，冷笑一声，$N却已中招。\n"
    end
  end

  @impl true
  def valid_enable(usage), do: usage == "force"

  @doc """
  带角色的 `valid_enable`（LPC 读 `this_player()`）：

      if (!me->query("reborn"))
          return (member_array(usage, usage_skills3) != -1);   // {"force"}
      else
          return (member_array(usage, usage_skills) != -1);    // 9 项

  未转世只能 `force`；转世后放开拳脚/爪/手法/鞭/轻功/招架等 9 项。
  """
  @impl true
  def valid_enable(usage, character) do
    if Kantele.Combat.Skill.reborn?(character) do
      usage in ["unarmed", "strike", "claw", "hand", "cuff", "dodge", "whip", "parry", "force"]
    else
      usage == "force"
    end
  end

  # LPC `valid_learn(object me)`（源 jiuyin-shengong.c）
  # 源内循环遍历 `usage_skills2`（unarmed/dodge/force）但提示串用了
  # `usage_skills[i]`（源 bug：越界索引另一数组）——此处按**实际判定**的三个
  # 基本技能给出对应中文名。
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    personality = personality_of(character)
    gender = gender_of(character)

    cond do
      personality == "狡黠多变" ->
        {:error, "九阴神功正大恢弘，气度俨然，你怎么也学不得神似。\n"}

      personality == "阴险奸诈" ->
        {:error, "九阴神功正大恢弘，气度俨然，你怎么也学不得神似。\n"}

      Stats.str(stats) < 38 ->
        {:error, "你发现自己的膂力不足，无法将九阴神功运用自如。\n"}

      Stats.con(stats) < 34 ->
        {:error, "你发现自己先天根骨不足，无法运转九阴神功。\n"}

      gender == "无性" ->
        {:error, "你无根无性，阴阳不调，难以领会高深的九阴神功。\n"}

      Stats.skill(stats, "martial-cognize") < 260 ->
        {:error, "你觉得九阴神功过于深奥，以自己的武学修养全然无法明白。\n"}

      Stats.skill(stats, "unarmed") < lvl ->
        {:error, "你对基本拳脚的理解还不够，无法继续领会更高深的九阴神功。\n"}

      Stats.skill(stats, "dodge") < lvl ->
        {:error, "你对基本轻功的理解还不够，无法继续领会更高深的九阴神功。\n"}

      Stats.skill(stats, "force") < lvl ->
        {:error, "你对基本内功的理解还不够，无法继续领会更高深的九阴神功。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_neili_improve(object me)`（源 jiuyin-shengong.c）：`lvl*lvl*22*15/100/200`，逐步整除。
  @impl true
  def query_neili_improve(stats, _character) do
    lvl = Stats.skill(stats, "jiuyin-shengong")

    div(div(lvl * lvl * 22 * 15, 100), 200)
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n动也不动，把$N震到一边。\n",
    "$n身形微微一抖，将$N迫退。\n",
    "$n手足忽的一晃，$N竟然无法进击，只能自保。\n",
    "$n轻轻一格，将天下所有进攻招数全部封死。\n",
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  # LPC `int difficult_level()` → 1200（研修速度分母 100 + 本值）。
  @impl true
  def difficult_level(_stats), do: 1200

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
      "quan" => Kantele.Combat.Skills.Performs.JiuyinShengong.Quan,
      "shou" => Kantele.Combat.Skills.Performs.JiuyinShengong.Shou,
      "xin" => Kantele.Combat.Skills.Performs.JiuyinShengong.Xin,
      "zhang" => Kantele.Combat.Skills.Performs.JiuyinShengong.Zhang,
      "zhen" => Kantele.Combat.Skills.Performs.JiuyinShengong.Zhen,
      "zhi" => Kantele.Combat.Skills.Performs.JiuyinShengong.Zhi,
      "zhua" => Kantele.Combat.Skills.Performs.JiuyinShengong.Zhua
    }
  end

  @impl true
  def exert_list() do
    %{
      "powerup" => Kantele.Combat.Skills.Performs.JiuyinShengong.Powerup,
      "roar" => Kantele.Combat.Skills.Performs.JiuyinShengong.Roar,
      "shield" => Kantele.Combat.Skills.Performs.JiuyinShengong.Shield
    }
  end

  # LPC `me->query("character")`：天性。本端口未建模 register 流程 → 恒 nil，
  # 与 LPC 未设定时 `query()` 返回 0 等价（`nil == "X"` 假、`nil != "X"` 真）。
  defp personality_of(%{meta: meta}) when is_map(meta), do: Map.get(meta, :character)
  defp personality_of(_character), do: nil

  # LPC `me->query("gender")`
  defp gender_of(%{meta: %{env: %{gender: gender}}}), do: gender
  defp gender_of(_character), do: "男性"
end
