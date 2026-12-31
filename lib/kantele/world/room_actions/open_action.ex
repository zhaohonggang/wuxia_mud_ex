defmodule Kantele.World.RoomActions.OpenAction do
  @moduledoc """
  数据驱动的 `do_open` 房间 handler（批量机制 #3，仿 `CloseAction`）。

  配置全部来自世界数据 `data/world/*.ucl` 的房间字段
  `action_config = { open = { ... } }`（loader 解析进 `Room.action_config`，
  运行时经 `Room.action_config_by_id/1` 读取）；本模块只保留通用执行逻辑，
  **不含任何房间专属文案 / 方向 / 门槛**。未配置 `open` 的房间返回 `:not_handled`。

  覆盖形状：**双向门 + 定时自关**
  1. 先判已开（`already_open`），再判参数（`wrong_arg`）；顺序由 `check` 字段决定
  2. `DynamicExit.open/5` 开自己出口 + 播 `vision`
  3. `Room.set_exit/3` 设邻居房对向出口 + `Room.tell_room/2` 播 `neighbor_notice`
  4. `DynamicExit.close_after/4` 登记定时器，到点按 `callbacks` 双向关门
     （`timer_key` 与对应 `close` 同名，互相顶掉定时器）

  ## UCL 字段

  | 字段 | 必填 | 说明 |
  |------|:---:|------|
  | `check` | ✓ | `"open_first"` / `"arg_first"` |
  | `dir` | ✓ | 要开的出口方向 |
  | `already_open` | ✓ | 门已开时的提示（`write`） |
  | `args` | | 接受的口令列表；缺省不校验 |
  | `wrong_arg` | | 口令不符的提示（有 `args` 时必填） |
  | `vision` | ✓ | 开门广播（`{npc}` 由房间频道渲染为行动者名） |
  | `neighbor_room` | ✓ | 邻居房 ID |
  | `neighbor_dir` | ✓ | 邻居房里的对向方向 |
  | `neighbor_notice` | | 邻居房播报文案；缺省静默 |
  | `delay_ms` | ✓ | 自动关门延迟毫秒数 |
  | `timer_key` | ✓ | 定时器键（与对应 `close` 同名，互相顶掉） |
  | `callbacks` | ✓ | 关门回调 `{room, dir, notice}` 列表 |

  ## 未纳入本表的 9 个 handler

  `guanwai:xiuxishi`、`huashan:xiuxishi`（`sleeped` 邻居房文案分支）、
  `lingxiao:shanya`（无「已开」守卫、双 `broadcast_vision`）、
  `foshan:pm_restroom`（`wiz_level` 门槛 + shout 通告）、
  `changan:xunbufang`（钥匙消耗 + `temp` 标记）、
  `hangzhou:loveroom`（单向 `down` 出口 + `temp["plugin"]` 删除 + 江湖通告）、
  `tiezhang:mishi`（物品判重 + `give_item`）、
  `wudu:mishi`（房间状态 + 玩家 flag 双门控 + `give_item`）、
  `shaolin:zhonglou1`（`blade` 检查 + 邻居房文案）形状独特，仍保留各自 `.ex`。
  """

  use Kantele.World.RoomAction

  alias Kantele.Admin.Access
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Helpers

  @impl true
  def run(conn, %{trailing: trailing, room_id: room_id}) do
    case open_config(room_id) do
      nil -> :not_handled
      cfg -> run_config(conn, room_id, cfg, String.trim(trailing || ""))
    end
  end

  defp open_config(room_id) do
    case Room.action_config_by_id(room_id) do
      %{"open" => cfg} when is_map(cfg) -> cfg
      _ -> nil
    end
  end

  defp run_config(conn, room_id, cfg, arg) do
    if allowed?(conn, cfg) do
      cond do
        check?(cfg, "arg_first") and not arg_ok?(cfg, arg) ->
          Helpers.render_to_player(conn, Map.fetch!(cfg, "wrong_arg"))

      DynamicExit.open?(room_id, Map.fetch!(cfg, "dir")) ->
        Helpers.render_to_player(conn, Map.fetch!(cfg, "already_open"))

        check?(cfg, "open_first") and not arg_ok?(cfg, arg) ->
          Helpers.render_to_player(conn, Map.fetch!(cfg, "wrong_arg"))

        true ->
          do_open(conn, room_id, cfg)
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

  # 开门：开自己出口 + 播 vision，设邻居房出口 + 播 neighbor_notice，登记 close_after
  defp do_open(conn, room_id, cfg) do
    conn =
      conn
      |> DynamicExit.open(
           room_id,
           Map.fetch!(cfg, "dir"),
           Map.fetch!(cfg, "neighbor_room"),
           Map.fetch!(cfg, "vision")
         )

    open_neighbor(conn, room_id, cfg)

    DynamicExit.close_after(
      Map.fetch!(cfg, "delay_ms"),
      room_id,
      Map.fetch!(cfg, "timer_key"),
      callbacks(cfg)
    )

    conn
  end

  defp open_neighbor(_conn, room_id,
                   %{"neighbor_room" => room, "neighbor_dir" => dir} = cfg) do
    Room.set_exit(room, dir, room_id)

    if notice = Map.get(cfg, "neighbor_notice") do
      Room.tell_room(%Room{id: room}, notice)
    end
  end

  defp open_neighbor(_conn, _room_id, _cfg), do: :ok

  defp callbacks(%{"callbacks" => list}) when is_list(list) do
    Enum.map(list, fn entry ->
      {Map.fetch!(entry, "room"), Map.fetch!(entry, "dir"), Map.get(entry, "notice")}
    end)
  end
end
