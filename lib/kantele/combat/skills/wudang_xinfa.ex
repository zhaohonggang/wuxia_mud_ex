defmodule Kantele.Combat.Skills.WudangXinfa do
  @moduledoc """
  武学实装「wudang-xinfa」（源 wudang-xinfa.c，由 translate_skill.exs 生成）

  已自动化：静态招式 0 式、valid_enable、valid_force、practice_cost。
  已迁移：LPC `inherit FORCE` 的 `valid_learn`（基本内功 >= 10）。
  `practice_skill` 只拒绝练习，已由 `practice_cost() == nil` 表达。
  `exert_function_file()` 指向 LPC 中不存在的 `wudang-xinfa/` 目录，无可执行运功，
  故不注册 exert 模块。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "wudang-xinfa"

  @impl true
  def valid_enable(usage), do: usage in ["force"]

  @impl true
  def valid_force(force),
    do:
      force in [
        "yijinjing",
        "taiji-shengong",
        "linji-zhuang",
        "emei-xinfa",
        "shaolin-xinfa",
        "hunyuan-yiqi"
      ]

  # LPC 继承 `FORCE::valid_learn`（inherit/skill/force.c）：基本内功 >= 10。
  @impl true
  def valid_learn(stats, _character) do
    if Stats.skill(stats, "force") < 10 do
      {:error, "你的基本内功火候不够，不能学习特殊内功。\n"}
    else
      :ok
    end
  end

  @doc "只能学(learn)不能练（LPC practice_skill 返回失败）"
  @impl true
  def practice_cost(), do: nil

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
