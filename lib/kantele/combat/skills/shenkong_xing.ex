defmodule Kantele.Combat.Skills.ShenkongXing do
  @moduledoc """
  武学实装「shenkong-xing」（源 shenkong-xing.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/shenkong_xing/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "shenkong-xing"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练身空行。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n使出一招「心空」，身体向侧后飘去。\n",
    "$n使出一招「誓言空」，双足一点，跃至数丈之外。\n",
    "$n使出一招「莲空」，身形一变，滑至$N身后。\n",
    "$n大吼一声，使出一招「大安空」，从$N头顶越过。\n",
    "$n使出一招「佛空」，如轻鸿般飘去，瞬间又闪至$N面前。\n",
    "$n使出一招「金刚空」，顿时$N周围都是$n的身影。\n"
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
