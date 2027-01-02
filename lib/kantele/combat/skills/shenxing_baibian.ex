defmodule Kantele.Combat.Skills.ShenxingBaibian do
  @moduledoc """
  神行百变（对照 `kungfu/skill/shenxing-baibian.c`）
  
  轻功载体：`valid_enable("dodge")` / `valid_enable("move")`。
  
  绝招实现见 `lib/kantele/combat/skills/performs/shenxing_baibian/`。
  
  核对说明：
  - LPC `valid_learn` 无门槛（return 1），本版同样放行；
  - LPC `practice_skill` 已迁移：qi<50 / neili<30 时拒（由 practice 流程的体力检查把关），
    扣 qi 40；LPC 内力侧写作 `me->add("neill", -14)`（**拼写错误 `neill`**，该键不存在，
    内力实际不减），故 `practice_cost` 的 neili 记 0 —— 原样 bug 保真；
  - 招式表未建模（`query_action` 返回空）。
  """

  use Kantele.Combat.Skill

  @impl true
  def id(), do: "shenxing-baibian"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def valid_learn(_stats), do: :ok

  @doc "练招消耗：LPC practice_skill 扣 qi 40（内力侧因 `neill` 拼写 bug 实际不减，记 0）"
  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练神行百变。\n"}

      character.meta.vitals.neili < 30 ->
        {:error, "你的内力太差了，不能练神行百变。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n一式「行云流水」，身不倾，脚不移，身体如行云流水般直滑出丈余。\n",
    "$n一式「潜音夜行」，忽然一弯腰，全身贴地而行，顿时闪过了$N的凌厉攻势。\n",
    "$n一式「移步换形」，足不动，手不抬，一转眼间便绕到了$N的身后。\n",
    "$n一式「分身化影」，一转身间，四面八方飘动着无数个$n的身影，令$N手足无措。\n",
    "$n一式「凌波微步」，左踏巽，右转乾，身行一晃，便到几丈远的地方。\n",
    "$n一式「更上层楼」，身在空中，左脚在右足上一点，从$N头顶腾空而过。\n",
    "$n一式「仙子出水」，长袖一拂，全身化为一道白影，幽幽地从$N头顶飘落。\n",
    "$n一式「峰回路转」，身体如陀螺般急转，登时一股气流涌出，令$N难以动弹。\n",
    "$n一式「临行秋波」，身行倏的从$N的眼前直绕到身后，$N瞪大了两眼，不明所以。\n",
    "$n一式「浪子回头」，身行倏的从$N的眼前飘过，长发一甩，潇洒之极。\n"
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  @impl true
  def query_action(_level, _rng \\ &:rand.uniform/1), do: %{}

  @impl true
  def perform_list() do
    %{"piao" => Kantele.Combat.Skills.Performs.ShenxingBaibian.Piao}
  end
end
