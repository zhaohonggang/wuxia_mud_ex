defmodule Kantele.Combat.Skills.JinsheYoushenbu do
  @moduledoc """
  武学实装「jinshe-youshenbu」（源 jinshe-youshenbu.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/jinshe_youshenbu/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "jinshe-youshenbu"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练金蛇游身步。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n身行如鬼魅般一晃，刹那间已远去数丈之外，$N顿时扑了个空。\n",
    "$n的身行顿时变得如蛇一般柔软，随着$N的招式左右摆动，竟使得$N招招落空。\n",
    "$n如一缕青烟般绕着$N飞快旋转，看得$N一阵头晕眼花，急忙收招跳开。\n",
    "$n怪异的一笑，身行朦胧，$N的凌厉招式竟然透体而过，原来竟是一具幻影。\n"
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
end
