defmodule Kantele.Combat.Skills.JuemenGun do
  @moduledoc """
  武学实装「juemen-gun」（源 juemen-gun.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/juemen_gun/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions [
    %{
      "action" => "$N斜里冲前一步，身法诡异，手中$w横扫$n的$l",
      "force" => 220,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 50,
      "damage" => 40,
      "lvl" => 0,
      "damage_type" => "挫伤"
    },
    %{
      "action" => "$N忽然直身飞入半空，很久也不见人影，$n正搜寻间，$N已",
      "force" => 210,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 55,
      "damage" => 45,
      "lvl" => 0,
      "damage_type" => "挫伤"
    },
    %{
      "action" => "$N原地一个后滚翻，却在落地的一刹那，身体向$n平飞过",
      "force" => 210,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 60,
      "damage" => 35,
      "lvl" => 0,
      "damage_type" => "挫伤"
    },
    %{
      "action" => "$N突然一个急转身，$w横扫一圈后挟着猛烈的劲道打向$n的$l",
      "force" => 200,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 65,
      "damage" => 45,
      "lvl" => 0,
      "damage_type" => "挫伤"
    },
    %{
      "action" => "$N向前扑出，顺势一滚，接着翻身跳起，手里$w斜向上击向$n的$l",
      "force" => 220,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 55,
      "damage" => 30,
      "lvl" => 0,
      "damage_type" => "挫伤"
    }
  ]

  @impl true
  def id(), do: "juemen-gun"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "parry", "staff"]

  @impl true
  def practice_cost(), do: %{qi: 45, neili: 38}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 60 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 50 ->
        {:error, "你的内力不够练绝门棍。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 juemen-gun.c）
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      not is_nil(max_neili) and max_neili < 200 ->
        {:error, "你的内力太弱，无法练绝门棍。\n"}

      Stats.query_dex(stats) < 23 ->
        {:error, "你的身法不够灵活，无法练绝门棍。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n右脚轻轻一点跃开躲过了$N的攻击。\n",
    "$n向旁边扑出，顺势一滚，闪到一边。\n",
    "$n斜里冲前一步，身法诡异，$N这一招落到空处。\n",
    "$n忽然直身飞入半空，很久也不见人影，半响后竟闪到了$N的背后。\n",
    "$n突然一个急转身，$N的这一招滑到了一边。\n"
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

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
