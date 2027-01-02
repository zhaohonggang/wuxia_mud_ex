defmodule Kantele.Combat.Skills.FeiyanHuixiang do
  @moduledoc """
  武学实装「feiyan-huixiang」（源 feiyan-huixiang.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/feiyan_huixiang/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "feiyan-huixiang"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练飞燕回翔。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "但是$n身形飘忽，轻轻一纵，一招「乳燕投林」，举重若轻的避开这一击。\n",
    "$n身随意转，一式「雪花飞舞」，倏地往一旁飘开数尺，避过了这一招。\n",
    "可是$n侧身一让，使出「柳絮轻飘」，$N这一招扑了个空。\n",
    "却见$n足不点地，一招「腾云驾雾」，身形滴溜溜一转，往旁闪开数尺，躲了开去。\n",
    "$n左脚一点右脚背，身形往上一拔，一招「一鹤冲天」，轻轻巧巧地避开了这一招。\n"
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
