defmodule Kantele.Combat.Skills.YunvShenfa do
  @moduledoc """
  武学实装「yunv-shenfa」（源 yunv-shenfa.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/yunv_shenfa/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "yunv-shenfa"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练玉女身法。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "但是$n身形一转，使出「麝熏微度」，蓦地不见，避开了这一招。\n",
    "$n一招「西施浣纱」，身随意转，倏地往一旁挪开了三尺。\n",
    "$n身形飘忽，瞻之在前，忽焉在后，却是「走马兰台」的身法。\n",
    "$n使出「洛河清波」，犹如在水面滑行一般，身形晃了开去。\n",
    "可是$n的身影飘飘渺渺，竟丝毫不着力，是一式「蓬山万重」的身法。\n"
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
