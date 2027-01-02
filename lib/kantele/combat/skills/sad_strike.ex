defmodule Kantele.Combat.Skills.SadStrike do
  @moduledoc """
  武学实装「sad-strike」（源 sad-strike.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/sad_strike/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `sad-strike.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 黯然销魂之极意 ",
    "lvl" => 350,
    "skill_name" => "极意",
    "damage_type" => "内伤"
  }

  @actions [
    %{
      "action" => "$N一招「",
      "force" => 250,
      "attack" => 40,
      "parry" => 0,
      "dodge" => 40,
      "damage" => 20,
      "lvl" => 0,
      "damage_type" => "内伤",
      "skill_name" => "杞人忧天"
    },
    %{
      "action" => "$N一招「",
      "force" => 260,
      "attack" => 45,
      "parry" => 0,
      "dodge" => 45,
      "damage" => 25,
      "lvl" => 10,
      "damage_type" => "瘀伤",
      "skill_name" => "无中生有"
    },
    %{
      "action" => "$N一招「",
      "force" => 280,
      "attack" => 50,
      "parry" => 0,
      "dodge" => 50,
      "damage" => 30,
      "lvl" => 20,
      "damage_type" => "内伤",
      "skill_name" => "拖泥带水"
    },
    %{
      "action" => "$N一招「",
      "force" => 300,
      "attack" => 55,
      "parry" => 0,
      "dodge" => 55,
      "damage" => 35,
      "lvl" => 40,
      "damage_type" => "瘀伤",
      "skill_name" => "力不从心"
    },
    %{
      "action" => "$N一招「",
      "force" => 330,
      "attack" => 60,
      "parry" => 0,
      "dodge" => 60,
      "damage" => 40,
      "lvl" => 60,
      "damage_type" => "瘀伤",
      "skill_name" => "行尸走肉"
    },
    %{
      "action" => "$N双掌平托，一招「",
      "force" => 360,
      "attack" => 70,
      "parry" => 0,
      "dodge" => 65,
      "damage" => 45,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "庸人自扰"
    },
    %{
      "action" => "$N一招「",
      "force" => 390,
      "attack" => 80,
      "parry" => 0,
      "dodge" => 70,
      "damage" => 50,
      "lvl" => 100,
      "damage_type" => "瘀伤",
      "skill_name" => "倒行逆施"
    },
    %{
      "action" => "$N一招「",
      "force" => 420,
      "attack" => 90,
      "parry" => 0,
      "dodge" => 75,
      "damage" => 55,
      "lvl" => 120,
      "damage_type" => "内伤",
      "skill_name" => "心惊肉跳"
    },
    %{
      "action" => "$N一招「",
      "force" => 460,
      "attack" => 100,
      "parry" => 0,
      "dodge" => 80,
      "damage" => 60,
      "lvl" => 140,
      "damage_type" => "瘀伤",
      "skill_name" => "废寝忘食"
    },
    %{
      "action" => "$N一招「",
      "force" => 490,
      "attack" => 110,
      "parry" => 0,
      "dodge" => 85,
      "damage" => 65,
      "lvl" => 160,
      "damage_type" => "瘀伤",
      "skill_name" => "徘徊空谷"
    },
    %{
      "action" => "$N一招「",
      "force" => 520,
      "attack" => 125,
      "parry" => 0,
      "dodge" => 90,
      "damage" => 90,
      "lvl" => 70,
      "damage_type" => "瘀伤",
      "skill_name" => "饮恨吞声"
    },
    %{
      "action" => "$N一招「",
      "force" => 550,
      "attack" => 140,
      "parry" => 0,
      "dodge" => 95,
      "damage" => 75,
      "lvl" => 200,
      "damage_type" => "内伤",
      "skill_name" => "六神不安"
    },
    %{
      "action" => "$N一招「",
      "force" => 570,
      "attack" => 150,
      "parry" => 0,
      "dodge" => 100,
      "damage" => 80,
      "lvl" => 220,
      "damage_type" => "瘀伤",
      "skill_name" => "穷途末路"
    },
    %{
      "action" => "$N一招「",
      "force" => 590,
      "attack" => 155,
      "parry" => 0,
      "dodge" => 105,
      "damage" => 85,
      "lvl" => 240,
      "damage_type" => "内伤",
      "skill_name" => "呆若木鸡"
    },
    %{
      "action" => "$N低头冥想，一招「",
      "force" => 620,
      "attack" => 160,
      "parry" => 0,
      "dodge" => 110,
      "damage" => 90,
      "lvl" => 260,
      "damage_type" => "瘀伤",
      "skill_name" => "若有所失"
    },
    %{
      "action" => "$N一招「",
      "force" => 650,
      "attack" => 165,
      "parry" => 0,
      "dodge" => 115,
      "damage" => 95,
      "lvl" => 280,
      "damage_type" => "内伤",
      "skill_name" => "四通八达"
    },
    %{
      "action" => "$N错步上前，一招「",
      "force" => 680,
      "attack" => 170,
      "parry" => 0,
      "dodge" => 120,
      "damage" => 100,
      "lvl" => 300,
      "damage_type" => "内伤",
      "skill_name" => "鹿死谁手"
    }
  ]

  @impl true
  def id(), do: "sad-strike"

  # LPC hit_ob：damage_bonus>=150 且 bonus/5 > 对手 str 时追加吐血创伤
  @impl true
  def hit_ob(_attacker, victim, damage_bonus, _factor, _rng) do
    if damage_bonus >= 150 and div(damage_bonus, 5) > Map.get(victim, :str, 0) do
      {div(damage_bonus - 100, 2), "只听$n一声闷哼，“哇”的喷出了一大口鲜血！\n"}
    else
      {0, nil}
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["parry", "unarmed"]

  @impl true
  def practice_cost(), do: %{qi: 150, neili: 155}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 160 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 160 ->
        {:error, "你的内力不够练黯然消魂掌。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 sad-strike.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)
    gender = gender_of(character)
    personality = personality_of(character)

    cond do
      gender != "男性" ->
        {:error, "你体会不到男人思念一个人的心情，无法领悟黯然销魂掌。\n"}

      personality == "心狠手辣" ->
        {:error, "你一心想杀尽敌人，结果没能进入黯然销魂的境界。\n"}

      personality == "阴险奸诈" ->
        {:error, "你一心想去害人，结果没能进入领悟黯然销魂的境界。\n"}

      Stats.str(stats) < 34 ->
        {:error, "你先天臂力不足，无法修炼黯然销魂掌。\n"}

      Stats.int(stats) < 34 ->
        {:error, "你先天悟性不足，无法修炼黯然销魂掌。\n"}

      Stats.query_str(stats) < 45 ->
        {:error, "你的膂力太弱，无法练黯然销魂掌。\n"}

      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练黯然销魂掌必须空手。\n"}

      not is_nil(max_neili) and max_neili < 3000 ->
        {:error, "你的内力修为不足，无法练黯然销魂掌。\n"}

      Stats.skill(stats, "force") < 320 ->
        {:error, "你内功修为不足，无法修炼黯然销魂掌。\n"}

      Stats.skill(stats, "unarmed") < 200 ->
        {:error, "你的基本拳脚不够娴熟，无法练黯然销魂掌。\n"}

      Stats.skill(stats, "unarmed") < lvl ->
        {:error, "你的基本拳脚水平有限，无法领会更高深的黯然销魂掌。\n"}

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

  # LPC（parry 一项在源码中被注释掉，故不生成）：
  #   force  = query_skill("force",1)/3  + random(query_skill("force"))
  #   attack = query_skill("unarmed",1)/4    + random(query_skill("unarmed",1)/2)
  #   dodge  = query_skill("dodge",1)/6  + random(query_skill("force",1)/3)
  #   damage = query_skill("force",1)/4  + random(query_skill("unarmed",1)/2)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "unarmed")
    dodge = Skill.skill_of(attacker, "dodge")
    r = &Skill.lpc_random(rng, &1)

    %{
      "force" => div(force, 3) + r.(force),
      "attack" => div(atk, 4) + r.(div(atk, 2)),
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
      "tuo" => Kantele.Combat.Skills.Performs.SadStrike.Tuo,
      "xiao" => Kantele.Combat.Skills.Performs.SadStrike.Xiao
    }
  end

  # LPC `me->query("gender")`
  defp gender_of(%{meta: %{env: %{gender: gender}}}), do: gender
  defp gender_of(_character), do: "男性"

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil

  # LPC `me->query("character")`：天性。本端口未建模 register 流程 → 恒 nil，
  # 与 LPC 未设定时 `query()` 返回 0 等价（`nil == "X"` 假、`nil != "X"` 真）。
  defp personality_of(%{meta: meta}) when is_map(meta), do: Map.get(meta, :character)
  defp personality_of(_character), do: nil
end
