defmodule Kantele.Combat.Skills.ZhenyuQuan do
  @moduledoc """
  武学实装「zhenyu-quan」（源 zhenyu-quan.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, valid_combine
  - perform/exert 路由骨架见 tmp/perf_out/zhenyu_quan/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N站立如松，一式「刀山戮骨」，两股拳风破气而发，击向$n的$l",
      "force" => 40,
      "attack" => 8,
      "parry" => 3,
      "dodge" => 2,
      "damage" => 5,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "刀山戮骨"
    },
    %{
      "action" => "$N一式「火海焚心」，左拳下击，右拳随后直冲，势如地裂",
      "force" => 55,
      "attack" => 9,
      "parry" => 1,
      "dodge" => 2,
      "damage" => 7,
      "lvl" => 10,
      "damage_type" => "瘀伤",
      "skill_name" => "火海焚心"
    },
    %{
      "action" => "$N腾空飞起，一式「归天」，拳式变腿招踢出，$n急忙躲闪",
      "force" => 64,
      "attack" => 12,
      "parry" => 5,
      "dodge" => 3,
      "damage" => 9,
      "lvl" => 30,
      "damage_type" => "瘀伤",
      "skill_name" => "归天"
    },
    %{
      "action" => "$N双拳划开，疾风突起，一式「镇魂」，向$n发出",
      "force" => 71,
      "attack" => 13,
      "parry" => 4,
      "dodge" => 6,
      "damage" => 11,
      "lvl" => 50,
      "damage_type" => "瘀伤",
      "skill_name" => "镇魂"
    },
    %{
      "action" => "$N两臂后展，拳招变掌，一式「炼狱」，插向$n的掖下死穴",
      "force" => 84,
      "attack" => 18,
      "parry" => 13,
      "dodge" => 12,
      "damage" => 15,
      "lvl" => 70,
      "damage_type" => "瘀伤",
      "skill_name" => "炼狱"
    },
    %{
      "action" => "$N跨前一步，施一式「修罗索命」，拳变指，点向$n的胸前死穴",
      "force" => 93,
      "attack" => 21,
      "parry" => 7,
      "dodge" => 9,
      "damage" => 19,
      "lvl" => 90,
      "damage_type" => "瘀伤",
      "skill_name" => "修罗索命"
    },
    %{
      "action" => "$N出其不意，从上而下，一式「魂飞魄散」，四周空气先凝集后突爆开",
      "force" => 101,
      "attack" => 24,
      "parry" => 8,
      "dodge" => 12,
      "damage" => 25,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "魂飞魄散"
    },
    %{
      "action" => "$N眼眉一皱，双拳破气齐发，一式「孤山鬼嚎」，击向$n的头额",
      "force" => 140,
      "attack" => 28,
      "parry" => 13,
      "dodge" => 12,
      "damage" => 27,
      "lvl" => 150,
      "damage_type" => "瘀伤",
      "skill_name" => "孤山鬼嚎"
    }
  ]

  @impl true
  def id(), do: "zhenyu-quan"

  @impl true
  def valid_enable(usage), do: usage in ["cuff", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 45, neili: 25}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 60 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 50 ->
        {:error, "你的内力不够练镇狱拳法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 zhenyu-quan.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练镇狱拳法必须空手。\n"}

      Stats.skill(stats, "force") < 20 ->
        {:error, "你的内功火候不够，无法学镇狱拳法。\n"}

      not is_nil(max_neili) and max_neili < 200 ->
        {:error, "你的内力修为太浅，无法练镇狱拳法。\n"}

      Stats.skill(stats, "cuff") < 10 ->
        {:error, "你的基本拳法火候太浅，无法练镇狱拳法。\n"}

      Stats.skill(stats, "cuff") < lvl ->
        {:error, "你的基本拳法水平有限，无法领会更高深的镇狱拳法。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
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
      "tong" => Kantele.Combat.Skills.Performs.ZhenyuQuan.Tong
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
