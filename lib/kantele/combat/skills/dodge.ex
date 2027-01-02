defmodule Kantele.Combat.Skills.Dodge do
  @moduledoc """
  武学实装「dodge」（源 dodge.c，由 translate_skill.exs 生成）
  
  **已迁移**：`valid_enable(usage)` → `usage == "dodge"`；`practice_cost()` = `%{qi: 50, neili: 30}`（与 LPC SKILL 默认一致）；`valid_learn` 继承基类默认 `:ok`；`query_dodge_msg/1` 落地 LPC `dodge.c` 的五段基础闪避文案。
  """

  use Kantele.Combat.Skill

  @actions []

  # LPC `string *dodge_msg`（kungfu/skill/dodge.c），五段逐条保真。
  @dodge_msgs [
    "但是和$p$l偏了几寸。\n",
    "但是被$p机灵地躲开了。\n",
    "但是$n身子一侧，闪了开去。\n",
    "但是被$p及时避开。\n",
    "但是$n已有准备，不慌不忙的躲开。\n"
  ]

  @impl true
  def id(), do: "dodge"

  @impl true
  def valid_enable(usage), do: usage == "dodge"

  @doc "练习消耗：默认 qi 50 / neili 30"
  @impl true
  def practice_cost(), do: %{qi: 50, neili: 30}

  # LPC `query_dodge_msg()`： limb 不参与基础文案选择。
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
