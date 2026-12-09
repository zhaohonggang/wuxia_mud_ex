defmodule Kantele.Character.SkillUpgrade do
  @moduledoc """
  技能升级统一入口（对应 LPC `feature/skill.c:342`）。

  LPC 任意 `improve_skill` 造成等级 +1 时都会调用
  `SKILL_D(skill)->skill_improved(this_object())`；EX 的 `Stats.improve_skill/2`
  是纯数据函数，故由本模块在升级成功后补调技能回调。所有会抬高技能等级的
  路径都应走 `improve/2`，不要直接调 `Stats.improve_skill/2` 后自行拼装结果。

  LPC 回调里的 `tell_object/write` 私有文案通过 `skill_improved/2` 返回，
  侧载到 `stats.skill_notices`（不入库、不进 JSON）；命令/事件层在渲染前用
  `take_character_notices/1` 取走。未实现 `/2` 的旧技能继续走 `/1`。
  """

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skills

  @doc """
  升一级并在成功时触发 `skill_improved/1`，返回 `{stats, improved?}`。

  文案侧载在 `stats.skill_notices` 中，调用方若需要展示，用
  `take_character_notices/1`（有 character 时）或 `Stats.take_notices/1` 取走。
  """
  def improve(%Stats{} = stats, skill_id) when is_binary(skill_id) do
    {stats, improved?, _notices} = improve(stats, skill_id, %{})
    {stats, improved?}
  end

  def improve(stats, _skill_id), do: {stats, false}

  @doc """
  带角色上下文升级，返回 `{stats, improved?, notices}`。

  `context` 原样传给技能的 `skill_improved/2`，用于读取 vitals/marks/conditions
  等 Stats 之外的状态；`notices` 同时侧载进返回的 stats，兼容只解二元组的调用方。
  """
  def improve(%Stats{} = stats, skill_id, context) when is_binary(skill_id) do
    {stats, improved?} = Stats.improve_skill(stats, skill_id)

    if improved? do
      {stats, notices} = apply_skill_improved(skill_id, stats, context)
      {Stats.append_notices(stats, notices), true, notices}
    else
      {stats, false, []}
    end
  end

  def improve(stats, _skill_id, _context), do: {stats, false, []}

  @doc "仅触发旧式 `skill_improved/1`（已升级后的 stats → 新 stats）"
  def apply_skill_improved(skill_id, stats) when is_binary(skill_id) do
    case Skills.get(skill_id) do
      mod when is_atom(mod) and not is_nil(mod) ->
        if function_exported?(mod, :skill_improved, 1),
          do: mod.skill_improved(stats),
          else: stats

      _ ->
        stats
    end
  end

  def apply_skill_improved(_skill_id, stats), do: stats

  @doc """
  触发带上下文的 `skill_improved/2`，返回 `{stats, notices}`。

  优先 `/2`；技能未覆盖时由 `Kantele.Combat.Skill` 的默认 `/2` 回落 `/1`。
  """
  def apply_skill_improved(skill_id, stats, context) when is_binary(skill_id) do
    case Skills.get(skill_id) do
      mod when is_atom(mod) and not is_nil(mod) ->
        cond do
          function_exported?(mod, :skill_improved, 2) ->
            {stats, notices} = mod.skill_improved(stats, context)
            {stats, List.wrap(notices)}

          function_exported?(mod, :skill_improved, 1) ->
            {mod.skill_improved(stats), []}

          true ->
            {stats, []}
        end

      _ ->
        {stats, []}
    end
  end

  def apply_skill_improved(_skill_id, stats, _context), do: {stats, []}

  @doc "从 character 的 stats 中取走升级文案，返回 `{character, notices}`。"
  def take_character_notices(%{meta: %{} = meta} = character) do
    case Map.get(meta, :stats) do
      %Stats{} = stats ->
        {stats, notices} = Stats.take_notices(stats)
        {%{character | meta: %{meta | stats: stats}}, notices}

      _ ->
        {character, []}
    end
  end

  def take_character_notices(character), do: {character, []}

  @doc "把侧载文案拼成可直接 render 的文本（保持 LPC 调用顺序）。"
  def notices_text(notices) when is_list(notices), do: IO.iodata_to_binary(notices)
  def notices_text(_), do: ""
end