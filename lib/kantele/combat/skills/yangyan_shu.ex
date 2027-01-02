defmodule Kantele.Combat.Skills.YangyanShu do
  @moduledoc """
  武学实装「yangyan-shu」（源 yangyan-shu.c，由 translate_skill.exs 生成）
  
  **已迁移**：valid_enable(_usage) 返回 false（LPC 无 valid_enable 覆盖，基类默认）。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：skill_improved, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/yangyan_shu/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "yangyan-shu"

  # 核对说明：valid_enable 已按 LPC 实现（基类默认）
  @impl true
  def valid_enable(_usage), do: false

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  # LPC `skill_improved`：10 的倍数且 per<30 时 per+1，播「颜值要爆表」（HIG）；
  # 其余播「颜值有所提升」（HIM）。
  @impl true
  def skill_improved(stats, _context) do
    lvl = Stats.skill(stats, "yangyan-shu")

    {stats, notices} =
      if rem(lvl, 10) == 0 and Stats.per(stats) < 30 do
        {Stats.add_per(stats, 1), ["\e[1;32m你感觉自己的颜值要爆表了。\e[0m\n"]}
      else
        notices =
          if rem(lvl, 10) == 0 do
            ["\e[1;32m你感觉自己的颜值要爆表了。\e[0m\n"]
          else
            ["\e[1;35m你用心学习养颜术，感觉自己的颜值有所提升。\e[0m\n"]
          end

        {stats, notices}
      end

    {stats, notices}
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
