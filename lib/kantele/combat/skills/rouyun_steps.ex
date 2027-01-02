defmodule Kantele.Combat.Skills.RouyunSteps do
  @moduledoc """
  柔云步（对照 `kungfu/skill/rouyun-steps.c`）
  
  轻功载体：`valid_enable("dodge")`、`valid_enable("move")`。
  
  核对说明：
  - LPC `query_action` 返回移动动作，本模型未实现。
  - `zong`（柔云纵）为随机传送技能，目标为随机房间。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @impl true
  def id(), do: "rouyun-steps"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def valid_learn(stats, _character) do
    if Stats.dex(stats) <= 30 do
      {:error, "你的身法不够，难以领会柔云步法。"}
    else
      :ok
    end
  end

  @doc "练招消耗：LPC practice_skill 扣 qi 45 / neili 20"
  @impl true
  def practice_cost(), do: %{qi: 45, neili: 20}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练柔云步法。\n"}

      character.meta.vitals.neili < 50 ->
        {:error, "你的内力太差了，不能练柔云步法。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n使一式『云中鹤影』，身形纵离地面数尺，躲过了$N这一招。\n",
    "$n身形飘飘，使出一式『云彩飘忽』，避过了$N的攻击。\n",
    "$n使出一式『云雾缭绕』，$N眼前已没了$n的踪影。\n",
    "$n施展出一式『云雨不定』，身影急幌，在千钧一发间躲过了$N的攻势。\n",
    "$n衣袂飘飘，一式『云蒸霞蔚』，轻灵地避了开去。\n",
    "$n立即使出一式『云海浮沉』，沉肩滑步，微晃身影，避开了$N的攻击。\n",
    "$n立刻使一式『云影万千』，身形忽进忽退，忽左忽右，$N的攻击已然无效。\n"
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  @impl true
  def query_action(_level, _rng \\ &:rand.uniform/1), do: %{}

  @impl true
  def perform_list() do
    %{"zong" => Kantele.Combat.Skills.Performs.RouyunSteps.Zong}
  end
end
