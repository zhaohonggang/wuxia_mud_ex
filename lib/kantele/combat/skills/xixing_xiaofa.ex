defmodule Kantele.Combat.Skills.XixingXiaofa do
  @moduledoc """
  武学实装「xixing-xiaofa」（源 xixing-xiaofa.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：exert_function_file, practice_skill, valid_damage, valid_force
  - perform/exert 路由骨架见 tmp/perf_out/xixing_xiaofa/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "xixing-xiaofa"

  @impl true
  def valid_damage(attacker, victim, damage, _action, rng) do
    if Map.get(victim.skills, "xixing-xiaofa", 0) < 80 or attacker.jiali < 1 do
      {damage, nil}
    else
      ap = Map.get(attacker.skills, "force", 0)
      dp = Map.get(victim.skills, "force", 0)

      if div(ap, 2) + rng.(max(ap, 1)) - 1 < dp do
        {0, xixing_xiao_msg(rng)}
      else
        {damage, nil}
      end
    end
  end

  defp xixing_xiao_msg(rng) do
    case rng.(3) - 1 do
      0 -> "$N只觉得内力源源而泻，转如地下，不由得大吃一惊。\n"
      1 -> "$N只觉得发出的内力犹如石沉大海，被$n尽数转如地下。\n"
      _ -> "$N不住催动内力，但是只觉得$n竟似毫不费力。\n"
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["force"]

  # LPC `valid_learn(object me)`（源 xixing-xiaofa.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    gender = gender_of(character)

    cond do
      Stats.skill(stats, "force") < 80 ->
        {:error, "你的基本内功火候不足，不能学吸功入地小法。\n"}

      (gender == "无性") and (lvl > 99) ->
        {:error, "你无根无性阴阳不调，难以领会高深的吸功入地小法。\n"}

      Stats.skill(stats, "force") < lvl ->
        {:error, "你的基本内功水平有限，不能领会更高深的吸功入地小法。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_neili_improve(object me)`（源 xixing-xiaofa.c）：`lvl*lvl*15*2/100/200`，逐步整除。
  @impl true
  def query_neili_improve(stats, _character) do
    lvl = Stats.skill(stats, "xixing-xiaofa")

    div(div(lvl * lvl * 15 * 2, 100), 200)
  end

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
