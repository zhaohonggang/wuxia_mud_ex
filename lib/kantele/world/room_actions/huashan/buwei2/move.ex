defmodule Kantele.World.RoomActions.Huashan.Buwei2.Move do
  @moduledoc """
  寝室 `move desk`：首次推开书桌掉落一张纸（`#64`）。

  对应 `d/huashan/buwei2.c::do_move`：房间 state `hs_trigger` 控制只掉一次，
  纸为 `huashan:paper`（挂载在房间地面实例），后续推桌播「纹丝不动」。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:buwei2"
  @flag "hs_trigger"
  @paper "huashan:paper"

  @impl true
  def run(conn, %{verb: "do_move", trailing: arg, room_id: @room_id}) do
    case String.trim(to_string(arg || "")) do
      "desk" ->
        if Common.truthy?(Common.get_room_state(@room_id, @flag)) do
          Common.vision(conn, @room_id, "$N轻轻的推了推书桌，沉重的书桌纹丝不动。\n")
        else
          Common.put_room_state(@room_id, @flag, 1)
          Common.spawn_room_item(@room_id, @paper)

          Common.vision(
            conn,
            @room_id,
            "$N轻轻的推了推书桌，沉重的书桌似乎根本没动...，突然从书桌和\n墙壁之间飘落出一张纸。\n"
          )
        end

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled
end
