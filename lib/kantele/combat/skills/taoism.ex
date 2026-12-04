defmodule Kantele.Combat.Skills.Taoism do
  @moduledoc """
  武学实装「taoism」（源 taoism.c，由 translate_skill.exs 生成）

  已自动化：静态招式 0 式、valid_enable、valid_learn。
  LPC `practice_skill(object me)` 只 `notify_fail("天师正道只能靠学习来提高。\n")`：
  本实现以 `practice_cost() == nil`（practice 命令拒绝）+
  `practice_check/1`（直接给出同一文案）表达，迁移完成。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "taoism"

  # LPC `taoism.c` 未定义 valid_enable，且 `type()` 返回 "knowledge"（非武学用法）；
  # 维持 false 表示不可 enable 到任何战斗/内功槽位。
  @impl true
  def valid_enable(_usage), do: false

  # LPC `valid_learn(object me)`（源 taoism.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    gender = gender_of(character)

    cond do
      (gender == "无性") and (lvl > 19) ->
        {:error, "你刚听一会儿，便觉心智迷糊，原来你没有阳刚之\n气，无法领会里面的阴阳变化之道。\n"}

      true ->
        :ok
    end
  end

  @doc "只能学(learn)不能练（LPC practice_skill 返回失败）"
  @impl true
  def practice_cost(), do: nil

  # LPC `practice_skill(object me)`：唯一分支是 notify_fail。
  @impl true
  def practice_check(_character), do: {:error, "天师正道只能靠学习来提高。\n"}

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  # LPC `me->query("gender")`
  defp gender_of(%{meta: %{env: %{gender: gender}}}), do: gender
  defp gender_of(_character), do: "男性"
end
