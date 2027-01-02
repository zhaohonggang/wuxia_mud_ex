defmodule Kantele.Combat.Skills.ChaoyangFengwu do
  @moduledoc """
  武学实装「chaoyang-fengwu」（源 chaoyang-fengwu.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/chaoyang_fengwu/
  """

  use Kantele.Combat.Skill

  alias Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "chaoyang-fengwu"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练朝阳凤舞。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n一个「百鸟朝奉」，跃起数尺，躲过了$N这一招。\n",
    "$n身形向后一纵，使出一招「凤翼天翔」，避过了$N的攻击。\n",
    "$n使出「丹凤朝阳」，向前跃开数步，恰好躲过了$N的攻势。\n",
    "$n一招「凤舞九天」，身形一展，姿态美妙地躲了开去。\n"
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
