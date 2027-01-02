defmodule Kantele.Combat.Skills.YunlongShenfa do
  @moduledoc """
  武学实装「yunlong-shenfa」（源 yunlong-shenfa.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/yunlong_shenfa/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "yunlong-shenfa"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练云龙身法。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n一式「龙腾虎跃」，身行一转，猛的跳向一旁,躲过了$N的功势。\n",
    "$n一式「沙场点兵」，双臂置于身后，不急不缓，昂首从$N眼前跨过。\n",
    "$n一式「风雨同舟」，不退反进，一下子绕到了$N的身后。\n",
    "$n一式「养精蓄锐」，缓缓的向后一退，轻松让过了$N的凌厉攻势。\n",
    "$n一式「无心插柳」，左手一扬，身行一晃，便向右飘出丈远。\n",
    "$n一式「苍鹰搏兔」，身体如一只苍鹰，呼的一声从$N的眼前飞过。\n",
    "$n一式「九龙在天」，忽的拔地而起，在半空中一转，已落到几丈远的地方。\n",
    "$n一式「瀑落九天」，全身化为一道白影，忽的一个空翻，从左边飘到右边。\n",
    "$n一式「幻眼云烟」，身形陡地变得飘忽不定，令$N无法看清。\n",
    "$n一式「九天揽月」，宛若一条矫矢苍龙，倏的拔地而起，令$N不敢仰视。\n"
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
