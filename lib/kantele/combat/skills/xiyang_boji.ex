defmodule Kantele.Combat.Skills.XiyangBoji do
  @moduledoc """
  武学实装「xiyang-boji」（源 xiyang-boji.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/xiyang_boji/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "xiyang-boji"

  @impl true
  def valid_enable(usage), do: usage in ["dodge"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，无法练习西洋搏击术。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n身子一扭，恰好躲过了$N这一招。\n",
    "可是$n突然飞身后退，敏捷的躲过了$N这一招。\n",
    "$n奋力横移，闪开了$N的追击。\n",
    "$n身随$N转动，忽快忽慢，让$N无法捕捉到$n的踪影。\n",
    "$n嗔目大喝，气势异样恢弘，$N手一软，招数全然落空。\n"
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
