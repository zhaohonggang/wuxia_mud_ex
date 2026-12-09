defmodule Kantele.Combat.Skills.WuduShenzhang do
  @moduledoc """
  武学实装「wudu-shenzhang」（源 wudu-shenzhang.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/wudu_shenzhang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `wudu-shenzhang.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 五毒神掌之极意 ",
    "lvl" => 200,
    "skill_name" => "极意",
    "damage_type" => "瘀伤"
  }

  @actions [
    %{
      "action" => "$N一招「斜阳照路」，左掌叠于右掌之上，劈向$n",
      "force" => 80,
      "attack" => 2,
      "parry" => 1,
      "dodge" => 30,
      "damage" => 5,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "斜阳照路"
    },
    %{
      "action" => "$N一招「千山鸟飞绝」，面色凝重，双掌轻飘飘地拍向$n",
      "force" => 100,
      "attack" => 8,
      "parry" => 3,
      "dodge" => 25,
      "damage" => 30,
      "lvl" => 20,
      "damage_type" => "内伤",
      "skill_name" => "千山鸟飞绝"
    },
    %{
      "action" => "$N一招「长空明净」，双掌幻化一片掌影，将$n笼罩于内。",
      "force" => 130,
      "attack" => 12,
      "parry" => 4,
      "dodge" => 43,
      "damage" => 35,
      "lvl" => 30,
      "damage_type" => "瘀伤",
      "skill_name" => "长空明净"
    },
    %{
      "action" => "$N一招「万水千山」，向$n的$l连击数掌",
      "force" => 150,
      "attack" => 15,
      "parry" => 8,
      "dodge" => 55,
      "damage" => 50,
      "lvl" => 40,
      "damage_type" => "瘀伤",
      "skill_name" => "万水千山"
    },
    %{
      "action" => "$N一招「万径人踪灭」，只见一片掌影攻向$n",
      "force" => 180,
      "attack" => 22,
      "parry" => 0,
      "dodge" => 52,
      "damage" => 30,
      "lvl" => 60,
      "damage_type" => "瘀伤",
      "skill_name" => "万径人踪灭"
    },
    %{
      "action" => "$N双掌平挥，一招「过关斩将」击向$n",
      "force" => 230,
      "attack" => 23,
      "parry" => 11,
      "dodge" => 65,
      "damage" => 50,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "过关斩将"
    },
    %{
      "action" => "$N一招「彩云遮月」，只见一片掌影攻向$n",
      "force" => 260,
      "attack" => 28,
      "parry" => 5,
      "dodge" => 63,
      "damage" => 80,
      "lvl" => 100,
      "damage_type" => "内伤",
      "skill_name" => "彩云遮月"
    },
    %{
      "action" => "$N施出「高山流水」，右手横扫$n的$l，左手攻向$n的胸口",
      "force" => 280,
      "attack" => 25,
      "parry" => 12,
      "dodge" => 77,
      "damage" => 90,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "高山流水"
    },
    %{
      "action" => "$N左掌虚晃，右掌一记「夕阳西下」击向$n的头部",
      "force" => 320,
      "attack" => 31,
      "parry" => 15,
      "dodge" => 80,
      "damage" => 100,
      "lvl" => 140,
      "damage_type" => "瘀伤",
      "skill_name" => "夕阳西下"
    },
    %{
      "action" => "$N施出「万毒噬体」，双掌同时击向$n的$l",
      "force" => 360,
      "attack" => 32,
      "parry" => 10,
      "dodge" => 81,
      "damage" => 130,
      "lvl" => 160,
      "damage_type" => "瘀伤",
      "skill_name" => "万毒噬体"
    }
  ]

  @impl true
  def id(), do: "wudu-shenzhang"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  @impl true
  def practice_cost(), do: %{qi: 81, neili: 73}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 90 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够练五毒神掌。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 wudu-shenzhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)
    personality = personality_of(character)

    cond do
      (personality != "心狠手辣") and (personality != "国士无双") ->
        {:error, "练五毒神掌必须要心狠手辣，我看你这点做得还不够。\n"}

      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练五毒神掌必须空手。\n"}

      Stats.skill(stats, "force") < 150 ->
        {:error, "你的内功火候不够，无法练五毒神掌。\n"}

      not is_nil(max_neili) and max_neili < 1200 ->
        {:error, "你的内力太弱，无法练五毒神掌。\n"}

      Stats.skill(stats, "strike") < 120 ->
        {:error, "你的基本掌法火候不够，无法练五毒神掌。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法水平有限，无法领会更高深的五毒神掌。\n"}

      true ->
        :ok
    end
  end

  # LPC `hit_ob(me, victim, damage_bonus)`（kungfu/skill/wudu-shenzhang.c）：
  #   neili<200 或本技能<120 → 0；
  #   对手非女性且 random(2) 命中 → 自耗 30、追加整份 damage 创伤；
  #   否则 LPC `return 1`（整数返回＝`damage += 1`，无创伤）。
  @impl true
  def hit_ob(attacker, victim, damage, _factor, rng) do
    if (Map.get(attacker, :neili) || 0) < 200 or Skill.skill_of(attacker, id()) < 120 do
      {0, nil}
    else
      if Map.get(victim, :gender) != "女性" and Skill.lpc_random(rng, 2) == 1 do
        {damage, "$N发誓要杀尽天下的负心汉。\n", [], %{attacker_neili: 30}}
      else
        {0, nil, [], %{plain_damage: 1}}
      end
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
      "huan" => Kantele.Combat.Skills.Performs.WuduShenzhang.Huan,
      "shi" => Kantele.Combat.Skills.Performs.WuduShenzhang.Shi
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
