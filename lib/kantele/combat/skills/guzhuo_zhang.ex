defmodule Kantele.Combat.Skills.GuzhuoZhang do
  @moduledoc """
  武学实装「guzhuo-zhang」（源 guzhuo-zhang.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/guzhuo_zhang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `guzhuo-zhang.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 古拙掌法之极意 ",
    "lvl" => 250,
    "skill_name" => "极意",
    "damage_type" => "内伤"
  }

  @actions [
    %{
      "action" => "$N一声大喝，左掌叠于右掌之上，劈向$n",
      "force" => 100,
      "attack" => 2,
      "parry" => 1,
      "dodge" => 30,
      "damage" => 15,
      "lvl" => 0,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N面色凝重，双掌轻抖，飘忽不定地拍向$n",
      "force" => 130,
      "attack" => 8,
      "parry" => 3,
      "dodge" => 25,
      "damage" => 30,
      "lvl" => 20,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N气沉丹田，双掌幻化一片掌影，将$n笼罩于内。",
      "force" => 160,
      "attack" => 12,
      "parry" => 4,
      "dodge" => 43,
      "damage" => 35,
      "lvl" => 40,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N跨前一步，右掌中攻直进，向$n的$l连击三掌",
      "force" => 210,
      "attack" => 15,
      "parry" => 8,
      "dodge" => 55,
      "damage" => 50,
      "lvl" => 60,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N沉身顿气，贯出双掌，顿时只见一片掌影攻向$n",
      "force" => 250,
      "attack" => 22,
      "parry" => 0,
      "dodge" => 52,
      "damage" => 30,
      "lvl" => 80,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N双掌平挥，猛击向$n的$l，毫无半点花巧可言",
      "force" => 300,
      "attack" => 23,
      "parry" => 11,
      "dodge" => 65,
      "damage" => 50,
      "lvl" => 100,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N体内真气迸发，双掌缤纷拍出，顿时一片掌影笼罩$n",
      "force" => 310,
      "attack" => 28,
      "parry" => 5,
      "dodge" => 63,
      "damage" => 80,
      "lvl" => 120,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N左掌虚晃，右掌携着千钧之力猛然向$n的头部击落",
      "force" => 330,
      "attack" => 25,
      "parry" => 12,
      "dodge" => 77,
      "damage" => 90,
      "lvl" => 140,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N身子蓦的横移，右手横扫$n的$l，左手攻向$n的胸口",
      "force" => 360,
      "attack" => 31,
      "parry" => 15,
      "dodge" => 80,
      "damage" => 100,
      "lvl" => 160,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N陡然一声暴喝，真气迸发，双掌同时击向$n的$l",
      "force" => 400,
      "attack" => 32,
      "parry" => 10,
      "dodge" => 81,
      "damage" => 130,
      "lvl" => 180,
      "damage_type" => "内伤"
    }
  ]

  @impl true
  def id(), do: "guzhuo-zhang"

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
        {:error, "你的内力不够练古拙掌法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 guzhuo-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练古拙掌法必须空手。\n"}

      Stats.str(stats) < 26 ->
        {:error, "你先天膂力不足，无法学习淳厚的古拙掌法。\n"}

      Stats.skill(stats, "force") < 150 ->
        {:error, "你的内功火候不够，无法练古拙掌法。\n"}

      not is_nil(max_neili) and max_neili < 1500 ->
        {:error, "你的内力太弱，无法练古拙掌法。\n"}

      Stats.skill(stats, "strike") < 100 ->
        {:error, "你的基本掌法火候不够，无法练古拙掌法。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法水平有限，无法领会更高深的古拙掌法。\n"}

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
      "yu" => Kantele.Combat.Skills.Performs.GuzhuoZhang.Yu,
      "zhen" => Kantele.Combat.Skills.Performs.GuzhuoZhang.Zhen,
      "zhuo" => Kantele.Combat.Skills.Performs.GuzhuoZhang.Zhuo
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
