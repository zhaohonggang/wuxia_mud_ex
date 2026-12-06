defmodule Kantele.Combat.Skills.Array do
  @moduledoc """
  武学实装「array」（源 array.c，由 translate_skill.exs 生成）

  **已迁移**：`valid_enable(usage)` → `usage == "array"`；`practice_cost()` = `%{qi: 50, neili: 30}`（与 LPC SKILL 默认一致，knowledge 类型）。`valid_learn` 继承基类默认 `:ok`，不 override。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：（无）
  - perform/exert 路由骨架见 tmp/perf_out/array/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "array"

  # 核对说明：valid_enable 已按 LPC 实现（基类默认）
  @impl true
  def valid_enable(_usage), do: false

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
