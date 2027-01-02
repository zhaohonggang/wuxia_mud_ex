defmodule Kantele.Combat.Skills.TaxueWuhen do
  @moduledoc """
  武学实装「taxue-wuhen」（源 taxue-wuhen.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/taxue_wuhen/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "taxue-wuhen"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练踏雪无痕。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n左一点右一晃，随即回到原地，轻巧地躲过了$N这一招。\n",
    "$n腾身跃起一个空翻，并顺势闪到一边。\n",
    "$n轻轻往旁边一纵，就已离$N有了相当的距离，$N这一招自然失效。\n",
    "$n揉身而上，轻灵地跃过$N，闪到了$N的背后。\n",
    "$n身形急闪，斜向前一步，竟然已经躲开了$N的这一招。\n",
    "$N眼前一花，却见$n竟然已离自己有数丈之远，却没见$n如何躲过自己的攻击。\n",
    "$N一个不留神，$n已没了踪影。$N急转身，却见$n在那儿向自己招手。\n",
    "$N一招攻出，$n已然不见，$N茫然四顾，却不见$n的影子！\n"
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
