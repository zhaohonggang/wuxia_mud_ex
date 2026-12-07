defmodule Kantele.Combat.Skills.TechnicCognize do
  @moduledoc """
  武学实装「technic-cognize」（源 technic-cognize.c，由 translate_skill.exs 生成）

  **已迁移**：valid_enable(_usage) 返回 false（LPC 无 valid_enable 覆盖，基类默认）。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - perform/exert 路由骨架见 tmp/perf_out/technic_cognize/
  **已迁移：**`valid_learn(stats)` 匹配 LPC `technic-cognize.c`：恒拒绝，
  文案「技能修养是你工艺技能方面的体会，无法通过简单学习获得提升。」。
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "technic-cognize"

  # 核对说明：valid_enable 已按 LPC 实现（基类默认）
  @impl true
  def valid_enable(_usage), do: false

  @impl true
  def valid_learn(_stats), do: {:error, "技能修养是你工艺技能方面的体会，无法通过简单学习获得提升。\n"}

  # LPC technic-cognize.c:11-15 `int valid_research(object me)`：无条件拒绝。
  @impl true
  def valid_research(_stats, _character) do
    {:error, "技能修养来自你对工艺技术精髓的熟悉运用，无法通过研究提升。\n"}
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
