defmodule Kantele.Combat.Skills.TianmoJue do
  @moduledoc """
  武学实装「tianmo-jue」（源 tianmo-jue.c，由 translate_skill.exs 生成）
  
  **已迁移**：valid_enable(_usage) 返回 false（LPC 无 valid_enable 覆盖，基类默认）。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, skill_improved, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/tianmo_jue/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "tianmo-jue"

  # 核对说明：valid_enable 已按 LPC 实现（基类默认）
  @impl true
  def valid_enable(_usage), do: false

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  # LPC `skill_improved`：tell_object 杀戮欲望文案（HIR），shen -= sklv^2。
  @impl true
  def skill_improved(stats, _context) do
    lvl = Stats.skill(stats, "tianmo-jue")
    notices = ["\e[1;31m你感觉自己内心充满了杀戮的欲望！\e[0m\n"]
    {Stats.add_shen(stats, -(lvl * lvl)), notices}
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
