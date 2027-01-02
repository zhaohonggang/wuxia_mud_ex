defmodule Kantele.Combat.Skills.Mahayana do
  @moduledoc """
  武学实装「mahayana」（源 mahayana.c，由 translate_skill.exs 生成）
  
  **已迁移**：valid_enable(_usage) 返回 false（LPC 无 valid_enable 覆盖，基类默认）。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：skill_improved
  - perform/exert 路由骨架见 tmp/perf_out/mahayana/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "mahayana"

  # 核对说明：valid_enable 已按 LPC 实现（基类默认）
  @impl true
  def valid_enable(_usage), do: false

  # LPC `valid_learn(object me)`（源 mahayana.c）
  @impl true
  def valid_learn(_stats, character) do
    shen = shen_of(character)

    cond do
      shen < 0 ->
        {:error, "你的邪气太重，无法修炼大乘涅磐功。\n"}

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

  # LPC `me->query("shen")`：正邪值
  defp shen_of(%{meta: %{stats: %{shen: n}}}) when is_integer(n), do: n
  defp shen_of(_character), do: 0
end
