defmodule Kantele.Combat.Skills.MartialCognize do
  @moduledoc """
  武学实装「martial-cognize」（源 martial-cognize.c，由 translate_skill.exs 生成）

  **已迁移**：valid_enable(_usage) 返回 false（LPC 无 valid_enable 覆盖，基类默认）。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/martial_cognize/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "martial-cognize"

  # 核对说明：valid_enable 已按 LPC 实现（基类默认）
  @impl true
  def valid_enable(_usage), do: false

  # LPC `valid_learn(object me)`（源 martial-cognize.c）—— 源内无条件 notify_fail，恒不可学
  @impl true
  def valid_learn(_stats, _character) do
    {:error, "武学修养是你武学方面的领悟，无法通过简单学习获得提升。\n"}
  end

  # LPC martial-cognize.c:11-15 `int valid_research(object me)`：无条件拒绝。
  @impl true
  def valid_research(_stats, _character) do
    {:error, "武学修养来自你对实战体会的汲取吸收，无法通过研究提升。\n"}
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
