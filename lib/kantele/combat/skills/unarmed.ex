defmodule Kantele.Combat.Skills.Unarmed do
  @moduledoc """
  武学实装「unarmed」（源 unarmed.c，由 translate_skill.exs 生成）

  **已迁移**：`valid_enable(usage)` → `usage == "unarmed"`；`practice_cost()` = `%{qi: 50, neili: 30}`（与 LPC SKILL 默认一致）；`valid_learn` 继承基类默认 `:ok`。LPC `skill_improved(object me)` 是空函数，直接沿用 behaviour 默认 `skill_improved/1`（原样返回 stats），无额外行为。
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "unarmed"

  @impl true
  def valid_enable(usage), do: usage == "unarmed"

  @doc "练习消耗：默认 qi 50 / neili 30"
  @impl true
  def practice_cost(), do: %{qi: 50, neili: 30}

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
