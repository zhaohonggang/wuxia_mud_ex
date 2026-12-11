defmodule Kantele.Combat.Skills.BaihuaCuoquan do
  @moduledoc """
  武学实装「baihua-cuoquan」（源 baihua-cuoquan.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill, skill_improved
  - perform/exert 路由骨架见 tmp/perf_out/baihua_cuoquan/
  """

  use Kantele.Combat.Skill

  # LPC baihua-cuoquan.c: string main_skill() { return "baihua-cuoquan"; }
  @impl true
  def main_skill, do: "baihua-cuoquan"


  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 第 13 式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `baihua-cuoquan.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 百花错拳之极意 ",
    "lvl" => 200,
    "skill_name" => "极意",
    "damage_type" => "瘀伤"
  }

  @actions [
    %{
      "action" => "$N单手上抬，一招查拳的「冲天炮」，对准$n的$l猛击下去",
      "force" => 420,
      "attack" => 130,
      "parry" => 45,
      "dodge" => 45,
      "damage" => 80,
      "lvl" => 0,
      "damage_type" => "砸伤"
    },
    %{
      "action" => "$N一招燕青拳的「白鹤亮翅」，身子已向左转成弓箭步，两臂向后成钩手，呼\\n",
      "force" => 512,
      "attack" => 145,
      "parry" => 75,
      "dodge" => 10,
      "damage" => 85,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N往后一纵，施展小擒拿手的手法，双手对着$n$l处的关节直直抓去",
      "force" => 410,
      "attack" => 170,
      "parry" => 35,
      "dodge" => 35,
      "damage" => 178,
      "lvl" => 0,
      "damage_type" => "抓伤"
    },
    %{
      "action" => "$N左拳拉开，右拳转臂回扰，一招少林的少林长拳突然击出，带着许许风声贯向$n",
      "force" => 460,
      "attack" => 150,
      "parry" => 60,
      "dodge" => 62,
      "damage" => 90,
      "lvl" => 30,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "只见$N运足气力，使出八极拳中的「八极翻手式」，双掌对着$n的$l平平攻去",
      "force" => 480,
      "attack" => 160,
      "parry" => 40,
      "dodge" => 40,
      "damage" => 85,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N大喝一声，左手往$n身后一抄，右掌往$n反手击去，正是八卦掌的招式",
      "force" => 510,
      "attack" => 155,
      "parry" => 30,
      "dodge" => 30,
      "damage" => 95,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N提气游走，左手护胸，右手一招游身八卦掌的「游空探爪」，迅速拍向$n$l",
      "force" => 510,
      "attack" => 150,
      "parry" => 45,
      "dodge" => 45,
      "damage" => 110,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "只见$N拉开架式，双手将武当派的绵掌使得密不透风，招招不离$n的$l",
      "force" => 460,
      "attack" => 155,
      "parry" => 160,
      "dodge" => 160,
      "damage" => 105,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N突然飞身一跃而起，双手握做爪状，朝着$n的$l猛然抓去，凛然是鹰爪功的招式",
      "force" => 470,
      "attack" => 185,
      "parry" => 60,
      "dodge" => 60,
      "damage" => 155,
      "lvl" => 0,
      "damage_type" => "抓伤"
    },
    %{
      "action" => "只见$N身形一矮，双手翻滚，合抱为圈，一招太极拳「云手」直拿$n的$l",
      "force" => 350,
      "attack" => 90,
      "parry" => 230,
      "dodge" => 210,
      "damage" => 65,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "只见$N跨前一步，左手一记大擒拿手护住上盘，右手顺势一带，施一招摔碑手击向$n",
      "force" => 520,
      "attack" => 155,
      "parry" => 37,
      "dodge" => 41,
      "damage" => 103,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N一个转身，趁$n不备，反手将$n牢牢抱住猛的朝地面摔去，竟然是蒙古的摔角招式",
      "force" => 560,
      "attack" => 185,
      "parry" => 60,
      "dodge" => 75,
      "damage" => 125,
      "lvl" => 0,
      "damage_type" => "摔伤"
    }
  ]

  @impl true
  def id(), do: "baihua-cuoquan"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "unarmed"]

  @impl true
  def practice_cost(), do: %{qi: 80, neili: 120}

  @impl true
  def practice_check(character) do
    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练百花错拳必须空手。\n"}

      character.meta.vitals.qi < 100 ->
        {:error, "你现在手足酸软，休息一下再练吧。\n"}

      character.meta.vitals.neili < 150 ->
        {:error, "你的内力不够了。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 baihua-cuoquan.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练百花错拳必须空手。\n"}

      Stats.int(stats) < 28 ->
        {:error, "你的先天悟性太差，无法学习百花错拳。\n"}

      Stats.dex(stats) < 23 ->
        {:error, "你的先天身法孱弱，无法学习百花错拳。\n"}

      not is_nil(max_neili) and max_neili < 3000 ->
        {:error, "你的内力修为远远不足，难以练习百花错拳。\n"}

      Stats.skill(stats, "force") < 250 ->
        {:error, "你的内功火候尚浅，无法学习百花错拳。\n"}

      Stats.skill(stats, "unarmed") < 150 ->
        {:error, "你的拳脚根基有限，无法体会百花错拳要诣。\n"}

      Stats.skill(stats, "cuff") < 100 ->
        {:error, "你的拳法根基有限，无法体会百花错拳要诣。\n"}

      Stats.skill(stats, "claw") < 100 ->
        {:error, "你的爪法根基有限，无法体会百花错拳要诣。\n"}

      Stats.skill(stats, "strike") < 100 ->
        {:error, "你的掌法根基有限，无法体会百花错拳要诣。\n"}

      Stats.skill(stats, "unarmed") < lvl ->
        {:error, "你的拳脚根基火候不足，无法领会更高深的百花错拳。\n"}

      true ->
        :ok
    end
  end

  # LPC try_to_learn_quan 门5：首次学会 baihua-cuoquan 时，将 13 子武艺设为 level 10。
  @impl true
  def skill_improved(stats) do
    if Stats.skill(stats, id()) == 1 do
      sub_skills =
        ~w(cha-quan baji-quan changquan liuhe-quan yanqing-quan shaolin-quan
           bagua-zhang bazhen-zhang wudang-zhang huzhao-shou yingzhao-shou
           xiao-qinna da-qinna)a

      Enum.reduce(sub_skills, stats, fn skill, acc ->
        Stats.set_skill(acc, skill, 10)
      end)
    else
      stats
    end
  end

  @doc "第 13 式「极意」的静态部分（动态数值需角色上下文，见 `query_action/3`）"
  def ultimate(), do: @ultimate

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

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
  #   force  = query_skill("force",1)/2   + random(query_skill("force",1))
  #   attack = query_skill("unarmed",1)/4 + random(query_skill("unarmed",1)/2)
  #   dodge  = query_skill("dodge",1)/6   + random(query_skill("force",1)/3)
  #   parry  = query_skill("parry",1)/6   + random(query_skill("parry",1)/3)
  #   damage = query_skill("force",1)/4   + random(query_skill("unarmed",1)/2)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    unarmed = Skill.skill_of(attacker, "unarmed")
    dodge = Skill.skill_of(attacker, "dodge")
    parry = Skill.skill_of(attacker, "parry")
    r = &Skill.lpc_random(rng, &1)

    %{
      "force" => div(force, 2) + r.(force),
      "attack" => div(unarmed, 4) + r.(div(unarmed, 2)),
      "dodge" => div(dodge, 6) + r.(div(force, 3)),
      "parry" => div(parry, 6) + r.(div(parry, 3)),
      "damage" => div(force, 4) + r.(div(unarmed, 2))
    }
  end

  @doc """
  命中回调（LPC `hit_ob`）

  门槛：`damage >= 150` 且 `skill >= 150`；再过 `damage / 6 > 对方 con`，
  命中则追加创伤 `(damage - 100) / 3`。

  LPC 前置还有一段狂怒加伤（`baihua-cuoquan.c:281-282`）：

      if (me->query_craze() > 2000 && me->query("jianu"))
              damage_bonus += me->query("jianu");

  该段在两道门槛**之前**执行，故门槛判定用的是加伤后的值。
  `craze` / `jianu` 由 `Kantele.Combat.Craze` 管理（见
  `docs/combat-jianu-craze-移植计划.zh-CN.md`）。
  """
  @impl true
  def hit_ob(attacker, victim, damage_bonus, _factor, _rng) do
    skill = Map.get(attacker.skills, "baihua-cuoquan", 0)
    con = Map.get(victim, :con, 0)

    # LPC baihua-cuoquan.c:281-282 狂怒加伤（先于两道门槛）
    damage_bonus =
      if Map.get(attacker, :craze, 0) > 2000 do
        damage_bonus + Map.get(attacker, :jianu, 0)
      else
        damage_bonus
      end

    cond do
      damage_bonus < 150 ->
        {0, nil}

      skill < 150 ->
        {0, nil}

      div(damage_bonus, 6) > con ->
        {div(damage_bonus - 100, 3), "只听$n前胸「咔嚓」一声脆响，竟像是肋骨断折的声音。\n"}

      true ->
        {0, nil}
    end
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def perform_list() do
    %{
      "hong" => Kantele.Combat.Skills.Performs.BaihuaCuoquan.Hong,
      "luan" => Kantele.Combat.Skills.Performs.BaihuaCuoquan.Luan,
      "yi" => Kantele.Combat.Skills.Performs.BaihuaCuoquan.Yi
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
