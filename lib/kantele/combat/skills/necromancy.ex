defmodule Kantele.Combat.Skills.Necromancy do
  @moduledoc """
  武学实装「necromancy」（源 necromancy.c，由 translate_skill.exs 生成）
  
  **已迁移**：valid_enable(_usage) 返回 false（LPC 无 valid_enable 覆盖，基类默认）。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/necromancy/
  **已迁移：**`valid_learn(stats)` 匹配 LPC `necromancy.c` 一门门槛：
  `longxiang>=本门`。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "necromancy"

  # 核对说明：valid_enable 已按 LPC 实现（基类默认）
  @impl true
  def valid_enable(_usage), do: false

  @impl true
  def valid_learn(stats) do
    lvl = Stats.skill(stats, id())
    longxiang = Stats.skill(stats, "longxiang")

    cond do
      longxiang < lvl ->
        {:error, "你的龙相般若功太低了，无法修炼更高深的降伏法。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
