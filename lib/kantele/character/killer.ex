defmodule Kantele.Character.Killer do
  @moduledoc """
  「杀手」通缉条件 daemon（对应 LPC `query_condition("killer")`）。

  战斗/剧情代码在玩家杀人后通过 `ConditionEvent.grant/3` 或
  `Conditions.apply_condition/3` 落 `killer` 条件，使其进入通缉状态；
  `FingerD.get_killer_text/0` 通过条件系统判断谁是通缉犯。

  本 daemon 不产生周期性伤害，仅作为持久状态标记：
  - `update_condition/1` 返回 `{:continue}`，条件 indefinite 保留；
  - `do_effect/3` 为空实现（无即时效果）；
  - `family_chinese_name/1` 返回「通缉犯」。

  与 LPC `feature/killer.c` 的差异：LPC 里 killer 条件由 COMBAT_D 落条并
  随时间自动洗清；本端口由 `FingerD.mark_killer/1` / `clear_killer/1`
  显式管理，condition daemon 只负责 `query_condition("killer")` 语义。
  """

  @name "killer"
  @chinese_name "通缉犯"

  @doc "条件 daemon 入口：`{:ok, Kantele.Character.Killer}`。"
  def daemon("killer"), do: {:ok, __MODULE__}
  def daemon(_), do: :error

  @doc "持久标记：每 tick 返回 {:continue}，不自动过期。"
  def update_condition(_info), do: {:continue}

  @doc "无即时生效效果（killer 仅是通缉状态标记）。"
  def do_effect(_state, _cnd, _para), do: {:ok, %{}}

  @doc "中文名。"
  def family_chinese_name(_cnd), do: @chinese_name
end
