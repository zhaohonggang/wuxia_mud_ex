defmodule Kantele.Combat.Skills.Xiaoyaoyou do
  @moduledoc """
  武学实装「xiaoyaoyou」（源 xiaoyaoyou.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/xiaoyaoyou/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N一掌轻出，一招「清风斜雨」直袭$n的$l，了无半点痕迹",
      "force" => 30,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 30,
      "damage" => 2,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "清风斜雨"
    },
    %{
      "action" => "$N转过身来，一招「垂钓江畔」，左脚轻点，右掌挥向$n的脸部",
      "force" => 50,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 40,
      "damage" => 5,
      "lvl" => 10,
      "damage_type" => "瘀伤",
      "skill_name" => "垂钓江畔"
    },
    %{
      "action" => "$N虚步侧身，一招「落叶雅意」，手腕一转，劈向$n",
      "force" => 60,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 45,
      "damage" => 10,
      "lvl" => 20,
      "damage_type" => "瘀伤",
      "skill_name" => "落叶雅意"
    },
    %{
      "action" => "$N一招「归路未晓」，双掌化作无数掌影，轻飘飘的拍向$n",
      "force" => 70,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 55,
      "damage" => 15,
      "lvl" => 34,
      "damage_type" => "瘀伤",
      "skill_name" => "归路未晓"
    },
    %{
      "action" => "$N一招「春风拂柳」，左掌手指微微张开，拂向n的手腕",
      "force" => 90,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 70,
      "damage" => 20,
      "lvl" => 45,
      "damage_type" => "瘀伤",
      "skill_name" => "春风拂柳"
    },
    %{
      "action" => "$N使出一招「逍遥世间」，一掌拍出，仿佛不食半点人间烟火",
      "force" => 110,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 75,
      "damage" => 25,
      "lvl" => 59,
      "damage_type" => "瘀伤",
      "skill_name" => "逍遥世间"
    },
    %{
      "action" => "$N身形飘忽，一招「我心犹怜」，双掌软绵绵的拍向$n",
      "force" => 120,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 80,
      "damage" => 30,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "我心犹怜"
    }
  ]

  @impl true
  def id(), do: "xiaoyaoyou"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "parry", "unarmed"]

  @impl true
  def practice_cost(), do: %{qi: 60, neili: 45}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太差了，不能练逍遥游拳法。\n"}

      character.meta.vitals.neili < 50 ->
        {:error, "你的内力太差了，不能练逍遥游拳法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 xiaoyaoyou.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "学习逍遥游拳法必须空手。\n"}

      Stats.skill(stats, "force") < 100 ->
        {:error, "你的内功火候不够，无法学逍遥游拳法。\n"}

      not is_nil(max_neili) and max_neili < 800 ->
        {:error, "你的内力修为太弱，无法练逍遥游拳法。\n"}

      Stats.skill(stats, "unarmed") < lvl ->
        {:error, "你的基本拳脚水平有限，无法领会更高深的逍遥游拳法。\n"}

      Stats.skill(stats, "dodge") < lvl ->
        {:error, "你的基本轻功水平有限，无法领会更高深的逍遥游拳法。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n一个「蜻蜓点水」，躲过了$N这一招。\n",
    "$n身形向后一纵，使出一招「细胸巧翻云」，避过了$N的攻击。\n",
    "$n使出「虚怀若谷」，恰好躲过了$N的攻势。\n但是$n身形飘忽，轻轻一纵，早已避开。\n",
    "$n身形微晃，有惊无险地避开了$N这一招。\n"
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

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
      "xian" => Kantele.Combat.Skills.Performs.Xiaoyaoyou.Xian
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
