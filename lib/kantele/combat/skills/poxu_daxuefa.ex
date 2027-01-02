defmodule Kantele.Combat.Skills.PoxuDaxuefa do
  @moduledoc """
  武学实装「poxu-daxuefa」（源 poxu-daxuefa.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/poxu_daxuefa/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N身形一展，施出一招「横峰断云势」，$w疾风般刺向$n的$l",
      "force" => 30,
      "attack" => 15,
      "parry" => 12,
      "dodge" => 10,
      "damage" => 25,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "横峰断云势"
    },
    %{
      "action" => "$N一声叱喝，$w如灵蛇吞吐，施一招「青龙啸」向$n的$l刺去",
      "force" => 53,
      "attack" => 21,
      "parry" => 13,
      "dodge" => 12,
      "damage" => 37,
      "lvl" => 10,
      "damage_type" => "刺伤",
      "skill_name" => "青龙啸"
    },
    %{
      "action" => "$N飞身一跃而起，$w使出一式「琉璃刃」，三刺连环，射向$n$l",
      "force" => 71,
      "attack" => 24,
      "parry" => 22,
      "dodge" => 15,
      "damage" => 45,
      "lvl" => 20,
      "damage_type" => "刺伤",
      "skill_name" => "琉璃刃"
    },
    %{
      "action" => "$N$w闪电般一晃，陡然使出一招「虚空无尽势」，飕的刺向$n$l",
      "force" => 98,
      "attack" => 35,
      "parry" => 13,
      "dodge" => 15,
      "damage" => 54,
      "lvl" => 40,
      "damage_type" => "刺伤",
      "skill_name" => "虚空无尽势"
    },
    %{
      "action" => "$N飞身跃起，一式「天地重元势」，$w连环九刺，尽数射向$n而去",
      "force" => 140,
      "attack" => 46,
      "parry" => 9,
      "dodge" => 11,
      "damage" => 65,
      "lvl" => 60,
      "damage_type" => "刺伤",
      "skill_name" => "天地重元势"
    }
  ]

  @impl true
  def id(), do: "poxu-daxuefa"

  @impl true
  def valid_enable(usage), do: usage in ["dagger", "finger", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 65, neili: 62}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) not in [nil, "dagger"] ->
        {:error, "你所持的武器无法练习破虚打穴法。\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你的体力不够练破虚打穴法。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够练破虚打穴法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 poxu-daxuefa.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      not is_nil(max_neili) and max_neili < 650 ->
        {:error, "你的内力修为不够。\n"}

      Stats.skill(stats, "force") < 80 ->
        {:error, "你的内功火候太浅。\n"}

      Stats.skill(stats, "dagger") < 50 and Stats.skill(stats, "finger") < 50 ->
        {:error, "你基本短兵和基本指法水平有限，无法学习破虚打穴法。\n"}

      Stats.skill(stats, "dagger") < lvl and Stats.skill(stats, "finger") < lvl ->
        {:error, "你基本短兵或基本指法水平有限，无法领会更高深的破虚打穴法。\n"}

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
      "tong" => Kantele.Combat.Skills.Performs.PoxuDaxuefa.Tong
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
