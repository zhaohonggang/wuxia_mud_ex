defmodule Kantele.Combat.Skills.XianglongZhang do
  @moduledoc """
  武学实装「xianglong-zhang」（源 xianglong-zhang.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill, skill_improved
  - perform/exert 路由骨架见 tmp/perf_out/xianglong_zhang/
  """

  use Kantele.Combat.Skill

  # LPC xianglong-zhang.c: string main_skill() { return "xianglong-zhang"; }
  @impl true
  def main_skill, do: "xianglong-zhang"

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `xianglong-zhang.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 降龙掌之极意 ",
    "lvl" => 300,
    "skill_name" => "极意",
    "damage_type" => "内伤"
  }

  @actions [
    %{
      "action" => "$N双掌平平提到胸前，神色沉重的缓缓施出「亢龙有悔」推向$n",
      "force" => 640,
      "attack" => 220,
      "parry" => 100,
      "dodge" => 10,
      "damage" => 130,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N突然身形飞起，双掌居高临下一招「飞龙在天」拍向$n的$l",
      "force" => 580,
      "attack" => 200,
      "parry" => 80,
      "dodge" => 5,
      "damage" => 100,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N右掌一招「见龙在田」，迅捷无比地劈向$n的$l",
      "force" => 520,
      "attack" => 150,
      "parry" => 145,
      "dodge" => 40,
      "damage" => 100,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N双掌施出一招「鸿渐于陆」，隐隐带着风声拍向$n的$l",
      "force" => 560,
      "attack" => 180,
      "parry" => 130,
      "dodge" => 15,
      "damage" => 110,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N左掌聚成拳状，右掌一招「潜龙勿用」缓缓推向$n的$l",
      "force" => 580,
      "attack" => 190,
      "parry" => 130,
      "dodge" => 10,
      "damage" => 90,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N施出一招「利涉大川」，右掌插腰，左掌劈向$n的$l",
      "force" => 550,
      "attack" => 150,
      "parry" => 180,
      "dodge" => 20,
      "damage" => 110,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N使出「突如其来」，右掌从不可能的角度向$n的$l推出",
      "force" => 520,
      "attack" => 160,
      "parry" => 150,
      "dodge" => 40,
      "damage" => 90,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N大吼一声，双掌使出「震惊百里」，不顾一切般击向$n",
      "force" => 690,
      "attack" => 220,
      "parry" => 75,
      "dodge" => -10,
      "damage" => 120,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N使出降龙十八掌之「或跃在渊」，向$n的$l连续拍出数掌",
      "force" => 530,
      "attack" => 150,
      "parry" => 140,
      "dodge" => 30,
      "damage" => 140,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N身形滑动，双掌使一招「双龙取水」一前一后按向$n的$l",
      "force" => 560,
      "attack" => 170,
      "parry" => 115,
      "dodge" => 50,
      "damage" => 100,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N使出「鱼跃于渊」，身形飞起，双掌并在一起向$n的$l劈下",
      "force" => 550,
      "attack" => 185,
      "parry" => 100,
      "dodge" => 30,
      "damage" => 110,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N双掌立起，使出降龙十八掌中的「时乘六龙」向$n连砍六下",
      "force" => 570,
      "attack" => 180,
      "parry" => 110,
      "dodge" => 50,
      "damage" => 110,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N使出「密云不雨」，左掌封住$n的退路，右掌斜斜地劈向$l",
      "force" => 560,
      "attack" => 170,
      "parry" => 120,
      "dodge" => 15,
      "damage" => 100,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N使出降龙十八掌一势「损则有孚」，双掌软绵绵地拍向$n的$l",
      "force" => 590,
      "attack" => 175,
      "parry" => 100,
      "dodge" => 15,
      "damage" => 80,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N脚下一转，突然欺到$n身前，一招「龙战于野」拍向$n的$l",
      "force" => 580,
      "attack" => 180,
      "parry" => 95,
      "dodge" => 10,
      "damage" => 110,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "却见$N门户大开，蓦地施出一招「履霜冰至」向$n的$l劈去",
      "force" => 660,
      "attack" => 200,
      "parry" => 90,
      "dodge" => -20,
      "damage" => 100,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N嗔目大喝，使出「羝羊触蕃」，双掌由下往上击向$n的$l",
      "force" => 520,
      "attack" => 160,
      "parry" => 130,
      "dodge" => 40,
      "damage" => 110,
      "lvl" => 100,
      "damage_type" => "震伤"
    },
    %{
      "action" => "$N左掌护胸，右掌使一招「神龙摆尾」上下晃动着击向$n的$l",
      "force" => 520,
      "attack" => 150,
      "parry" => 120,
      "dodge" => 60,
      "damage" => 80,
      "lvl" => 100,
      "damage_type" => "震伤"
    }
  ]

  @impl true
  def id(), do: "xianglong-zhang"

  # LPC xianglong-zhang.c mapping sub_skills：技能升级时整表失效，需重新演练合成。
  @sub_skills ~w(
    kanglong-youhui feilong-zaitian jianlong-zaitian hongjian-yulu
    qianlong-wuyong lishe-dachuan turu-qilai zhenjing-baili
    huoyue-zaiyuan shuanglong-qushui yuyue-yuyuan shicheng-liulong
    miyun-buyu sunze-youfu longzhan-yuye lvshuang-bingzhi
    diyang-chufan shenlong-baiwei
  )

  @impl true
  def skill_improved(stats) do
    Enum.reduce(@sub_skills, stats, fn name, acc -> Stats.delete_skill(acc, name) end)
  end

  # LPC hit_ob：damage_bonus>=150、自身>=150 级、bonus/6 > 对手 con 时追加断肋创伤
  @impl true
  def hit_ob(attacker, victim, damage_bonus, _factor, rng) do
    lvl = Map.get(attacker.skills, "xianglong-zhang", 0)

    if damage_bonus >= 150 and lvl >= 150 and
         div(damage_bonus, 6) > Map.get(victim, :con, 0) do
      {div(damage_bonus - 80, 3), xianglong_msg(rng)}
    else
      {0, nil}
    end
  end

  defp xianglong_msg(rng) do
    case rng.(2) - 1 do
      0 -> "只听$n前胸「咔嚓」一声脆响，竟像是肋骨断折的声音。\n"
      _ -> "$n一声惨叫，胸前「咔嚓咔嚓」几声脆响，口中鲜血狂喷。\n"
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  @impl true
  def practice_cost(), do: %{qi: 120, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练降龙十八掌必须空手。\n"}

      character.meta.vitals.qi < 150 ->
        {:error, "你的体力太低了。\n"}

      # LPC：cost = me->query_skill("xianglong-zhang", 1) / 5 + 90
      character.meta.vitals.neili <
          div(Stats.skill(character.meta.stats, "xianglong-zhang"), 5) + 90 ->
        {:error, "你的内力不够练降龙十八掌。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 xianglong-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)
    personality = personality_of(character)

    cond do
      personality == "阴险奸诈" ->
        {:error, "你心中暗想：这武功难练得紧，学它做甚？\n"}

      Stats.str(stats) < 36 ->
        {:error, "你的先天膂力孱弱，难以修炼降龙十八掌。\n"}

      Stats.con(stats) < 32 ->
        {:error, "你的先天根骨孱弱，难以修炼降龙十八掌。\n"}

      Stats.skill(stats, "force") < 300 ->
        {:error, "你的内功火候不够，难以修炼降龙十八掌。\n"}

      not is_nil(max_neili) and max_neili < 3000 ->
        {:error, "你的内力修为不足，难以修炼降龙十八掌。\n"}

      Stats.skill(stats, "strike") < 180 ->
        {:error, "你的基本掌法火候不够，难以修炼降龙十八掌。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法水平有限，难以领会更高深的降龙十八掌。\n"}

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
  #   attack = query_skill("strike",1)/4    + random(query_skill("strike",1)/2)
  #   dodge  = query_skill("dodge",1)/6  + random(query_skill("force",1)/3)
  #   parry  = query_skill("parry",1)/6  + random(query_skill("parry",1)/3)
  #   damage = query_skill("force",1)/4  + random(query_skill("strike",1)/2)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "strike")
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
      "fei" => Kantele.Combat.Skills.Performs.XianglongZhang.Fei,
      "hui" => Kantele.Combat.Skills.Performs.XianglongZhang.Hui,
      "qu" => Kantele.Combat.Skills.Performs.XianglongZhang.Qu,
      "zhen" => Kantele.Combat.Skills.Performs.XianglongZhang.Zhen
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil

  # LPC `me->query("character")`：天性。本端口未建模 register 流程 → 恒 nil，
  # 与 LPC 未设定时 `query()` 返回 0 等价（`nil == "X"` 假、`nil != "X"` 真）。
  defp personality_of(%{meta: meta}) when is_map(meta), do: Map.get(meta, :character)
  defp personality_of(_character), do: nil
end
