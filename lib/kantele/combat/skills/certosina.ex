defmodule Kantele.Combat.Skills.Certosina do
  @moduledoc """
  武学实装「certosina」（源 certosina.c，由 translate_skill.exs 生成）

  **已迁移**：technic 类型技能，`valid_enable(_usage)` 返回 `false`（LPC 无 valid_enable 覆盖，基类默认）。`valid_learn/2` 始终返回 `:ok`（LPC 返回 1）。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/certosina/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "certosina"

  # 核对说明：valid_enable 已按 LPC 技艺类技能实现（返回 false）
  @impl true
  def valid_enable(_usage), do: false

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
