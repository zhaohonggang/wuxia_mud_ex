defmodule Kantele.Combat.Skills.QixingBu do
  @moduledoc """
  武学实装「qixing-bu」（源 qixing-bu.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/qixing_bu/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "qixing-bu"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 35, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 40 ->
        {:error, "你的体力太差了，不能练倒转七星步。\n"}

      character.meta.vitals.neili < 30 ->
        {:error, "你的内力太差了，不能练倒转七星步。\n"}

      true -> :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
