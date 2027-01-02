defmodule Kantele.Combat.Skills.JueqingShenfa do
  @moduledoc """
  武学实装「jueqing-shenfa」（源 jueqing-shenfa.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/jueqing_shenfa/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "jueqing-shenfa"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 35, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 45 ->
        {:error, "你的体力太差了，不能练绝情身法。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n一式「落花有意」，身子掣忽一转，$N只觉的眼前一花，失去了目标。\n",
    "$n一式「俯瞰群峰」，双脚点地，身子突然拔高了丈许，缓缓飘落在$N身后。\n",
    "$n一式「移行换影」，身行一晃，顿时无数条身影一下子出现在$N的面前。\n",
    "$n一式「马失前蹄」，飘然向后一退，躲开$N的凌厉攻势。\n",
    "$n一式「梦醒时分」，身体急转，化为一道白光，虚幻不定的出现在$N的周围。\n"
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
