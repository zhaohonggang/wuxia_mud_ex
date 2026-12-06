defmodule Kantele.Character.NeiliLimit do
  @moduledoc """
  内力天花板计算（对应 LPC clone/user/user.c `query_current_neili_limit`）

  current 语义：基本线（force 基本等级/2 × 10）＋ enable 的那门特殊内功
  等级 × 10 ＋ 该内功的 improve 贡献。瓶颈检查（打坐判定）用本式；
  硬天花板取 valid_enable 最高者的加法式，只有一门内功时两者等价。

  百分比加成（improve/neili%、breakup 任督等）本期不做，留待后续。

  `query_neili_improve` 贡献通过技能模块的 `query_neili_improve/2` 回调分发；
  `character` 可为 nil（只传入 stats 的旧调用点会得到与「无角色额外状态」一致的结果）。
  """

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skills

  @doc """
  当前内力上限

  - force 基本内功未映射特技时：`force/2 × 10`
  - 已映射时：基本线 + 特殊内功等级 × 10 + improve 贡献
  """
  def current(%Stats{} = stats, character \\ nil) do
    base = div(Stats.skill(stats, "force"), 2) * 10

    special =
      case Stats.mapped(stats, "force") do
        nil ->
          0

        skill_id ->
          Stats.skill(stats, skill_id) * 10 + improve(stats, skill_id, character)
      end

    base + special
  end

  # LPC `SKILL_D(force)->query_neili_improve(me)`：按当前启用内功分发。
  # 未登记的技能模块或未实装该钩子的技能按 0 处理（Skill 的默认值）。
  defp improve(stats, skill_id, character) do
    case Skills.get(skill_id) do
      nil -> 0
      module -> module.query_neili_improve(stats, character)
    end
  end
end
