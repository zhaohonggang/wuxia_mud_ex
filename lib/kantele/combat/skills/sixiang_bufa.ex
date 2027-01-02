defmodule Kantele.Combat.Skills.SixiangBufa do
  @moduledoc """
  武学实装「sixiang-bufa」（源 sixiang-bufa.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, query_effect_dodge, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/sixiang_bufa/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "sixiang-bufa"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 58, neili: 65}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太差了，不能练四象步法。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力太差了，不能练习四象步法。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_effect_dodge(object attacker, object me)`：读自身四象步法等级，attacker 不参与。
  @impl true
  def query_effect_dodge(stats) do
    lvl = Stats.skill(stats, "sixiang-bufa")

    cond do
      lvl < 50 -> 0
      lvl < 100 -> 10
      lvl < 150 -> 20
      lvl < 200 -> 30
      lvl < 250 -> 40
      true -> 50
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "只见$n一招「少阴步」，身体向上笔直地纵起丈余，躲过了$N这一招。\n",
    "$n一个「乾兑步」，向后纵出数丈之远，避开了$N的凌厉攻势。\n",
    "$n使出「离震步」，向一旁飘然纵出，轻轻着地。\n但是$n身形飘忽，使出「少阳步」，轻轻一纵，早已避开。\n",
    "$n身随意转「太阴步」，倏地往一旁挪开了三尺，避过了这一招。\n",
    "可是$n侧身一让，一个「巽坎步」，$N这一招扑了个空。\n"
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
  def perform_list() do
    %{
      "fei" => Kantele.Combat.Skills.Performs.SixiangBufa.Fei
    }
  end
end
