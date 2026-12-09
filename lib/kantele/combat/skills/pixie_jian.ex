defmodule Kantele.Combat.Skills.PixieJian do
  @moduledoc """
  武学实装「pixie-jian」（源 pixie-jian.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：difficult_level, hit_ob, perform_action_file, practice_skill, query_effect_dodge, valid_damage, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/pixie_jian/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `pixie-jian.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 辟邪剑之极意 ",
    "lvl" => 300,
    "skill_name" => "极意",
    "damage_type" => "刺伤"
  }

  @actions [
    %{
      "action" => "突然之间，白影急幌，$N向后滑出丈余，立时又回到了原地",
      "force" => 160,
      "attack" => 40,
      "parry" => 30,
      "dodge" => 120,
      "damage" => 150,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "白影急幌"
    },
    %{
      "action" => "$N右手伸出，在$n手腕上迅速无比的一按，$n险些击中自己小腹",
      "force" => 180,
      "attack" => 50,
      "parry" => 30,
      "dodge" => 135,
      "damage" => 160,
      "lvl" => 20,
      "damage_type" => "刺伤",
      "skill_name" => "自己小腹"
    },
    %{
      "action" => "蓦地里$N猱身而上，蹿到$n的身后，又跃回原地",
      "force" => 225,
      "attack" => 60,
      "parry" => 35,
      "dodge" => 155,
      "damage" => 170,
      "lvl" => 40,
      "damage_type" => "刺伤",
      "skill_name" => "猱身而上"
    },
    %{
      "action" => "$N突然间招法一变，$w忽伸忽缩，招式诡奇绝伦。$n惊骇之中方寸大乱",
      "force" => 230,
      "attack" => 70,
      "parry" => 40,
      "dodge" => 160,
      "damage" => 180,
      "lvl" => 60,
      "damage_type" => "刺伤",
      "skill_name" => "招法一变"
    },
    %{
      "action" => "$N身形飘忽，有如鬼魅，转了几转，移步到$n的左侧",
      "force" => 240,
      "attack" => 80,
      "parry" => 50,
      "dodge" => 170,
      "damage" => 200,
      "lvl" => 80,
      "damage_type" => "刺伤",
      "skill_name" => "有如鬼魅"
    },
    %{
      "action" => "$N一声冷笑，蓦地里疾冲上前，一瞬之间，与$n相距已不到一尺，$w随即递出",
      "force" => 260,
      "attack" => 70,
      "parry" => 40,
      "dodge" => 165,
      "damage" => 220,
      "lvl" => 100,
      "damage_type" => "刺伤",
      "skill_name" => "疾冲上前"
    },
    %{
      "action" => "$N喝道：“好！”，便即拔出$w，反手刺出，跟着转身离去",
      "force" => 300,
      "attack" => 90,
      "parry" => 45,
      "dodge" => 180,
      "damage" => 230,
      "lvl" => 120,
      "damage_type" => "刺伤",
      "skill_name" => "反手刺出"
    },
    %{
      "action" => "$n只觉眼前一花，似乎见到$N身形一幌，但随即又见$N回到原地，却似从未离开",
      "force" => 340,
      "attack" => 80,
      "parry" => 40,
      "dodge" => 185,
      "damage" => 250,
      "lvl" => 140,
      "damage_type" => "刺伤",
      "skill_name" => "眼前一花"
    },
    %{
      "action" => "$N向后疾退，$n紧追两步，突然间$N闪到$n面前，手中$w直指$n的$l",
      "force" => 380,
      "attack" => 100,
      "parry" => 50,
      "dodge" => 190,
      "damage" => 270,
      "lvl" => 160,
      "damage_type" => "刺伤",
      "skill_name" => "向后疾退"
    },
    %{
      "action" => "$N蓦地冲到$n面前，手中$w直刺$n右眼！$n慌忙招架，不想$N的$w突然转向",
      "force" => 410,
      "attack" => 130,
      "parry" => 55,
      "dodge" => 210,
      "damage" => 300,
      "lvl" => 180,
      "damage_type" => "刺伤",
      "skill_name" => "直刺右眼"
    },
    %{
      "action" => "$N飞身跃起，$n抬眼一望，但见得$N从天直落而下，手中$w刺向$n的$l",
      "force" => 440,
      "attack" => 130,
      "parry" => 50,
      "dodge" => 230,
      "damage" => 320,
      "lvl" => 200,
      "damage_type" => "刺伤",
      "skill_name" => "飞身跃起"
    },
    %{
      "action" => "$N腰枝猛摆，$n眼前仿佛突然出现了七八个$N，七八只$w一起刺向$n",
      "force" => 480,
      "attack" => 140,
      "parry" => 60,
      "dodge" => 270,
      "damage" => 340,
      "lvl" => 220,
      "damage_type" => "刺伤",
      "skill_name" => "腰枝猛摆"
    }
  ]

  @impl true
  def id(), do: "pixie-jian"

  # LPC pixie-jian.c: int double_attack() { return 1; }
  @impl true
  def double_attack, do: true

  # LPC hit_ob：damage_bonus>80、random(10)>=5、且（有 guimai 特技或本技能>=200 级）
  # 时追加出血创伤。`special_skill/guimai` 未建模，仅按等级门；LPC 另有
  # `receive_wound("jing", …)`，本模型 Round 只结算 qi 创伤，故仅保留 qi 部分。
  @impl true
  def hit_ob(attacker, _victim, damage_bonus, _factor, rng) do
    lvl = Map.get(attacker.skills, "pixie-jian", 0)

    if damage_bonus > 80 and rng.(10) - 1 >= 5 and lvl >= 200 do
      if rng.(3) - 1 != 0 do
        {div(damage_bonus - 80, 4), "只见$n不寒而栗，身上数处地方渗出血丝！\n"}
      else
        {div(damage_bonus - 80, 5), "只见$n神情恍惚，鲜血从身上数个穴位渗出！\n"}
      end
    else
      {0, nil}
    end
  end

  @impl true
  def valid_damage(attacker, victim, damage, _action, rng) do
    if Map.get(victim.skills, "pixie-jian", 0) < 100 do
      {damage, nil}
    else
      mp = Map.get(attacker.skills, "count", 0)
      ap = Map.get(attacker.skills, "dodge", 0) + mp
      dp = div(Map.get(victim.skills, "dodge", 0), 2) + Map.get(victim.skills, "pixie-jian", 0)

      if div(ap, 2) + rng.(max(ap, 1)) - 1 < dp do
        {0, pixie_msg(rng)}
      else
        if mp >= 100 do
          {damage, pixie_fail_msg(rng)}
        else
          {damage, nil}
        end
      end
    end
  end

  defp pixie_msg(rng) do
    case rng.(4) - 1 do
      0 -> "$N眼睛一花，$n已没了踪影。突然$n从身后拍了一下$N的头，轻轻跃开。\n"
      1 -> "$N眼前一花，似乎见到$n身形一晃，但随即又见$n回到原地，却似从未离开。\n"
      2 -> "$n身形飘忽，有如鬼魅，转了几转，移步到$N的身后，躲过了$N这一招。\n"
      _ -> "突然间白影急晃，$n向后滑出丈余，立时又回到了原地，躲过了$N这一招。\n"
    end
  end

  defp pixie_fail_msg(rng) do
    case rng.(4) - 1 do
      0 -> "$N眼睛一花，$n已没了踪影。可是$N精通易理，丝毫不为所乱，尽自出招。\n"
      1 -> "$N眼前一花，似乎见到$n身形一晃。$N一声冷笑，已瞬间看破招中虚实。\n"
      2 -> "$n身形飘忽，有如鬼魅，转了几转，可是$N理也不理，连续数招径直攻出。\n"
      _ -> "突然间白影急晃，$n向后滑出丈余，可是$N不假思索，追身攻上，更是巧妙无方。\n"
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "parry", "sword", "unarmed"]

  # LPC `valid_learn(object me)`（源 pixie-jian.c）
  # `me->query("special_skill/guimai")`（转世特技「六阴鬼脉」）本端口未建模 → 恒假，
  # 故男/女两门都生效：只有「无性」可学，与未习六阴鬼脉的 LPC 角色一致。
  # 源内 `me->receive_wound("qi", 50)` 是副作用；`valid_learn/2` 只做判定，不迁移。
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    personality = personality_of(character)
    gender = gender_of(character)

    cond do
      personality == "光明磊落" or personality == "狡黠多变" ->
        {:error, "你心中暗道：这辟邪剑法损人损己，修炼来何用。\n"}

      gender == "女性" ->
        {:error, "自古以来没听说过女人可以修习葵花宝典。\n"}

      gender == "男性" ->
        {:error, "你试着修炼辟邪剑法，霎时只觉内息忽然大乱，几欲焚身。\n"}

      Stats.int(stats) < 34 ->
        {:error, "你的天资不足，无法理解辟邪剑法的深意。\n"}

      Stats.dex(stats) < 32 ->
        {:error, "你先天身法孱弱，难以修炼辟邪剑法。\n"}

      Stats.skill(stats, "sword") < 100 ->
        {:error, "你的基本剑法造诣太浅，无法理解辟邪剑法。\n"}

      Stats.skill(stats, "dodge") < 100 ->
        {:error, "你的基本轻功造诣太浅，无法理解辟邪剑法。\n"}

      Stats.skill(stats, "parry") < 100 ->
        {:error, "你的基本架造造诣太浅，无法理解辟邪剑法。\n"}

      Stats.skill(stats, "sword") < lvl ->
        {:error, "你的基本剑法造诣有限，无法理解更高深的辟邪剑法。\n"}

      Stats.skill(stats, "dodge") < lvl ->
        {:error, "你的基本轻功造诣有限，无法理解更高深的辟邪剑法。\n"}

      Stats.skill(stats, "parry") < lvl ->
        {:error, "你的基本招架造诣有限，无法理解更高深的辟邪剑法。\n"}

      Stats.skill(stats, "unarmed") < lvl ->
        {:error, "你的基本拳脚造诣有限，无法理解更高深的辟邪剑法。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_effect_dodge(object attacker, object me)`：读自身辟邪剑法等级，attacker 不参与。
  @impl true
  def query_effect_dodge(stats) do
    lvl = Stats.skill(stats, "pixie-jian")

    cond do
      lvl < 50 -> 0
      lvl < 100 -> 30
      lvl < 150 -> 40
      lvl < 200 -> 60
      lvl < 250 -> 80
      lvl < 300 -> 100
      lvl < 350 -> 120
      true -> 130
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "突然之间，白影急幌，$n向后滑出丈余，立时又回到了原地，躲过了$N这一招。\n",
    "$n手臂回转，在$N手肘下一推，顺势闪到一旁。\n",
    "$n右手伸出，在$N手腕上迅速无比的一按，顺势跳到一旁。\n",
    "$n身形飘忽，有如鬼魅，转了几转，移步到$N的身后，躲过了$N这一招。\n",
    "$N只觉眼前一花，似乎见到$n身形一幌，但随即又见$n回到原地，却似从未离开。\n",
    "$N眼睛一花，$n已没了踪影。突然$n从身后拍了一下$N的头，轻轻跃开。\n",
    "$n嫣然一笑，诡异之极，$N竟不知如何是好，停住了攻击。\n",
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

  @impl true
  def perform_list() do
    %{
      "duo" => Kantele.Combat.Skills.Performs.PixieJian.Duo,
      "gui" => Kantele.Combat.Skills.Performs.PixieJian.Gui,
      "pi" => Kantele.Combat.Skills.Performs.PixieJian.Pi,
      "po" => Kantele.Combat.Skills.Performs.PixieJian.Po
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
