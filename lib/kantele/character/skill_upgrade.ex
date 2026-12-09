defmodule Kantele.Character.SkillUpgrade do
  @moduledoc """
  技能升级统一入口（对应 LPC `feature/skill.c:342`）。

  LPC 任意 `improve_skill` 造成等级 +1 时都会调用
  `SKILL_D(skill)->skill_improved(this_object())`；EX 的 `Stats.improve_skill/2`
  是纯数据函数，故由本模块在升级成功后补调技能回调。所有会抬高技能等级的
  路径都应走 `improve/2`，不要直接调 `Stats.improve_skill/2` 后自行拼装结果。
  """

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skills

  @doc """
  升一级并在成功时触发 `skill_improved/1`，返回 `{stats, improved?}`。
  """
  def improve(%Stats{} = stats, skill_id) when is_binary(skill_id) do
    {stats, improved?} = Stats.improve_skill(stats, skill_id)

    if improved? do
      {apply_skill_improved(skill_id, stats), true}
    else
      {stats, false}
    end
  end

  def improve(stats, _skill_id), do: {stats, false}

  @doc "仅触发技能升级回调（已升级后的 stats → 新 stats）"
  def apply_skill_improved(skill_id, stats) when is_binary(skill_id) do
    case Skills.get(skill_id) do
      mod when is_atom(mod) and not is_nil(mod) ->
        if function_exported?(mod, :skill_improved, 1) do
          mod.skill_improved(stats)
        else
          stats
        end

      _ ->
        stats
    end
  end

  def apply_skill_improved(_skill_id, stats), do: stats
end
