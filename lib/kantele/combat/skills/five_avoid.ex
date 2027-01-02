defmodule Kantele.Combat.Skills.FiveAvoid do
  @moduledoc """
  武学实装「five-avoid」（源 five-avoid.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/five_avoid/
  """

  use Kantele.Combat.Skill

  @actions [
    %{
      "action" => "可是$n微微一笑，$N眼前水雾弥漫，$n已使出『水遁』借水而逝。\n",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 60,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "却见$n抛下手中兵刃，扑向路边的一棵大树，转眼和枝叶混为一体，$N茫然四顾，不知$n已经靠『木遁』躲开攻击。\n",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 70,
      "damage" => 0,
      "lvl" => 69,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$n原地一转，立时钻入土中。$N这一招落到了空处，惊道『土遁』！\n",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 80,
      "damage" => 0,
      "lvl" => 99,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$n随手打出一团火球，喝道『火遁』！ 整个人消失在\ufffd火球中。\n",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 90,
      "damage" => 0,
      "lvl" => 149,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$n哈哈一笑，把手中的兵刃交错一击，喝道“看我『金遁』”，突然精光耀眼，$N眼前一花，这一招不知落到了何处。\n",
      "force" => 0,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 100,
      "damage" => 0,
      "lvl" => 199,
      "damage_type" => "瘀伤"
    }
  ]

  @impl true
  def id(), do: "five-avoid"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 65, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 70 ->
        {:error, "你的气力不够,不能修炼五行遁。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_dodge_msg(limb)` 内部调用 `query_action(this_player(), 0)`，
  # 文案随技能等级变化；引擎传 arity 2 形态以拿到防守方等级。
  @impl true
  def query_dodge_msg(_limb, victim) do
    level = Map.get(victim.skills, "five-avoid", 0)

    Map.get(query_action(level, &:rand.uniform/1), "action")
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def perform_list() do
    %{
      "break" => Kantele.Combat.Skills.Performs.FiveAvoid.Break
    }
  end
end
