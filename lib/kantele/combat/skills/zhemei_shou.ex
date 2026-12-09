defmodule Kantele.Combat.Skills.ZhemeiShou do
  @moduledoc """
  武学实装「zhemei-shou」（源 zhemei-shou.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill, valid_combine
  - perform/exert 路由骨架见 tmp/perf_out/zhemei_shou/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `zhemei-shou.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 逍遥折梅之极意 ",
    "lvl" => 250,
    "skill_name" => "极意",
    "damage_type" => "瘀伤"
  }

  @actions [
    %{
      "action" => "$N一招「吹梅笛怨」，双手横挥，抓向$n",
      "force" => 80,
      "attack" => 25,
      "parry" => 25,
      "dodge" => 20,
      "damage" => 10,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "吹梅笛怨"
    },
    %{
      "action" => "$N一招「黄昏独自愁」，身子跃然而起，抓向$n的头部",
      "force" => 100,
      "attack" => 28,
      "parry" => 27,
      "dodge" => 20,
      "damage" => 20,
      "lvl" => 30,
      "damage_type" => "瘀伤",
      "skill_name" => "黄昏独自愁"
    },
    %{
      "action" => "$N一招「寒山一带伤心碧」，双手纷飞，$n只觉眼花缭乱",
      "force" => 120,
      "attack" => 32,
      "parry" => 28,
      "dodge" => 30,
      "damage" => 30,
      "lvl" => 60,
      "damage_type" => "瘀伤",
      "skill_name" => "寒山一带伤心碧"
    },
    %{
      "action" => "$N一招「梅花雪落覆白苹」，双手合击，$n只觉无处可避",
      "force" => 150,
      "attack" => 33,
      "parry" => 33,
      "dodge" => 30,
      "damage" => 35,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "梅花雪落覆白苹"
    },
    %{
      "action" => "$N一招「砌下落梅如雪乱」，双手飘然抓向$n",
      "force" => 180,
      "attack" => 36,
      "parry" => 37,
      "dodge" => 30,
      "damage" => 45,
      "lvl" => 100,
      "damage_type" => "瘀伤",
      "skill_name" => "砌下落梅如雪乱"
    },
    %{
      "action" => "$N双手平举，一招「云破月来花弄影」击向$n",
      "force" => 210,
      "attack" => 42,
      "parry" => 45,
      "dodge" => 35,
      "damage" => 40,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "云破月来花弄影"
    },
    %{
      "action" => "$N一招「花开堪折直须折」，拿向$n，似乎$n的全身都被笼罩",
      "force" => 240,
      "attack" => 47,
      "parry" => 41,
      "dodge" => 30,
      "damage" => 45,
      "lvl" => 140,
      "damage_type" => "内伤",
      "skill_name" => "花开堪折直须折"
    },
    %{
      "action" => "$N左手虚晃，右手一记「红颜未老恩先绝」击向$n的头部",
      "force" => 280,
      "attack" => 46,
      "parry" => 47,
      "dodge" => 30,
      "damage" => 50,
      "lvl" => 160,
      "damage_type" => "瘀伤",
      "skill_name" => "红颜未老恩先绝"
    },
    %{
      "action" => "$N施出「虚妄笑红」，右手横扫$n的$l，左手攻向$n的胸口",
      "force" => 330,
      "attack" => 58,
      "parry" => 55,
      "dodge" => 10,
      "damage" => 50,
      "lvl" => 170,
      "damage_type" => "瘀伤",
      "skill_name" => "虚妄笑红"
    },
    %{
      "action" => "$N施出「玉石俱焚」，不顾一切扑向$n",
      "force" => 370,
      "attack" => 62,
      "parry" => 52,
      "dodge" => 20,
      "damage" => 80,
      "lvl" => 180,
      "damage_type" => "瘀伤",
      "skill_name" => "玉石俱焚"
    }
  ]

  @impl true
  def id(), do: "zhemei-shou"

  @impl true
  def valid_enable(usage), do: usage in ["hand", "parry"]

  # LPC `hit_ob(me, target)`（kungfu/skill/zhemei-shou.c:168）
  #
  # 与 `liuyang-zhang` 同构（同一套临时 `apply/damage`/`apply/attack` 加成、
  # 同一 `is_attacking` 防递归、同样无 `return` → 不追加创伤），差异只在：
  # 文案不同，且第二段的判定源是 **`random(liuyang-zhang)`**（折梅手读六阳掌等级，
  # LPC 源码如此，勿"修正"）。
  @multi_msg "\n$N一声轻喝，逍遥折梅手连绵不绝的攻向$n！\n"

  @impl true
  def hit_ob(attacker, victim, _damage, _factor, rng) do
    family = Map.get(attacker, :family_name)

    cond do
      family not in ["逍遥派", "灵鹫宫"] ->
        {0, nil}

      # 门派门在外层：非逍遥/灵鹫弟子**不消耗**任何随机数（LPC 同构）
      true ->
        roll = Skill.lpc_random(rng, 2)

        if roll == 0 or (Map.get(attacker, :neili) || 0) <= 200 or
             Map.get(attacker, :is_attacking, false) do
          {0, nil}
        else
          # LPC 读 liuyang-zhang 等级（源码如此）
          ly = Skill.skill_of(attacker, "liuyang-zhang")
          count = if Skill.lpc_random(rng, ly) > 100, do: 2, else: 1

          {0, @multi_msg, [],
           %{
             attacker_neili: count * 30,
             extra_attacks: %{
               count: count,
               damage: if(beiming_force?(attacker), do: count_damage(attacker), else: 0),
               attack: if(lingbo_dodge?(attacker), do: count_attack(attacker), else: 0)
             }
           }}
        end
    end
  end

  defp beiming_force?(attacker) do
    Map.get(attacker.mapped || %{}, "force") in ["beiming-shengong", "bahuang-gong"]
  end

  defp lingbo_dodge?(attacker), do: Map.get(attacker.mapped || %{}, "dodge") == "lingbo-weibu"

  defp count_damage(attacker) do
    div(Skill.skill_of(attacker, "beiming-shengong"), 10) +
      div(Skill.skill_of(attacker, "bahuang-gong"), 10)
  end

  defp count_attack(attacker), do: div(Skill.skill_of(attacker, "lingbo-weibu"), 5)

  @impl true
  def practice_cost(), do: %{qi: 85, neili: 72}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 90 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够练逍遥折梅手。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 zhemei-shou.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练逍遥折梅手必须空手。\n"}

      Stats.dex(stats) < 30 ->
        {:error, "你先天身法不足，无法学习灵巧的逍遥折梅手。\n"}

      not is_nil(max_neili) and max_neili < 900 ->
        {:error, "你的内力太弱，无法练逍遥折梅手。\n"}

      Stats.skill(stats, "force") < 120 ->
        {:error, "你的内功火候不够，无法练逍遥折梅手。\n"}

      Stats.skill(stats, "hand") < 100 ->
        {:error, "你的基本手法火候不够，无法练逍遥折梅手。\n"}

      Stats.skill(stats, "hand") < lvl ->
        {:error, "你的基本手法水平有限，无法领会更高深的逍遥折梅手。\n"}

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
      "hai" => Kantele.Combat.Skills.Performs.ZhemeiShou.Hai,
      "hua" => Kantele.Combat.Skills.Performs.ZhemeiShou.Hua,
      "zhe" => Kantele.Combat.Skills.Performs.ZhemeiShou.Zhe
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
