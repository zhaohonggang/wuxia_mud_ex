defmodule Kantele.Combat.Skills.AnyingFuxiang do
  @moduledoc """
  武学实装「anying-fuxiang」（源 anying-fuxiang.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/anying_fuxiang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "anying-fuxiang"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 10, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练暗影浮香。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n一个「月上柳梢头」，随着$N的攻势飘起，从容躲过这一招。\n",
    "$n使出一招「大漠孤烟直」，猛然纵起丈余，结果$N扑了个空。\n",
    "$n身形一摇，幻出几个人影，一招「碎影舞斜阳」躲过了$N的攻势。\n",
    "$n一招「燕子三抄水」纵身跃起，倏忽已落至$N身后。\n",
    "$n左一摇，右一晃，一招「云深不知处」已轻松闪过。\n",
    "$n双足一点，斜斜飞起，使出「斜日杏花飞」已闪到$N身侧。\n"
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
