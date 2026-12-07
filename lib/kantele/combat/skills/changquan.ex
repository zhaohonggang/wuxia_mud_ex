defmodule Kantele.Combat.Skills.Changquan do
  @moduledoc """
  武学实装「changquan」（源 changquan.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/changquan/
  """

  use Kantele.Combat.Skill

  # LPC changquan.c: string main_skill() { return "baihua-cuoquan"; }
  @impl true
  def main_skill, do: "baihua-cuoquan"


  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "只见$N身形一矮，大喝声中一个「冲天炮」对准$n鼻子呼地砸了去",
      "force" => 90,
      "attack" => 0,
      "parry" => 5,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "砸伤",
      "skill_name" => "冲天炮"
    },
    %{
      "action" => "$N左手一分，右拳运气，一招「拔草寻蛇」便往$n的$l招呼过去",
      "force" => 60,
      "attack" => 0,
      "parry" => 5,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "拔草寻蛇"
    },
    %{
      "action" => "$N右拳在$n面门一晃，左掌使了个「叶底偷桃」往$n的$l狠命一抓",
      "force" => 60,
      "attack" => 0,
      "parry" => 5,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "抓伤",
      "skill_name" => "叶底偷桃"
    },
    %{
      "action" => "$N步履一沉，左拳拉开，右拳带风，一招「黑虎掏心」击向$n的$l",
      "force" => 80,
      "attack" => 0,
      "parry" => 5,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "黑虎掏心"
    },
    %{
      "action" => "$N拉开架式，一招「双风贯耳」使得虎虎有风。底下却一脚踢向$n",
      "force" => 70,
      "attack" => 0,
      "parry" => 5,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "双风贯耳"
    },
    %{
      "action" => "$N拉开后弓步，双掌使了个「如封似闭」往$n的$l一推",
      "force" => 50,
      "attack" => 0,
      "parry" => 5,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "如封似闭"
    },
    %{
      "action" => "$N往后一纵，就势使了个「老树盘根」，右腿扫向$n的$l",
      "force" => 50,
      "attack" => 0,
      "parry" => 5,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "砸伤",
      "skill_name" => "老树盘根"
    },
    %{
      "action" => "$N转身左掌护胸，右掌反手使了个「独劈华山」往$n当头一劈",
      "force" => 90,
      "attack" => 0,
      "parry" => 5,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "砸伤",
      "skill_name" => "独劈华山"
    }
  ]

  @impl true
  def id(), do: "changquan"

  @impl true
  def valid_enable(usage), do: usage in ["cuff", "parry", "unarmed"]

  @impl true
  def practice_cost(), do: %{qi: 80, neili: 50}

  @impl true
  def practice_check(character) do
    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练太祖长拳必须空手。\n"}

      character.meta.vitals.qi < 100 ->
        {:error, "你现在手足酸软，休息一下再练吧。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够了。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 changquan.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())

    cond do
      Stats.skill(stats, "baihua-cuoquan") > 0 ->
        {:error, "你已经练成了百花错拳，不必再单独学习。\n"}

      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练太祖长拳必须空手。\n"}

      (Stats.skill(stats, "unarmed") < lvl) and (Stats.skill(stats, "cuff") < lvl) ->
        {:error, "你拳脚与拳法均火候不足，无法领会更高深的太祖长拳。\n"}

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
end
