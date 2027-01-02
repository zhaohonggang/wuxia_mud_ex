defmodule Kantele.Combat.Skills.TiannanStep do
  @moduledoc """
  武学实装「tiannan-step」（源 tiannan-step.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/tiannan_step/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "tiannan-step"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练天南身法。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "只见$n一招「旱地拔葱」，身体向上笔直地纵起丈余，躲过了$N这一招。\n",
    "$n一个「雨燕归巢」，向后纵出数丈之远，避开了$N的凌厉攻势。\n",
    "$n使出「破土而出」，向一旁飘然纵出，轻轻着地。\n但是$n身形飘忽，一招「无中生有」轻轻一纵，早已避开。\n",
    "$n身随意转，一招「乘风而去」倏地往一旁挪开了三尺，避过了这一招。\n",
    "可是$n侧身一让，一招「鲧化大鹏」$N这一招扑了个空。\n",
    "却见$n足不点地，一招「青云直上」往旁窜开数尺，躲了开去。\n",
    "$n身形微晃，一招「凤翔九天」有惊无险地避开了$N这一招。\n"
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
