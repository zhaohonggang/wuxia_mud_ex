defmodule Kantele.Combat.Skills.QishangQuan do
  @moduledoc """
  武学实装「qishang-quan」（源 qishang-quan.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/qishang_quan/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `qishang-quan.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 七伤拳之极意 ",
    "lvl" => 200,
    "skill_name" => "极意",
    "damage_type" => "内伤"
  }

  @actions [
    %{
      "action" => "$N气凝如山，一式「金戈铁马」，双拳蓄势而发，击向$n的$l",
      "force" => 180,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 5,
      "damage" => 10,
      "lvl" => 0,
      "damage_type" => "内伤",
      "skill_name" => "金戈铁马"
    },
    %{
      "action" => "$N身形凝重，劲发腰背，一式「木已成舟」，缓缓向$n推出",
      "force" => 220,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 5,
      "damage" => 15,
      "lvl" => 40,
      "damage_type" => "内伤",
      "skill_name" => "木已成舟"
    },
    %{
      "action" => "$N步伐轻灵，两臂伸舒如鞭，一式「水中捞月」，令$n无可躲闪",
      "force" => 250,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 15,
      "damage" => 20,
      "lvl" => 70,
      "damage_type" => "内伤",
      "skill_name" => "水中捞月"
    },
    %{
      "action" => "$N身形跃起，一式「火海刀山」，双拳当空击下，势不可挡",
      "force" => 290,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 5,
      "damage" => 30,
      "lvl" => 100,
      "damage_type" => "内伤",
      "skill_name" => "火海刀山"
    },
    %{
      "action" => "$N身形一矮，一式「土载万物」，两拳自下而上，攻向$n",
      "force" => 330,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 10,
      "damage" => 45,
      "lvl" => 120,
      "damage_type" => "内伤",
      "skill_name" => "土载万物"
    },
    %{
      "action" => "$N身形一转，一式「阴风惨惨」，攻向$n的身前身后",
      "force" => 350,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 25,
      "damage" => 60,
      "lvl" => 140,
      "damage_type" => "内伤",
      "skill_name" => "阴风惨惨"
    },
    %{
      "action" => "$N移形换位，步到拳到，一式「阳光普照」，四面八方都是拳影",
      "force" => 370,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 15,
      "damage" => 75,
      "lvl" => 150,
      "damage_type" => "内伤",
      "skill_name" => "阳光普照"
    },
    %{
      "action" => "$N长啸一声，向前踏出一步，双拳中宫直进，一式「七者皆伤」，骤然击向$n的前胸",
      "force" => 390,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 20,
      "damage" => 100,
      "lvl" => 160,
      "damage_type" => "内伤",
      "skill_name" => "七者皆伤"
    }
  ]

  @impl true
  def id(), do: "qishang-quan"

  # LPC `hit_ob(me, victim, damage_bonus)`（kungfu/skill/qishang-quan.c:133）
  #
  # `damage<150` → 0；否则先算 `damage = lvl*8000/max_neili`，再掷 `random(3)==1`：
  #   · 反噬分支（max_neili<8000 且无九阳神功且佛法<400）：若人格允许怒气
  #     （query_max_craze>0）则 `improve_craze(damage)`，再自伤 `receive_wound("qi", damage)`
  #     并 `tell_object` 私有文案；
  #   · 否则自愈 `receive_heal("qi", random(lvl/3))`。
  # 自伤/自愈/怒气/私有文案分别经 `extra[:attacker_wound|attacker_heal|
  # attacker_craze|attacker_msg]` 跨进程回传攻击方（批 61 新增通道）。
  @backlash_msg "七伤拳的反噬愈来愈强！\n"

  @impl true
  def hit_ob(attacker, _victim, damage, _factor, rng) do
    if damage < 150 do
      {0, nil}
    else
      max_neili = Map.get(attacker, :max_neili) || 0
      lvl = Skill.skill_of(attacker, id())

      if Skill.lpc_random(rng, 3) == 1 do
        backlash? =
          max_neili < 8000 and Skill.skill_of(attacker, "jiuyang-shengong") == 0 and
            Skill.skill_of(attacker, "buddhism") < 400

        if backlash? do
          wound = if max_neili > 0, do: div(lvl * 8000, max_neili), else: 0
          craze = if max_craze(Map.get(attacker, :alignment)) > 0, do: wound, else: 0

          # `tell_object` 是私有文案，只走 attacker_msg，不进房间广播
          {0, nil, [],
           %{
             attacker_wound: wound,
             attacker_craze: craze,
             attacker_msg: @backlash_msg
           }}
        else
          {0, nil, [], %{attacker_heal: Skill.lpc_random(rng, div(lvl, 3))}}
        end
      else
        {0, nil}
      end
    end
  end

  # 与 `CombatEvent.max_craze/1` 同义（clone/user/user.c CRAZE_LIMIT_1/2/3）
  defp max_craze("光明磊落"), do: 5000
  defp max_craze("心狠手辣"), do: 4000
  defp max_craze("国士无双"), do: 6000
  defp max_craze(_alignment), do: 0

  @impl true
  def valid_enable(usage), do: usage in ["cuff", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 55, neili: 61}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够练七伤拳。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 qishang-quan.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练七伤拳必须空手。\n"}

      Stats.skill(stats, "force") < 120 ->
        {:error, "你的内功火候不够，无法学七伤拳。\n"}

      not is_nil(max_neili) and max_neili < 1800 ->
        {:error, "你的内力修为不够，无法练七伤拳。\n"}

      Stats.skill(stats, "cuff") < 120 ->
        {:error, "你的基本拳法火候不够，无法练七伤拳。\n"}

      Stats.skill(stats, "cuff") < lvl ->
        {:error, "你的基本拳法水平还不够，无法领会更高深的七伤拳。\n"}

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

  # LPC（attack / parry 两项源码未给出，故不生成）：
  #   force  = query_skill("force",1)/3  + random(query_skill("force"))
  #   dodge  = query_skill("dodge",1)/6  + random(query_skill("force",1)/3)
  #   damage = query_skill("force",1)/4  + random(query_skill("cuff",1)/2)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "cuff")
    dodge = Skill.skill_of(attacker, "dodge")
    r = &Skill.lpc_random(rng, &1)

    %{
      "force" => div(force, 3) + r.(force),
      "dodge" => div(dodge, 6) + r.(div(force, 3)),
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
      "fei" => Kantele.Combat.Skills.Performs.QishangQuan.Fei,
      "shang" => Kantele.Combat.Skills.Performs.QishangQuan.Shang
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
