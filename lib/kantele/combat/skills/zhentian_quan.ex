defmodule Kantele.Combat.Skills.ZhentianQuan do
  @moduledoc """
  武学实装「zhentian-quan」（源 zhentian-quan.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, valid_combine
  - perform/exert 路由骨架见 tmp/perf_out/zhentian_quan/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N马步一立，身子微曲，暗喝一声，一招「望月拜天」，一拳直捅$n的$l",
      "force" => 30,
      "attack" => 4,
      "parry" => 7,
      "dodge" => 5,
      "damage" => 4,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "望月拜天"
    },
    %{
      "action" => "$N哈哈一笑，左拳由下至上，右拳平平击出，一招「跨日向天」，交替打向$n",
      "force" => 45,
      "attack" => 6,
      "parry" => 17,
      "dodge" => 18,
      "damage" => 6,
      "lvl" => 20,
      "damage_type" => "瘀伤",
      "skill_name" => "跨日向天"
    },
    %{
      "action" => "$N对$n一声大喝，使一招「长虹经天」，左拳击出，随即右拳跟上，两重力道打向$n的$l",
      "force" => 57,
      "attack" => 7,
      "parry" => 19,
      "dodge" => 16,
      "damage" => 11,
      "lvl" => 40,
      "damage_type" => "瘀伤",
      "skill_name" => "长虹经天"
    },
    %{
      "action" => "$N闷喝一声，双拳向上分开，一记「举火烧天」，拳划弧线，左右同时击向$n的$l",
      "force" => 65,
      "attack" => 9,
      "parry" => 21,
      "dodge" => 24,
      "damage" => 14,
      "lvl" => 60,
      "damage_type" => "瘀伤",
      "skill_name" => "举火烧天"
    },
    %{
      "action" => "$N施出「一臂擎天」，一声大吼，一拳凌空打出，拳风直逼$n的$l",
      "force" => 85,
      "attack" => 13,
      "parry" => 28,
      "dodge" => 24,
      "damage" => 19,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "一臂擎天"
    },
    %{
      "action" => "$N一声长啸，双拳交错击出，一招「石破天惊」，拳风密布$n的前后左右",
      "force" => 97,
      "attack" => 16,
      "parry" => 30,
      "dodge" => 28,
      "damage" => 21,
      "lvl" => 100,
      "damage_type" => "瘀伤",
      "skill_name" => "石破天惊"
    },
    %{
      "action" => "$N怒吼一声，凌空飞起，一式「天崩地裂」，双拳居高临下，齐齐捶向$n",
      "force" => 115,
      "attack" => 17,
      "parry" => 21,
      "dodge" => 24,
      "damage" => 24,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "天崩地裂"
    },
    %{
      "action" => "$N仰天大笑，势若疯狂，衣袍飞舞，一招「无法无天」，拳风凌厉，如雨点般向$n打去",
      "force" => 135,
      "attack" => 23,
      "parry" => 25,
      "dodge" => 26,
      "damage" => 28,
      "lvl" => 140,
      "damage_type" => "瘀伤",
      "skill_name" => "无法无天"
    }
  ]

  @impl true
  def id(), do: "zhentian-quan"

  @impl true
  def valid_enable(usage), do: usage in ["cuff", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 55, neili: 45}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 80 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够练震天拳法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 zhentian-quan.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练震天拳必须空手。\n"}

      Stats.skill(stats, "force") < 30 ->
        {:error, "你的内功火候不够，无法学震天拳。\n"}

      not is_nil(max_neili) and max_neili < 100 ->
        {:error, "你的内力太弱，无法练震天拳。\n"}

      Stats.skill(stats, "cuff") < 20 ->
        {:error, "你的基本拳法火候太浅。\n"}

      Stats.skill(stats, "cuff") < lvl ->
        {:error, "你的基本拳法水平有限，无法领会更高深的震天拳。\n"}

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
      "shi" => Kantele.Combat.Skills.Performs.ZhentianQuan.Shi
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
