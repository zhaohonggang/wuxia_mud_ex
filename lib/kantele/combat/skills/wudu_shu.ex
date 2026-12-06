defmodule Kantele.Combat.Skills.WuduShu do
  @moduledoc """
  武学实装「wudu-shu」（源 wudu-shu.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/wudu_shu/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "wudu-shu"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 100, neili: 250}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 150 ->
        {:error, "你的体力太差了，不能练习乌渡术。\n"}

      character.meta.vitals.neili < 300 ->
        {:error, "你的内力太差了，不能练习乌渡术。\n"}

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
