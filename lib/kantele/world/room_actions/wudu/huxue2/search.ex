defmodule Kantele.World.RoomActions.Wudu.Huxue2.Search do
  @moduledoc """
  #65 `d/wudu/huxue2.c::do_search`（虎穴深处翻白骨找铜牌）。

  `search|sousuo bone|遗骨`：

  - 房间 state `not_tongpai = 1` 时只播「只听呼啦一声，从里面窜出来一只大老鼠。」；
  - 否则在房间地面生成 `wudu:tongpai`、置 `not_tongpai = 1`、排 86400 秒后重置。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Wudu.Common

  @room_id "wudu:huxue2"
  @state_key "not_tongpai"
  @regenerate_ms 86_400_000

  @impl true
  def run(conn, %{verb: verb, trailing: arg, room_id: @room_id})
      when verb in ["search", "sousuo"] do
    case String.trim(arg) do
      a when a in ["bone", "遗骨"] -> search_bone(conn)
      _ -> Common.render(conn, "你要搜索什么？\n")
    end
  end

  def run(_conn, _params), do: :not_handled

  defp search_bone(conn) do
    conn = Common.vision(conn, @room_id, "\n$N轻轻拨动那堆白骨。\n\n")

    if Common.truthy?(Common.get_room_state(@room_id, @state_key)) do
      Common.vision(conn, @room_id, "只听呼啦一声，从里面窜出来一只大老鼠。\n")
    else
      Common.put_room_state(@room_id, @state_key, 1)
      Common.spawn_room_item(@room_id, "wudu:tongpai")
      schedule_regenerate()
      Common.vision(conn, @room_id, "只听“当啷……”一声，从里面滚出来一面铜牌。\n\n\n")
    end
  end

  defp schedule_regenerate do
    :timer.apply_after(@regenerate_ms, __MODULE__, :regenerate, [])
  end

  @doc "LPC `regenerate()`：86400 秒后铜牌可再次翻出。"
  def regenerate do
    Common.put_room_state(@room_id, @state_key, 0)
    :ok
  end
end
