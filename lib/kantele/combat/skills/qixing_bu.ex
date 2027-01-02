defmodule Kantele.Combat.Skills.QixingBu do
  @moduledoc """
  武学实装「qixing-bu」（源 qixing-bu.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/qixing_bu/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "qixing-bu"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 35, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 40 ->
        {:error, "你的体力太差了，不能练倒转七星步。\n"}

      character.meta.vitals.neili < 30 ->
        {:error, "你的内力太差了，不能练倒转七星步。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n一式「翩翩若惊鸿」，身不倾，脚不移，身体如行云流水般直滑出丈余。\n",
    "$n一式「游龙出海」，忽然一弯腰，全身贴地而行，顿时闪过了$N的凌厉攻势。\n",
    "$n一式「倒转七星」，足不动，手不抬，一转眼间便绕到了$N的身后。\n",
    "$n一式「无影无踪」，一转身间，四面八方飘动着无数个$n的身影，令$N手足无措。\n",
    "$n一式「逆转乾坤」，左踏巽，右转乾，身行一晃，便到几丈远的地方。\n",
    "$n一式「直冲云霄」，身在空中，左脚在右足上一点，从$N头顶腾空而过。\n",
    "$n一式「芙蓉出水」，长袖一拂，全身化为一道白影，幽幽地从$N头顶飘落。\n",
    "$n一式「秋风扫落叶」，身行倏的从$N的眼前直绕到身后，$N瞪大了两眼，不明所以。\n",
    "$n一式「蓦然回手」，身行倏的从$N的眼前飘过，潇洒之极。\n"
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
