defmodule Kantele.Combat.Skills.HuashanSword do
  @moduledoc """
  武学实装「huashan-sword」（源 huashan-sword.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, valid_effect, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/huashan_sword/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N使一招「有凤来仪」，手中$w剑光暴长，向$n的$l刺去",
      "force" => 70,
      "attack" => 10,
      "parry" => 5,
      "dodge" => 10,
      "damage" => 30,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "有凤来仪"
    },
    %{
      "action" => "$N剑随身转，一招「无边落木」罩向$n的$l",
      "force" => 120,
      "attack" => 20,
      "parry" => 15,
      "dodge" => 20,
      "damage" => 40,
      "lvl" => 20,
      "damage_type" => "刺伤",
      "skill_name" => "无边落木"
    },
    %{
      "action" => "$N舞动$w，一招「鸿飞冥冥」挟著无数剑光刺向$n的$l",
      "force" => 160,
      "attack" => 25,
      "parry" => 20,
      "dodge" => 30,
      "damage" => 45,
      "lvl" => 40,
      "damage_type" => "刺伤",
      "skill_name" => "鸿飞冥冥"
    },
    %{
      "action" => "$N手中$w龙吟一声，祭出「平沙落雁」往$n的$l刺出数剑",
      "force" => 190,
      "attack" => 30,
      "parry" => 28,
      "dodge" => 35,
      "damage" => 50,
      "lvl" => 60,
      "damage_type" => "刺伤",
      "skill_name" => "平沙落雁"
    },
    %{
      "action" => "$N手中$w剑光暴长，一招「金玉满堂」往$n$l刺去",
      "force" => 220,
      "attack" => 40,
      "parry" => 33,
      "dodge" => 40,
      "damage" => 55,
      "lvl" => 80,
      "damage_type" => "刺伤",
      "skill_name" => "金玉满堂"
    },
    %{
      "action" => "$N手中$w化成一道光弧，直指$n$l，一招「白虹贯日」发出虎哮龙吟刺去",
      "force" => 260,
      "attack" => 50,
      "parry" => 40,
      "dodge" => -20,
      "damage" => 90,
      "lvl" => 100,
      "damage_type" => "刺伤",
      "skill_name" => "白虹贯日"
    }
  ]

  @impl true
  def id(), do: "huashan-sword"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "sword"]

  @impl true
  def practice_cost(), do: %{qi: 50, neili: 31}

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
  学习门槛（对照 `huashan-sword.c` valid_learn）

  - `me->query("max_neili") < 100` → 内力不足（vitals，需 arity-2）
  - 必须持「剑」（`query_temp("weapon")->query("skill_type") == "sword"`）
  - 基本剑法 `sword` 需 ≥ 本门 `huashan-sword` 等级
  LPC 以 `return 1` 收尾（无 `::valid_learn` 回落），故全部门槛在此显式列出。
  """
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      not is_integer(max_neili) or max_neili < 100 ->
        {:error, "你的内力不够，没有办法练华山剑法。\n"}

      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你必须先找一把剑才能学习剑法。\n"}

      Stats.skill(stats, "sword") < Stats.skill(stats, id()) ->
        {:error, "你的基本剑法火候有限，无法领会更高深的华山剑法。\n"}

      true ->
        :ok
    end
  end

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你必须先找一把剑才能练习华山剑法。\n"}

      character.meta.vitals.qi < 60 ->
        {:error, "你的体力太低，没有办法练习华山剑法。\n"}

      character.meta.vitals.neili < 40 ->
        {:error, "你的内力不够，没有办法练习华山剑法。\n"}

      true -> :ok
    end
  end
end
