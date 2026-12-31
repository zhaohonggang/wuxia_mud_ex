defmodule Kantele.World.RoomActions.CloseAction do
  @moduledoc """
  数据驱动的 `do_close` 房间 handler（批量机制 #3，仿 `MessageOnly` / `VisionMove`）。

  配置**全部来自世界数据** `data/world/*.ucl` 的房间字段
  `action_config = { close = { ... } }`（loader 解析进 `Room.action_config`，
  运行时经 `Room.action_config_by_id/1` 读取）；本模块只保留通用执行逻辑，
  **不含任何房间专属文案 / 方向 / 门槛**。未配置 `close` 的房间返回 `:not_handled`。

  覆盖两类形状：

  1. **立即关**（`mode = "now"`）—— 广播 `vision`（`{npc}` 由房间频道渲染为
     行动者名）并删自己出口；`neighbor_room` / `neighbor_dir` / `neighbor_notice`
     存在时再删邻居房对向出口并向邻居房播一句。`wiz_level` 可选：等级不足
     返回 `:not_handled`（交回全局 `CloseCommand`）。
  2. **延迟关**（`mode = "after"`）—— 先广播 `called`（「招呼/点头」），再用
     `DynamicExit.close_after/4` 登记定时器（`delay_ms` + `timer_key`），到点按
     `callbacks` 删两侧出口并各播一句。`timer_key` 与对应 `open` 一致（LPC 同一
     `call_out` 槽位），所以 `close` 会顶掉 `open` 的定时器。

  参数校验顺序由 `check` 决定（`"arg_first"` / `"open_first"`），因为 LPC 两处
  原文的守卫顺序不同，提示文案也因此不同。`args` 缺省表示不校验参数
  （LPC `do_close()` 无参）。

  ## UCL 字段

  | 字段 | 必填 | 说明 |
  |------|:---:|------|
  | `check` | ✓ | `"arg_first"` / `"open_first"` |
  | `dir` | ✓ | 要删的出口方向 |
  | `already_closed` | ✓ | 门已关时的提示（`write`） |
  | `args` | | 接受的口令列表；缺省不校验 |
  | `wrong_arg` | | 口令不符的提示（有 `args` 时必填） |
  | `wiz_level` | | 最低管理员等级；不足返回 `:not_handled` |
  | `mode` | ✓ | `"now"` / `"after"` |
  | `vision` | now | 关门广播 |
  | `neighbor_room` / `neighbor_dir` / `neighbor_notice` | | 邻居房同步删出口 + 播报 |
  | `delay_ms` / `timer_key` / `called` / `callbacks` | after | 延迟关（回调项 `{ room dir notice }`） |

  ## 未纳入本表的两个 handler

  `hangzhou:loveroom`（置 `temp["plugin"]` + 江湖通告）与 `room:qianting` /
  `room:zoudao`（盘龙居双向木门，取消自动关门定时器）形状独特，仍保留各自的
  `.ex`；其中盘龙两房已共用 `Room.Panlong.Gate.close_gate/7`。
  """

  use Kantele.World.RoomAction

  alias Kantele.Admin.Access
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Helpers

  @impl true
  def run(conn, %{trailing: trailing, room_id: room_id}) do
    case close_config(room_id) do
      nil -> :not_handled
      cfg -> run_config(conn, room_id, cfg, String.trim(trailing || ""))
    end
  end

  defp close_config(room_id) do
    case Room.action_config_by_id(room_id) do
      %{"close" => cfg} when is_map(cfg) -> cfg
      _ -> nil
    end
  end

  defp run_config(conn, room_id, cfg, arg) do
    if allowed?(conn, cfg) do
      cond do
        check?(cfg, "arg_first") and not arg_ok?(cfg, arg) ->
          Helpers.render_to_player(conn, Map.fetch!(cfg, "wrong_arg"))

        not DynamicExit.open?(room_id, Map.fetch!(cfg, "dir")) ->
          Helpers.render_to_player(conn, Map.fetch!(cfg, "already_closed"))

        check?(cfg, "open_first") and not arg_ok?(cfg, arg) ->
          Helpers.render_to_player(conn, Map.fetch!(cfg, "wrong_arg"))

        true ->
          do_close(conn, room_id, cfg)
      end
    else
      :not_handled
    end
  end

  defp check?(%{"check" => value}, value), do: true
  defp check?(_cfg, _value), do: false

  defp allowed?(conn, %{"wiz_level" => level}) when is_integer(level) do
    case Map.get(conn, :character) do
      %{} = character -> Access.has_level?(character, level)
      _ -> false
    end
  end

  defp allowed?(_conn, _cfg), do: true

  defp arg_ok?(%{"args" => args}, arg) when is_list(args), do: arg in args
  defp arg_ok?(_cfg, _arg), do: true

  # 立即关：广播 + 删自己出口（+ 可选邻居房）
  defp do_close(conn, room_id, %{"mode" => "now"} = cfg) do
    conn = DynamicExit.close(conn, room_id, Map.fetch!(cfg, "dir"), Map.fetch!(cfg, "vision"))
    close_neighbor(cfg)
    conn
  end

  # 延迟关：先播「招呼」并登记定时器，到点由回调删两侧出口
  defp do_close(conn, room_id, %{"mode" => "after"} = cfg) do
    conn = Helpers.broadcast_vision(conn, room_id, Map.fetch!(cfg, "called"))

    DynamicExit.close_after(
      Map.fetch!(cfg, "delay_ms"),
      room_id,
      Map.fetch!(cfg, "timer_key"),
      callbacks(cfg)
    )

    conn
  end

  defp callbacks(%{"callbacks" => list}) when is_list(list) do
    Enum.map(list, fn entry ->
      {Map.fetch!(entry, "room"), Map.fetch!(entry, "dir"), Map.get(entry, "notice")}
    end)
  end

  defp close_neighbor(%{"neighbor_room" => room, "neighbor_dir" => dir} = cfg) do
    Room.delete_exit(room, dir)

    if notice = Map.get(cfg, "neighbor_notice") do
      Room.tell_room(%Room{id: room}, notice)
    end
  end

  defp close_neighbor(_cfg), do: :ok
end
