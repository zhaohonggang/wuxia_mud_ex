defmodule Kantele.Combat.Skills.ChineseAnthem do
  @moduledoc """
  武学实装「chinese-anthem」（源 chinese-anthem.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/chinese_anthem/
  """

  use Kantele.Combat.Skill
  @actions []

  @impl true
  def id(), do: "chinese-anthem"

  @impl true
  def valid_enable(usage), do: usage in ["chuixiao-jifa", "guzheng-jifa", "tanqin-jifa"]

  @impl true
  def practice_cost(), do: %{qi: 50, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.jing < 80 ->
        {:error, "你的精神不够好，没法练习了。\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你现在实在是太累了。\n"}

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
