defmodule Kantele.Character.JingliLimit do
  @moduledoc """
  精力天花板计算（对应 LPC clone/user/user.c `query_current_jingli_limit`）

  公式照抄 LPC 原文：

      limit  = magic_points / 30 + int * 30
      limit += limit * query("improve/jingli") / 100
      if (query("animaout")) limit += limit * 4 / 10
      limit += SKILL_D(mapped_force)->query_jingli_improve(me)

  ## EX 已知差异（按 0 处理，如实标注）

  - `improve/jingli` 百分比加成：EX 无此 dbase 字段，按 0 处理。
  - `SKILL_D(...)->query_jingli_improve/1` 钩子：EX 技能模块无此回调
    （仅有 `query_neili_improve/2`，见 NeiliLimit），按 0 处理。
  - `animaout`：EX 出窍状态落在 `character.meta.env[:animaout]`（布尔），
    存在且为 true 时生效，与历史实现（naobaijin 效果）一致。

  LPC 整除语义：先算 `div(limit * 4, 10)` 再相加（先乘后除），不得改写为
  `div(limit * 14, 10)` 之类的等价式以外的形式——此处保持先乘后除原样。

  本模块供 `Kantele.Character.RespirateEvent` 瓶颈判定使用；
  `Kantele.Item.Effect.Naobaijin` 的同式计算复用本模块（单一口径）。
  """

  alias Kantele.Character.Stats

  @doc """
  当前精力上限。`character` 可为 nil（只传入 stats 时 animaout 按 false 处理，
  与「无角色额外状态」一致）。
  """
  def current(%Stats{} = stats, character \\ nil) do
    magic_points = magic_points(character)
    limit = div(magic_points, 30) + (stats.int || 0) * 30

    if animaout?(character) do
      limit + div(limit * 4, 10)
    else
      limit
    end
  end

  # LPC `query("magic_points")`：EX 落在 attributes["magic_points"]（字符串键）。
  defp magic_points(nil), do: 0

  defp magic_points(character) do
    case Map.get(character.attributes || %{}, "magic_points", 0) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  # LPC `query("animaout")`：EX 落在 meta.env[:animaout]。
  defp animaout?(nil), do: false

  defp animaout?(character) do
    env = Map.get(character.meta || %{}, :env) || %{}
    Map.get(env, :animaout) == true
  end
end
