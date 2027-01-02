defmodule Kantele.Combat.Skills.XuefuMizong do
  @moduledoc """
  武学实装「xuefu-mizong」（源 xuefu-mizong.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/xuefu_mizong/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "xuefu-mizong"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 30}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太低了，不能练血蝠迷踪。\n"}

      character.meta.vitals.neili < 40 ->
        {:error, "你的内力不够练血蝠迷踪。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "只见$n一招「福满乾坤」，身形陡然纵起，躲过了$N这一招。\n",
    "$n一式「五蝠献寿」，身形晃动，向一旁飘出，避开了$N这一招。。\n$n使出「洞天福地」，一个空心筋斗向后翻出，避开了$N的凌厉攻势。\n",
    "$n一招「云龙百蝠」，身随意转，$N只觉眼前一花，$n已绕至$N的身后。\n",
    "$n一式「血蝠迷踪」，身子掣忽一转，$N只觉的眼前一花，失去了目标。\n"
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
end
