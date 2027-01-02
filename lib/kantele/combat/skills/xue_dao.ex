defmodule Kantele.Combat.Skills.XueDao do
  @moduledoc """
  武学实装「xue-dao」（源 xue-dao.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/xue_dao/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `xue-dao.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 血刀之极意 ",
    "lvl" => 200,
    "skill_name" => "极意",
    "damage_type" => "割伤"
  }

  @actions [
    %{
      "action" => "$N高举手中$w,使出一招「磨牙吮血」，一刀斜劈$n的$l",
      "force" => 100,
      "attack" => 20,
      "parry" => 25,
      "dodge" => 30,
      "damage" => 20,
      "lvl" => 0,
      "damage_type" => "割伤",
      "skill_name" => "磨牙吮血"
    },
    %{
      "action" => "$N就地一滚，使一招「刺血满地」，手中$w卷向$n的大腿",
      "force" => 140,
      "attack" => 25,
      "parry" => 35,
      "dodge" => 45,
      "damage" => 25,
      "lvl" => 40,
      "damage_type" => "割伤",
      "skill_name" => "刺血满地"
    },
    %{
      "action" => "$N足尖一点，使出「血海茫茫」，刀锋自上而下直插$n的$l",
      "force" => 180,
      "attack" => 40,
      "parry" => 40,
      "dodge" => 52,
      "damage" => 30,
      "lvl" => 60,
      "damage_type" => "割伤",
      "skill_name" => "血海茫茫"
    },
    %{
      "action" => "$N使出一招「呕心沥血」，将$w舞得如白雾一般压向$n",
      "force" => 220,
      "attack" => 45,
      "parry" => 42,
      "dodge" => 58,
      "damage" => 40,
      "lvl" => 80,
      "damage_type" => "割伤",
      "skill_name" => "呕心沥血"
    },
    %{
      "action" => "$N低吼一声，使出「血口喷人」，举$w直劈$n的$l",
      "force" => 250,
      "attack" => 50,
      "parry" => 45,
      "dodge" => 65,
      "damage" => 50,
      "lvl" => 90,
      "damage_type" => "割伤",
      "skill_name" => "血口喷人"
    },
    %{
      "action" => "$N使出「血迹斑斑」，飞身斜刺，忽然反手一刀横斩$n的腰部",
      "force" => 280,
      "attack" => 55,
      "parry" => 60,
      "dodge" => 70,
      "damage" => 60,
      "lvl" => 100,
      "damage_type" => "割伤",
      "skill_name" => "血迹斑斑"
    },
    %{
      "action" => "$N使一式「以血还血」，挥刀直指$n的胸口",
      "force" => 300,
      "attack" => 60,
      "parry" => 55,
      "dodge" => 80,
      "damage" => 80,
      "lvl" => 120,
      "damage_type" => "割伤",
      "skill_name" => "以血还血"
    },
    %{
      "action" => "$N刀锋虚点，使出一招「血流满面」，转身举$w横劈$n的面门",
      "force" => 320,
      "attack" => 70,
      "parry" => 60,
      "dodge" => 90,
      "damage" => 85,
      "lvl" => 150,
      "damage_type" => "割伤",
      "skill_name" => "血流漫面"
    }
  ]

  @impl true
  def id(), do: "xue-dao"

  @impl true
  def valid_enable(usage), do: usage in ["blade", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 60, neili: 63}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "blade" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你的体力不够，练不了血刀刀法。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够，练不了血刀刀法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 xue-dao.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      not is_nil(max_neili) and max_neili < 500 ->
        {:error, "你的内力不够。\n"}

      Stats.skill(stats, "force") < 100 ->
        {:error, "你的内功火候太浅。\n"}

      Stats.skill(stats, "blade") < 80 ->
        {:error, "你的基本刀法火候不够，无法修习血刀刀法。\n"}

      Stats.skill(stats, "blade") < lvl ->
        {:error, "你的基本刀法水平有限，无法修习更加高深的血刀刀法。\n"}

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
  #   force  = query_skill("force")/2   + random(query_skill("force"))
  #   attack = query_skill("blade")/4     + random(query_skill("blade")/2)
  #   dodge  = query_skill("dodge")/4   + random(query_skill("force")/3)
  #   parry  = query_skill("parry")/4   + random(query_skill("parry")/3)
  #   damage = query_skill("force")/3   + random(query_skill("blade")/3)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "blade")
    dodge = Skill.skill_of(attacker, "dodge")
    parry = Skill.skill_of(attacker, "parry")
    r = &Skill.lpc_random(rng, &1)

    %{
      "force" => div(force, 2) + r.(force),
      "attack" => div(atk, 4) + r.(div(atk, 2)),
      "dodge" => div(dodge, 4) + r.(div(force, 3)),
      "parry" => div(parry, 4) + r.(div(parry, 3)),
      "damage" => div(force, 3) + r.(div(atk, 3))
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
      "huan" => Kantele.Combat.Skills.Performs.XueDao.Huan,
      "shendao" => Kantele.Combat.Skills.Performs.XueDao.Shendao,
      "xueyu" => Kantele.Combat.Skills.Performs.XueDao.Xueyu
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
