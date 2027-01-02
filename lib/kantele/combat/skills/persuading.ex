defmodule Kantele.Combat.Skills.Persuading do
  @moduledoc """
  武学实装「persuading」（源 persuading.c，由 translate_skill.exs 生成）
  
  **已迁移**：valid_enable(_usage) 返回 false（LPC 无 valid_enable 覆盖，基类默认）。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：skill_improved
  - perform/exert 路由骨架见 tmp/perf_out/persuading/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "persuading"

  # 核对说明：valid_enable 已按 LPC 实现（基类默认）
  @impl true
  def valid_enable(_usage), do: false

  # LPC `valid_learn(object me)`（源 persuading.c）—— 源内无条件 notify_fail，恒不可学
  @impl true
  def valid_learn(_stats, _character) do
    {:error, "渡世济人要在实践中提高。\n"}
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
