defmodule Kantele.Combat.Skills.FeixingShu do
  @moduledoc """
  飞星术（对照 `kungfu/skill/feixing-shu.c`）
  
  暗器/飞星载体：`valid_enable("throwing")` / `valid_enable("parry")`。
  
  绝招实现见 `lib/kantele/combat/skills/performs/feixing_shu/`。
  
  学习门槛 `valid_learn/2`（force>=50 / dodge>=40 / poison>=30 / dex>=25 / poison>=self / throwing>=self）与
  练招消耗 `practice_cost`（qi 50 / neili 48）已按 LPC 迁移（2026-10-30）。招式表沿用基类占位 TODO。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @impl true
  def id(), do: "feixing-shu"

  @impl true
  def valid_enable(usage), do: usage in ["throwing", "parry"]

  @impl true
  def valid_learn(stats, _character) do
    cond do
      Stats.skill(stats, "force") < 50 ->
        {:error, "你的内功心法火候不够，无法学飞星术。\n"}

      Stats.skill(stats, "dodge") < 40 ->
        {:error, "你的轻功火候不够，无法学习飞星术。\n"}

      Stats.skill(stats, "poison") < 30 ->
        {:error, "你的毒功火候不够，无法领悟飞星术。\n"}

      Stats.dex(stats) < 25 ->
        {:error, "你的身法不够灵巧，无法学习飞星术。\n"}

      Stats.skill(stats, "poison") < Stats.skill(stats, id()) ->
        {:error, "你的毒功水平有限，无法领悟更高深的飞星术。\n"}

      Stats.skill(stats, "throwing") < Stats.skill(stats, id()) ->
        {:error, "你的基本暗器水平有限，无法领悟更高深的飞星术。\n"}

      true ->
        :ok
    end
  end

  @doc "练招消耗：LPC practice_skill 扣 qi 50 / neili 48"
  @impl true
  def practice_cost(), do: %{qi: 50, neili: 48}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 60 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的内力不够练飞星术。\n"}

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
    "$N眼前一花，却见$n竟然已离自己有数丈之远，却没见$n如何躲过自己的攻击的?�n",
    "$N一个不留神，$n已没了踪影。$N急转身，却见$n在那儿向自己招手。\n",
    "$N一招攻出，$n已然不见，$N茫然四顾，却不见$n的影子！\n"
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  @impl true
  def query_action(_level, _rng \\ &:rand.uniform/1), do: %{}

  @impl true
  def perform_list() do
    %{"hua" => Kantele.Combat.Skills.Performs.FeixingShu.Hua}
  end
end
