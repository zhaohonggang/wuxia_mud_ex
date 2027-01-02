defmodule Kantele.Combat.Skills.BeidouXianzong do
  @moduledoc """
  武学实装「beidou-xianzong」（源 beidou-xianzong.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/beidou_xianzong/
  """

  use Kantele.Combat.Skill

  alias Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "beidou-xianzong"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练北斗仙踪步法。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "只见$n一招「仙踪缈去」，身体飘然后退，躲过了$N这一招。\n",
    "$n一个「星宿易位」，向后纵出数丈之远，避开了$N的凌厉攻势。\n",
    "$n使出「奇星而出」，向一旁飘然纵出，轻轻着地。\n",
    "但是$n一招「无中生有」，身形飘忽，早已避开。\n",
    "$n身随意转，一招「化身金虹」倏的不见踪影。\n",
    "可是$n身形不断闪动，一招「流星破空」$N这一招扑了个空。\n",
    "却见$n足不点地，一招「群星送客」往旁窜开数尺，躲了开去。\n",
    "$n身形微晃，一招「仙过九天」有惊无险地避开了$N这一招。\n"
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
