defmodule Kantele.Combat.Skills.ChanchuBufa do
  @moduledoc """
  武学实装「chanchu-bufa」（源 chanchu-bufa.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/chanchu_bufa/
  """

  use Kantele.Combat.Skill

  alias Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "chanchu-bufa"

  @impl true
  def valid_enable(usage), do: usage in ["dodge"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 45 ->
        {:error, "你的体力太差了，不能练蟾蜍步法。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "只见$n一招「蟾飞九天」，身体向上笔直地纵起丈余，躲过了$N这一招。\n",
    "但是$n一个使出「蛙鸣震天」，身形飘忽，轻轻一纵，早已避开。\n",
    "$n一招「蛙入稻田」，身行随意转，倏地往一旁挪开了三尺，避过了这一招。\n",
    "可是$n一个「蟾蜍扑虫」，侧身一让，$N这一招扑了个空。\n",
    "却见$n「蟾翻白肚」，足不点地，往旁窜开数尺，躲了开去。\n",
    "$n身形一招「金蟾归月」，身形微晃，有惊无险地避开了$N这一招。\n"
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
