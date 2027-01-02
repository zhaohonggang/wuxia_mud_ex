defmodule Kantele.Combat.Skills.QiulinShiye do
  @moduledoc """
  秋林师业（对照 `kungfu/skill/qiulin-shiye.c`）
  
  空手/轻功载体：`valid_enable("unarmed")` / `valid_enable("dodge")` / `valid_enable("parry")`。
  
  绝招实现见 `lib/kantele/combat/skills/performs/qiulin_shiye/`。
  
  核对说明：
  - LPC `valid_learn` 为 `return 1`（无门槛），本版同样放行；
  - LPC `practice_skill` 已迁移：qi<40 时拒（由 practice 流程的体力检查把关），扣 qi 30、不耗 neili；
  - 招式表未建模。
  """

  use Kantele.Combat.Skill

  @impl true
  def id(), do: "qiulin-shiye"

  @impl true
  def valid_enable(usage), do: usage in ["unarmed", "dodge", "parry"]

  @impl true
  def valid_learn(_stats), do: :ok

  @doc "练招消耗：LPC practice_skill 扣 qi 30（不耗 neili）"
  @impl true
  def practice_cost(), do: %{qi: 30, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 40 ->
        {:error, "你的体力太差了，不能练秋林拾叶。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "只见$n略一低头，形似弯腰拾叶，轻而易举的躲过$N这一招。\n",
    "但是$n目光流转，双肩微动，脚步轻移已避开了$N的攻击。\n",
    "然而$n微微移步向前，仿佛直走中宫却又飘忽不定，$N的攻势全部落空。\n但是$n身形如竹叶飞舞，随风绕着$N的出招飘动，好象要击中，却若无物。\n",
    "可是$n身随意转，仿佛闲庭散步，人却已在数丈以外，闪过了这一招。\n"
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  @impl true
  def query_action(_level, _rng \\ &:rand.uniform/1), do: %{}

  @impl true
  def perform_list() do
    %{"wu" => Kantele.Combat.Skills.Performs.QiulinShiye.Wu}
  end
end
