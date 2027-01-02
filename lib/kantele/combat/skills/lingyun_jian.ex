defmodule Kantele.Combat.Skills.LingyunJian do
  @moduledoc """
  武学实装「lingyun-jian」（源 lingyun-jian.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/lingyun_jian/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N飞身跃起，挺剑刺向$n$l，正是一招「盛气凌人」",
      "force" => 90,
      "attack" => 10,
      "parry" => 20,
      "dodge" => 18,
      "damage" => 20,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "盛气凌人"
    },
    %{
      "action" => "$N气运于剑，陡然直进，一招「一剑穿心」已然使出，$w直指$n$l",
      "force" => 120,
      "attack" => 24,
      "parry" => 40,
      "dodge" => 25,
      "damage" => 35,
      "lvl" => 25,
      "damage_type" => "刺伤",
      "skill_name" => "一剑穿心"
    },
    %{
      "action" => "$N剑势突变，飘忽不定，一式「千变万化」，向$n$l刺去",
      "force" => 140,
      "attack" => 30,
      "parry" => 40,
      "dodge" => 57,
      "damage" => 63,
      "lvl" => 50,
      "damage_type" => "刺伤",
      "skill_name" => "千变万化"
    },
    %{
      "action" => "$N轻啸一声，$w一抖，一式「气冠长虹」，眨眼间$w已到$n$l",
      "force" => 160,
      "attack" => 35,
      "parry" => 45,
      "dodge" => 45,
      "damage" => 48,
      "lvl" => 75,
      "damage_type" => "刺伤",
      "skill_name" => "气冠长虹"
    },
    %{
      "action" => "$N踏前半步，手中$w如影如幻，竟向$n$l刺去，正是一招「壮志凌云」",
      "force" => 180,
      "attack" => 55,
      "parry" => 60,
      "dodge" => 80,
      "damage" => 60,
      "lvl" => 100,
      "damage_type" => "刺伤",
      "skill_name" => "壮志凌云"
    }
  ]

  @impl true
  def id(), do: "lingyun-jian"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "sword"]

  @impl true
  def practice_cost(), do: %{qi: 50, neili: 50}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 65 ->
        {:error, "你的体力不够练凌云剑法。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的内力不足，没有办法练习凌云剑法。\n"}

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

  @doc """
  学习门槛（对照 `lingyun-jian.c` valid_learn，LPC 以 `return 1` 收尾，全显式门）
  """
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你必须先找一把剑才能练剑法。\n"}

      not is_integer(max_neili) or max_neili < 300 ->
        {:error, "你的内力不够，没有办法练凌云剑法。\n"}

      Stats.effective(stats, "force") < 100 ->
        {:error, "你的内功火候太浅。\n"}

      Stats.skill(stats, "sword") < 90 ->
        {:error, "你的基本剑法火候不够，无法学习凌云剑法。\n"}

      Stats.skill(stats, "sword") < Stats.skill(stats, id()) ->
        {:error, "你的基本剑法火候有限，无法领会更高深的凌云剑法。\n"}

      true ->
        :ok
    end
  end

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @impl true
  def perform_list() do
    %{
      "xiao" => Kantele.Combat.Skills.Performs.LingyunJian.Xiao
    }
  end
end
