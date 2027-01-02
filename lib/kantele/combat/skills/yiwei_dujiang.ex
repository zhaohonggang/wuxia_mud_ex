defmodule Kantele.Combat.Skills.YiweiDujiang do
  @moduledoc """
  武学实装「yiwei-dujiang」（源 yiwei-dujiang.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/yiwei_dujiang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "yiwei-dujiang"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练一苇渡江。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 yiwei-dujiang.c）
  @impl true
  def valid_learn(stats, _character) do
    cond do
      Stats.dex(stats) < 24 ->
        {:error, "你先天身法不足！\n"}

      Stats.int(stats) < 26 ->
        {:error, "你先天悟性不足！\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n一式「一苇渡江」，前后脚脚尖脚跟相靠，身体如行云流水般滑出丈余。\n",
    "$n一式「雨燕掠波」，双臂前伸，全身贴地平飞，顿时闪过了$N的凌厉攻势。\n",
    "$n一式「苍龙出水」，双脚点地，全身化为一道白影，急速绕着$N打了几转。\n",
    "$n身形飘飘，使出一招「身随意转」，避过了$N的攻击。\n",
    "$n使出「洛河清波」，犹如在水面滑行一般，身形晃了开去。\n",
    "$n一个「银鹭渡海」，跃起数尺，躲过了$N这一招。\n"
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
      "dujiang" => Kantele.Combat.Skills.Performs.YiweiDujiang.Dujiang
    }
  end
end
