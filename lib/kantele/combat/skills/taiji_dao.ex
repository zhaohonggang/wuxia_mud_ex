defmodule Kantele.Combat.Skills.TaijiDao do
  @moduledoc """
  武学实装「taiji-dao」（源 taiji-dao.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/taiji_dao/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N手中$w斜指，一招「停车问路」，反身一顿，一刀向$n的$l撩去",
      "force" => 20,
      "attack" => 0,
      "parry" => 25,
      "dodge" => 10,
      "damage" => 5,
      "lvl" => 0,
      "damage_type" => "割伤",
      "skill_name" => "停车问路"
    },
    %{
      "action" => "$N一招「童子挂画」，左右腿虚点，$w一提一收，平刃挥向$n的颈部",
      "force" => 30,
      "attack" => 0,
      "parry" => 40,
      "dodge" => 30,
      "damage" => 10,
      "lvl" => 20,
      "damage_type" => "割伤",
      "skill_name" => "童子挂画"
    },
    %{
      "action" => "$N展身虚步，提腰跃落，一招「推窗望月」，刀锋一卷，拦腰斩向$n",
      "force" => 40,
      "attack" => 0,
      "parry" => 45,
      "dodge" => 35,
      "damage" => 15,
      "lvl" => 40,
      "damage_type" => "割伤",
      "skill_name" => "推窗望月"
    },
    %{
      "action" => "$N一招「开门见山」，$w大开大阖，自上而下划出一个大弧，笔直劈向$n",
      "force" => 60,
      "attack" => 0,
      "parry" => 45,
      "dodge" => 45,
      "damage" => 20,
      "lvl" => 60,
      "damage_type" => "割伤",
      "skill_name" => "开门见山"
    },
    %{
      "action" => "$N手中$w一沉，一招「临溪观鱼」，双手持刃拦腰反切，砍向$n的胸口",
      "force" => 80,
      "attack" => 0,
      "parry" => 55,
      "dodge" => 50,
      "damage" => 25,
      "lvl" => 80,
      "damage_type" => "割伤",
      "skill_name" => "临溪观鱼"
    },
    %{
      "action" => "$N挥舞$w，使出一招「张弓望的」，上劈下撩，左挡右开，齐齐罩向$n",
      "force" => 90,
      "attack" => 0,
      "parry" => 55,
      "dodge" => 65,
      "damage" => 30,
      "lvl" => 100,
      "damage_type" => "割伤",
      "skill_name" => "张弓望的"
    },
    %{
      "action" => "$N一招「风送轻舟」，左脚跃步落地，$w顺势往前，挟风声劈向$n的$l",
      "force" => 120,
      "attack" => 0,
      "parry" => 85,
      "dodge" => 75,
      "damage" => 35,
      "lvl" => 120,
      "damage_type" => "割伤",
      "skill_name" => "风送轻舟"
    },
    %{
      "action" => "$N盘身驻地，一招「川流不息」，挥出一片流光般的刀影，向$n的全身涌去",
      "force" => 140,
      "attack" => 0,
      "parry" => 90,
      "dodge" => 90,
      "damage" => 40,
      "lvl" => 140,
      "damage_type" => "割伤",
      "skill_name" => "川流不息"
    }
  ]

  @impl true
  def id(), do: "taiji-dao"

  @impl true
  def valid_enable(usage), do: usage in ["blade", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 45, neili: 43}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "blade" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 60 ->
        {:error, "你的体力不够练太极刀法。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的内力不够练太极刀法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 taiji-dao.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      not is_nil(max_neili) and max_neili < 500 ->
        {:error, "你的内力修为不够。\n"}

      Stats.skill(stats, "force") < 100 ->
        {:error, "你的内功火候太浅。\n"}

      Stats.skill(stats, "blade") < lvl ->
        {:error, "你的基本刀法水平有限，无法领会更高深的太极刀法。\n"}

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

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
