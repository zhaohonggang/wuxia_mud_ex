defmodule Kantele.Combat.Skills.HuashanShenfa do
  @moduledoc """
  武学实装「huashan-shenfa」（源 huashan-shenfa.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/huashan_shenfa/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "huashan-shenfa"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n一式「巨鹏亮翅」，两臂鹏举如翼，在剌剌风声中，从$N头顶横跃而过。\n",
    "$n一式「风送紫霞」，如一阵清风，舒缓地闪过了$N的凌厉攻势。\n",
    "$n一式「燕回朝阳」，轻盈地一跃，一转眼间便绕到了$N的身后。\n",
    "$n一式「却别苍松」，一转身间，向后飘出近一丈远\n",
    "$n一式「旭日初升」，全身笔直，拔地而起，在半空中一转，已落到几丈远的地方。\n",
    "$n一式「金雁横空」，身体如一只金雁般行云流水地滑出丈余。\n",
    "$n一式「晚月朗星」，双脚点地，全身化为一道白影，急速绕着$N打了几转。\n",
    "$n一式「幻眼云湮」，身形陡地变得飘忽不定，令$N无法看清。\n",
    "$n一式「苍龙盘岭」，宛若一条矫矢苍龙，围着$N急速地盘旋了几圈。\n"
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

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练华山身法。\n"}

      true ->
        :ok
    end
  end
end
