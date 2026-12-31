defmodule Kantele.World.RoomActions.PullAction do
  @moduledoc """
  数据驱动的 `do_pull` 房间 handler（单向开门 + 定时自关）。

  配置全部来自世界数据 `data/world/*.ucl` 的房间字段
  `action_config = { pull = { ... } }`（loader 解析进 `Room.action_config`，
  运行时经 `Room.action_config_by_id/1` 读取）；本模块只保留通用执行逻辑，
  **不含任何房间专属文案 / 方向 / 门槛**。未配置 `pull` 的房间返回 `:not_handled`。

  覆盖形状：**单向开门 + 定时自关**
  1. 先判参数（`args` 不匹配 → `what` 提示）
  2. 再判已开（`already_open` → 提示）
  3. `DynamicExit.open/5` 开自己出口 + 播 `vision`
  4. `DynamicExit.close_after/4` 登记定时器，到点按 `close_msg` 单向关门
     （`timer_key` 与对应 `close` 同名，互相顶掉定时器）

  ## UCL 字段

  | 字段 | 必填 | 说明 |
  |------|:---:|------|
  | `args` | | 接受的口令列表；缺省不校验 |
  | `what` | | 参数不匹配的提示（有 `args` 时必填） |
  | `dir` | ✓ | 要开的出口方向 |
  | `target` | ✓ | 目标房间 ID |
  | `already_open` | | 门已开时的提示（`write`）；缺省不检查已开 |
  | `vision` | ✓ | 开门广播（`{npc}` 由房间频道渲染为行动者名） |
  | `delay_s` | ✓ | 自动关门延迟秒数 |
  | `close_msg` | ✓ | 关门时向房间广播的文案 |
  | `timer_key` | ✓ | 定时器键（与对应 `close` 同名，互相顶掉） |

  ## 未纳入本表的 1 个 handler

  `hengyang:furong1`（无出口操作，只设房间 temp `marks/拉`，不涉及 DynamicExit）
  形状独特，仍保留各自 `.ex`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Helpers

  @impl true
  def run(conn, %{trailing: trailing, room_id: room_id}) do
    case pull_config(room_id) do
      nil -> :not_handled
      cfg -> run_config(conn, room_id, cfg, String.trim(trailing || ""))
    end
  end

  defp pull_config(room_id) do
    case Room.action_config_by_id(room_id) do
      %{"pull" => cfg} when is_map(cfg) -> cfg
      _ -> nil
    end
  end

  defp run_config(conn, room_id, cfg, arg) do
    cond do
      not arg_ok?(cfg, arg) ->
        Helpers.render_to_player(conn, Map.fetch!(cfg, "what"))

      Map.has_key?(cfg, "already_open") and DynamicExit.open?(room_id, Map.fetch!(cfg, "dir")) ->
        Helpers.render_to_player(conn, Map.fetch!(cfg, "already_open"))

      true ->
        do_pull(conn, room_id, cfg)
    end
  end

  defp arg_ok?(%{"args" => args}, arg) when is_list(args), do: arg in args
  defp arg_ok?(_cfg, _arg), do: true

  # 开门：开自己出口 + 播 vision，登记 close_after
  defp do_pull(conn, room_id, cfg) do
    conn =
      conn
      |> DynamicExit.open(
           room_id,
           Map.fetch!(cfg, "dir"),
           Map.fetch!(cfg, "target"),
           Map.fetch!(cfg, "vision")
         )

    DynamicExit.close_after(
      Map.fetch!(cfg, "delay_s") * 1000,
      room_id,
      Map.fetch!(cfg, "timer_key"),
      [{room_id, Map.fetch!(cfg, "dir"), Map.fetch!(cfg, "close_msg")}],
      only_if_open: true
    )

    conn
  end
end
