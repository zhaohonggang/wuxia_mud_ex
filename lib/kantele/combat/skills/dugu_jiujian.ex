defmodule Kantele.Combat.Skills.DuguJiujian do
  @moduledoc """
  独孤九剑（对应 ExKantele.Combat.Skills.DuguJiujian）
  
  双表切换：普通招式表 @actions / 无招境界 @actions2
  """
  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Combat.Skill

  # 招式表：普通招式
  @actions [
    %{
      "action" => "但见$N挺身而上，$w一旋，一招仿佛泰山剑法的「来鹤清泉」直刺$n的$l",
      "force" => 290,
      "attack" => 145,
      "dodge" => 95,
      "parry" => 105,
      "damage" => 160,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N奇诡地向$n挥出「泉鸣芙蓉」、「鹤翔紫盖」、「石廪书声」、「天柱云气」及「雁回祝融」衡山五神剑",
      "force" => 410,
      "attack" => 135,
      "dodge" => 135,
      "parry" => 175,
      "damage" => 270,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N剑随身转，续而刺出十九剑，竟然是华山「玉女十九剑」，但奇的是这十九剑便如一招，手法之快，直是匪夷所思",
      "force" => 310,
      "attack" => 115,
      "dodge" => 75,
      "parry" => 105,
      "damage" => 205,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N剑势忽缓而不疏，剑意有余而不尽，化恒山剑法为一剑，向$n慢慢推去",
      "force" => 280,
      "attack" => 125,
      "dodge" => 55,
      "parry" => 125,
      "damage" => 160,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N剑意突焕气象森严，便似千军万马奔驰而来，长枪大戟，黄沙千里，尽括嵩山剑势击向$n",
      "force" => 340,
      "attack" => 160,
      "dodge" => 65,
      "parry" => 95,
      "damage" => 220,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "却见$N身随剑走，左边一拐，右边一弯，剑招也是越转越加狠辣，竟化「泰山十八盘」为一剑攻向$n",
      "force" => 250,
      "attack" => 135,
      "dodge" => 85,
      "parry" => 105,
      "damage" => 210,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N剑招突变，使出衡山的「一剑落九雁」，削向$n的$l，怎知剑到中途，突然转向，大出$n意料之外",
      "force" => 240,
      "attack" => 105,
      "dodge" => 125,
      "parry" => 175,
      "damage" => 180,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N吐气开声，一招似是「独劈华山」，手中$w向下斩落，直劈向$n的$l",
      "force" => 345,
      "attack" => 125,
      "dodge" => 115,
      "parry" => 145,
      "damage" => 210,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N手中$w越转越快，使的居然是衡山的「百变千幻云雾十三式」，剑式有如云卷雾涌，旁观者不由得目为之眩",
      "force" => 350,
      "attack" => 145,
      "dodge" => 165,
      "parry" => 185,
      "damage" => 250,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N含笑抱剑，气势庄严，$w轻挥，尽融「达摩剑」为一式，闲舒地刺向$n",
      "force" => 330,
      "attack" => 135,
      "dodge" => 95,
      "parry" => 125,
      "damage" => 260,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N举起$w运使「太极剑」剑意，划出大大小小无数个圆圈，无穷无尽源源不绝地缠向$n",
      "force" => 230,
      "attack" => 105,
      "dodge" => 285,
      "parry" => 375,
      "damage" => 140,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N神声凝重，$w上劈下切左右横扫，挟雷霆万钧之势逼往$n，「伏摩剑」的剑意表露无遗",
      "force" => 330,
      "attack" => 185,
      "dodge" => 135,
      "parry" => 155,
      "damage" => 280,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "却见$N突然虚步提腰，使出酷似武当「蜻蜓点水」的一招",
      "force" => 180,
      "attack" => 95,
      "dodge" => 285,
      "parry" => 375,
      "damage" => 130,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N运剑如风，剑光霍霍中反攻$n的$l，尝试逼$n自守，剑招似是「伏魔剑」的「龙吞式」",
      "force" => 270,
      "attack" => 155,
      "dodge" => 135,
      "parry" => 165,
      "damage" => 260,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N突然运剑如狂，一手关外的「乱披风剑法」，猛然向$n周身乱刺乱削",
      "force" => 330,
      "attack" => 145,
      "dodge" => 175,
      "parry" => 255,
      "damage" => 220,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N满场游走，东刺一剑，西刺一剑，令$n莫明其妙，分不出$N剑法的虚实",
      "force" => 310,
      "attack" => 165,
      "dodge" => 115,
      "parry" => 135,
      "damage" => 270,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N抱剑旋身，转到$n身后，杂乱无章地向$n刺出一剑，不知使的是什么剑法",
      "force" => 330,
      "attack" => 135,
      "dodge" => 175,
      "parry" => 215,
      "damage" => 225,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N突然一剑点向$n的$l，虽一剑却暗藏无数后着，$n手足无措，不知如何是好",
      "force" => 360,
      "attack" => 160,
      "dodge" => 150,
      "parry" => 285,
      "damage" => 210,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N剑挟刀势，大开大阖地乱砍一通，但招招皆击在$n攻势的破绽，迫得$n不得不守",
      "force" => 510,
      "attack" => 225,
      "dodge" => 135,
      "parry" => 175,
      "damage" => 190,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N反手横剑刺向$n的$l，这似有招似无招的一剑，威力竟然奇大，$n难以看清剑招来势",
      "force" => 334,
      "attack" => 135,
      "dodge" => 155,
      "parry" => 185,
      "damage" => 280,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N举剑狂挥，迅速无比地点向$n的$l，却令人看不出其所用是什么招式",
      "force" => 380,
      "attack" => 125,
      "dodge" => 145,
      "parry" => 215,
      "damage" => 230,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N随手一剑指向$n，落点正是$n的破绽所在，端的是神妙无伦，不可思议",
      "force" => 370,
      "attack" => 135,
      "dodge" => 185,
      "parry" => 255,
      "damage" => 238,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N脸上突现笑容，似乎已看破$n的武功招式，胸有成竹地一剑刺向$n的$l",
      "force" => 390,
      "attack" => 155,
      "dodge" => 185,
      "parry" => 275,
      "damage" => 230,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N将$w随手一摆，但见$n自己向$w撞将上来，神剑之威，当真人所难测",
      "force" => 410,
      "attack" => 155,
      "dodge" => 185,
      "parry" => 195,
      "damage" => 280,
      "damage_type" => "刺伤"
    }
  ]

  # action2：“无招”状态下的招式表（威力远超常招）
  @actions2 [
    %{
      "action" => "但见$N手中$w破空长吟，平平一剑刺向$n，毫无招式可言",
      "force" => 600,
      "attack" => 300,
      "dodge" => 300,
      "parry" => 300,
      "damage" => 460,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N揉身欺近，轻描淡写间随意刺出一剑，简单之极，无招无式",
      "force" => 600,
      "attack" => 300,
      "dodge" => 300,
      "parry" => 300,
      "damage" => 460,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N身法飘逸，神态怡然，剑意藏于胸中，手中$w随意挥洒而出，独孤九剑已到了收发自如的境界",
      "force" => 600,
      "attack" => 300,
      "dodge" => 300,
      "parry" => 300,
      "damage" => 460,
      "damage_type" => "刺伤"
    }
  ]

  @impl true
  def id(), do: "dugu-jiujian"

  # LPC 的 valid_enable 读 this_player() 的独孤九剑等级：>=30 才可用于 sword，
  # 否则只能 parry。无角色上下文时走保守分支（仅 parry）。
  @impl true
  def valid_enable(usage), do: usage == "parry"

  @impl true
  def valid_enable(usage, character) do
    if Skill.skill_of(character, id()) >= 30 do
      usage in ["sword", "parry"]
    else
      usage == "parry"
    end
  end

  @impl true
  def practice_cost(), do: %{qi: 0, neili: 0}

  # LPC 的 query_action 是**均匀** random(sizeof(table))，既不按 lvl 过滤也不用 NewRandom；
  # 两张表按 `me->query("can_learn/dugu-jiujian/nothing")` 切换（无招境界 → action2）。
  # LPC `valid_learn(object me)`（源 dugu-jiujian.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    personality = personality_of(character)

    cond do
      Skill.wielding?(character) and Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你必须先找一把剑才能练剑法。\n"}

      Stats.int(stats) < 39 ->
        {:error, "你的天资不足，无法理解独孤九剑的剑意。\n"}

      Skill.mark?(character, "can_learn/dugu-jiujian/nothing") and
        Stats.con(stats) < 36 and Stats.dex(stats) < 36 ->
        {:error, "你先天根骨或身法不足，无法体会独孤九剑的剑意。\n"}

      personality == "心狠手辣" ->
        {:error, "你一心想杀尽敌人，没能理解独孤九剑的的真正含义。\n"}

      personality == "阴险奸诈" ->
        {:error, "你一心想怎么学好剑法去害人，结果没能理解独孤九剑。\n"}

      personality == "光明磊落" ->
        {:error, "你心中暗道：什么独孤九剑，乱七八糟的，没有半点气势。\n"}

      Stats.skill(stats, "sword") < 100 ->
        {:error, "你的基本剑法造诣太浅，无法理解独孤九剑。\n"}

      Stats.skill(stats, "sword") < lvl ->
        {:error, "你的基本剑法造诣有限，无法理解更高深的独孤九剑。\n"}

      true ->
        :ok
    end
  end

  # LPC `difficult_level()`：`can_learn/dugu-jiujian/nothing` 权限位为 1000，否则 600。
  @impl true
  def difficult_level(_stats, character) do
    if Skill.mark?(character, "can_learn/dugu-jiujian/nothing"), do: 1000, else: 600
  end

  @impl true
  def difficult_level(_stats), do: 600

  @impl true
  def query_action(_level, rng \\ &:rand.uniform/1), do: pick_uniform(@actions, rng)

  @impl true
  def query_action(_level, rng, attacker) do
    if Skill.mark?(attacker, "can_learn/dugu-jiujian/nothing") do
      pick_uniform(@actions2, rng)
    else
      pick_uniform(@actions, rng)
    end
  end

  defp pick_uniform([], _rng), do: %{}
  defp pick_uniform(table, rng), do: Enum.at(table, Skill.lpc_random(rng, length(table)))

  # LPC query_effect_parry：只在使用 sword 类武器时生效。
  @impl true
  def query_effect_parry(%{weapon_skill_type: type}) when type != "sword", do: 0

  def query_effect_parry(stats) when is_map(stats) and not is_map_key(stats, :weapon_skill_type),
    do: 0

  def query_effect_parry(stats) when is_map(stats) do
    level = Stats.skill(stats, "dugu-jiujian")

    cond do
      level < 90 -> 0
      level < 100 -> 50
      level < 125 -> 55
      level < 150 -> 60
      level < 175 -> 65
      level < 200 -> 70
      level < 225 -> 75
      level < 250 -> 80
      level < 275 -> 90
      level < 325 -> 100
      level < 350 -> 110
      true -> 120
    end
  end

  def query_effect_parry(_), do: 0

  @impl true
  def valid_damage(attacker, victim, damage, _action, rng) do
    victim_dugu = Map.get(victim.skills, "dugu-jiujian", 0)
    victim_weapon = victim.weapon_name
    victim_busy = Map.get(victim, :busy, 0)

    if victim_dugu < 120 or victim_weapon == nil or victim_busy != 0 do
      {damage, nil}
    else
      mp = Map.get(attacker.skills, "count", 0)
      ap = Map.get(attacker.skills, "parry", 0) + mp
      dp = div(Map.get(victim.skills, "parry", 0), 2) + victim_dugu

      if div(ap, 2) + rng.(max(ap, 1)) - 1 < dp do
        msg =
          case rng.(9) - 1 do
            0 -> "$n踏前一步，剑式斜指$P右臂，想要使$P闪身而退。\n"
            1 -> "$n以攻为守，以进为退，凝神运气向$P猛攻快打地挥出方位大异的泰山「快活三」三剑。\n"
            2 -> "$n剑法突变，剑势伸缩不定，奔腾矫夭，逆使嵩山剑法的「天外玉龙」企图迫使$P变招。\n"
            3 -> "$n突然一剑点向$P的$l，虽一剑却暗藏无数后着，$P手足无措，攻势不由自主停了下来。\n"
            4 -> "$n不闪不避，举剑闪电般使出「叠翠浮青」反削$P的$l，想挡过你此招。\n"
            5 -> "$n突然使出青城派松风剑法的「鸿飞冥冥」，长剑对着$P一绞，企图突破$P的攻势。\n"
            6 -> "$n挺剑一招象是「白云出岫」回刺$P的$l，企图将$P的攻势化解。\n"
            7 -> "$n不退反进，身如飘风，一式「天柱云气」动向无定，挡住了$P的进攻。\n"
            _ -> "$n不退反进，使出恒山剑招「绵里藏针」，森森剑气充溢四周！架开了$P的这招。\n"
          end

        {0, msg}
      else
        {damage, nil}
      end
    end
  end

  @impl true
  def hit_ob(_attacker, _victim, _damage_bonus, _factor, _rng), do: {0, nil}

  # LPC `skill_improved`（dugu-jiujian.c:602）：int/3 作随机上限，分别递进
  # can_perform/dugu/qi（>120 级，破气式）与 can_perform/dugu/po（>150 级，总破式）；
  # 标记达到 100 后通晓，并三次 improve_skill("martial-cognize")。HIC/HIW 色码。
  @impl true
  def skill_improved(stats, %{meta: meta} = character) do
    lvl = Stats.skill(stats, id())
    i = div(Stats.int(stats), 3)
    marks = Map.get(meta, :marks, %{})

    {marks, notices, stats, character} =
      dugu_improve(stats, character, marks, "can_perform/dugu/qi", "破气式", lvl, 120, i)

    {marks, notices2, stats, character} =
      dugu_improve(stats, character, marks, "can_perform/dugu/po", "总破式", lvl, 150, i)

    {stats, notices ++ notices2, character}
  end

  defp dugu_improve(stats, character, marks, _key, _style, lvl, threshold, _i)
       when lvl <= threshold,
       do: {marks, [], stats, character}

  defp dugu_improve(stats, character, marks, key, style, _lvl, _threshold, i) do
    cond do
      Map.get(marks, key, 0) > 100 ->
        {marks, [], stats, character}

      Skill.mark?(character, "can_learn/dugu-jiujian/nothing") ->
        {marks, [], stats, character}

      true ->
        increment = if i > 0, do: :rand.uniform(i) - 1, else: 0
        current = Map.get(marks, key, 0)
        new_value = current + increment
        new_marks = Map.put(marks, key, new_value)
        character = %{character | meta: %{character.meta | marks: new_marks}}

        if new_value < 100 do
          notices = ["\e[1;36m你对独孤九剑「\e[1;37m#{style}\e[1;36m」有了新的领悟。\e[0m\n"]
          {new_marks, notices, stats, character}
        else
          {stats, character, _, _} = SkillUpgrade.improve(stats, "martial-cognize", character)
          {stats, character, _, _} = SkillUpgrade.improve(stats, "martial-cognize", character)
          {stats, character, _, _} = SkillUpgrade.improve(stats, "martial-cognize", character)
          notices = ["\e[1;36m你通晓了独孤九剑「\e[1;37m#{style}\e[1;36m」的奥秘。\e[0m\n"]
          {new_marks, notices, stats, character}
        end
    end
  end

  @impl true
  def perform_list() do
    %{
      "jue" => Kantele.Combat.Skills.Performs.DuguJiujian.Jue,
      "po" => Kantele.Combat.Skills.Performs.DuguJiujian.Po,
      "qi" => Kantele.Combat.Skills.Performs.DuguJiujian.Qi,
      "yi" => Kantele.Combat.Skills.Performs.DuguJiujian.Yi
    }
  end

  defp random(res) when res < 1, do: 0
  defp random(res), do: :rand.uniform(res)

  # LPC `me->query("character")`：天性。本端口未建模 register 流程 → 恒 nil，
  # 与 LPC 未设定时 `query()` 返回 0 等价（`nil == "X"` 假、`nil != "X"` 真）。
  defp personality_of(%{meta: meta}) when is_map(meta), do: Map.get(meta, :character)
  defp personality_of(_character), do: nil
end
