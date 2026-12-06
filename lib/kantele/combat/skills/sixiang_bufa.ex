defmodule Kantele.Combat.Skills.SixiangBufa do
  @moduledoc """
  武学实装「sixiang-bufa」（源 sixiang-bufa.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, query_effect_dodge, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/sixiang_bufa/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "sixiang-bufa"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 58, neili: 65}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太差了，不能练四象步法。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力太差了，不能练习四象步法。\n"}

      true -> :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def perform_list() do
    %{
      "fei" => Kantele.Combat.Skills.Performs.SixiangBufa.Fei
    }
  end
end
