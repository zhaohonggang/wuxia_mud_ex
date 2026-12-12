defmodule Kantele.Character.Teleport do
  @moduledoc """
  房间间瞬移（死亡重生/尸体回收用）

  复用 `MoveEvent.commit` 的两段 Movement 事件机制：旧房间移除角色并转发
  `:to` 事件到目标房间，目标房间加入角色，随后重订阅房间频道。
  """

  import Kalevala.Character.Conn

  alias Kantele.Character.MoveEvent
  alias Kantele.Character.MoveView
  alias Kantele.World.Area

  @doc "把角色从当前房间瞬移到 `to_room_id`（保留此前已排队的状态更新）"
  def teleport(conn, to_room_id) do
    latest = conn.private.update_character || conn.character
    from = latest.room_id

    # A2：area_move / area_move_side 等强制位移同样要写 area_info，
    # 且目标格 Room 可能还没被任何玩家访问过 —— 先按需启动。
    latest =
      latest
      |> Map.put(:room_id, to_room_id)
      |> Area.sync_area_info(from, to_room_id)

    Area.ensure_room_started(to_room_id)

    conn
    |> put_character(latest)
    |> move(:from, from, MoveView, "leave", %{})
    |> move(:to, to_room_id, MoveView, "enter", %{})
    |> unsubscribe("rooms:#{from}", [], &MoveEvent.unsubscribe_error/2)
    |> subscribe("rooms:#{to_room_id}", [], &MoveEvent.subscribe_error/2)
    |> event("room/look")
  end
end
