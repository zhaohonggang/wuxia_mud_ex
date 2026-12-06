defmodule Kantele.Combat.Skills.BaituoXinfa do
  @moduledoc """
  武学实装「baituo-xinfa」（源 baituo-xinfa.c，由 translate_skill.exs 生成）

  **已迁移**：`valid_enable(usage)` → `usage in ["force"]`；`valid_force(force)` → `force in ["hamagong"]`；`practice_cost()` = `nil`（只能学不能练）。`valid_learn` 继承基类默认 `:ok`。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：exert_function_file, practice_skill, valid_force, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/baituo_xinfa/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "baituo-xinfa"

  @impl true
  def valid_enable(usage), do: usage in ["force"]

  @impl true
  def valid_force(force), do: force in ["hamagong"]

  @doc "只能学(learn)不能练（LPC practice_skill 返回失败）"
  @impl true
  def practice_cost(), do: nil

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
