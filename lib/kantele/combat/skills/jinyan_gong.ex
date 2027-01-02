defmodule Kantele.Combat.Skills.JinyanGong do
  @moduledoc """
  武学实装「jinyan-gong」（源 jinyan-gong.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, query_effect_dodge
  - perform/exert 路由骨架见 tmp/perf_out/jinyan_gong/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "jinyan-gong"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 58, neili: 55}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太差了，不能练金雁功。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的内力太差了，不能练金雁功。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 jinyan-gong.c）
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      Stats.skill(stats, "dodge") < 50 ->
        {:error, "你基本轻功修为有限，难以修炼金雁功。\n"}

      not is_nil(max_neili) and max_neili < 500 ->
        {:error, "你内力修为太浅，难以修炼金雁功。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_effect_dodge(object attacker, object me)`：读自身金雁功等级，attacker 不参与。
  @impl true
  def query_effect_dodge(stats) do
    lvl = Stats.skill(stats, "jinyan-gong")

    cond do
      lvl < 30 -> 0
      lvl < 50 -> 10
      lvl < 100 -> 20
      lvl < 150 -> 30
      lvl < 200 -> 40
      true -> 50
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n足尖在地面一点，身形拔地而起，躲开了这一招。\n",
    "却不料$n身形一转，突然转到了$N的身后。\n",
    "$n随着$N攻来的招式飘了起来，就如一片微风中的柳絮一般。\n",
    "$n身形左一晃、右一闪，不知怎么的，从攻击的间隙中钻了出来。\n",
    "$n足不点地地围绕$N连绕三个大圈，把$N这一招避了开去。\n",
    "$n连旋数个大圈，跟着又是一个大圈，身形高高地拔了起来。\n"
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
