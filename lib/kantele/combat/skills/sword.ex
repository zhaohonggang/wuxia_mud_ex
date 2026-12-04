defmodule Kantele.Combat.Skills.Sword do
  @moduledoc """
  武学实装「sword」（源 sword.c，由 translate_skill.exs 生成）

  **已迁移**：`valid_enable(usage)` → `usage == "sword"`；`practice_cost()` = `%{qi: 50, neili: 30}`（与 LPC SKILL 默认一致）；`valid_learn` 继承基类默认 `:ok`。LPC `kungfu/skill/sword.c` 除 `inherit SKILL` 外无钩子，迁移完成。
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "sword"

  @impl true
  def valid_enable(usage), do: usage == "sword"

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
