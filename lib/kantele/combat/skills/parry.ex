defmodule Kantele.Combat.Skills.Parry do
  @moduledoc """
  武学实装「parry」（源 parry.c，由 translate_skill.exs 生成）

  **已迁移**：`valid_enable(usage)` → `usage == "parry"`；`practice_cost()` = `%{qi: 50, neili: 30}`（与 LPC SKILL 默认一致）；`valid_learn` 继承基类默认 `:ok`；`query_parry_msg/1` 落地 LPC `parry.c` 的持械 / 空手两套招架文案。
  """

  use Kantele.Combat.Skill

  @actions []

  # LPC `string *parry_msg` / `string *unarmed_parry_msg`（kungfu/skill/parry.c）。
  @parry_msgs [
    "只听见「锵」一声，被$p格开了。\n",
    "结果「当」地一声被$p挡开了。\n",
    "但是被$n用手中兵刃架开。\n",
    "但是$n身子一侧，用手中兵刃格开。\n"
  ]

  @unarmed_parry_msgs [
    "但是被$p格开了。\n",
    "结果被$p挡开了。\n"
  ]

  @impl true
  def id(), do: "parry"

  @impl true
  def valid_enable(usage), do: usage == "parry"

  @doc "练习消耗：默认 qi 50 / neili 30"
  @impl true
  def practice_cost(), do: %{qi: 50, neili: 30}

  # LPC `query_parry_msg(object weapon)`：入参为防守方是否持械。
  @impl true
  def query_parry_msg(true), do: Enum.random(@parry_msgs)
  def query_parry_msg(false), do: Enum.random(@unarmed_parry_msgs)

  @doc "LPC parry_msg 表（供测试与审计）"
  def parry_msgs(), do: @parry_msgs

  @doc "LPC unarmed_parry_msg 表"
  def unarmed_parry_msgs(), do: @unarmed_parry_msgs

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
