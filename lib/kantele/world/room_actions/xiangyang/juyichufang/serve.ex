defmodule Kantele.World.RoomActions.Xiangyang.Juyichufang.Serve do
  @moduledoc """
  `d/xiangyang/juyichufang.c::do_serve`（`actions = { serve = "do_serve" }`）：

  - 玩家已持 `rice`（高粱米饭）或 `soup`（野菜汤碗）→
    `notify_fail("烧饭师傅瞪着一双怪眼：吃不了要兜着走啊？\\n")`
    （`juyichufang` 的 `valid_leave` 已在 UCL 中以 `all_dirs = true` 拦随身携带米饭/汤离开）
  - 房间 `ricewater` > 0（缺省 5）→ 广播「烧饭师傅连声答应，递给$N一碗高粱米饭和一碗野菜汤。\\n」，
    发 `xiangyang:rice` 与 `xiangyang:soup` 各一件，房间 `ricewater` 减 1
  - 否则广播「烧饭师傅对$N歉声道：嗨，吃的喝的都没了。\\n」
  """

  use Kantele.World.RoomAction

  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @rice "xiangyang:rice"
  @soup "xiangyang:soup"
  @ricewater_key "ricewater"
  @default_ricewater 5

  @deny_waste "烧饭师傅瞪着一双怪眼：吃不了要兜着走啊？\n"
  @text_serve "烧饭师傅连声答应，递给{npc}一碗高粱米饭和一碗野菜汤。\n"
  @text_sold_out "烧饭师傅对{npc}歉声道：嗨，吃的喝的都没了。\n"

  @impl true
  def run(conn, %{verb: "serve", room_id: room_id}) do
    character = current(conn)

    cond do
      NpcHelpers.carries?(character, "rice") or NpcHelpers.carries?(character, "soup") ->
        Helpers.render_to_player(conn, @deny_waste)

      true ->
        serve(conn, room_id, ricewater(conn, room_id))
    end
  end

  def run(conn, _params), do: conn

  defp serve(conn, room_id, remaining) when remaining > 0 do
    conn
    |> Helpers.broadcast_vision(room_id, @text_serve)
    |> Helpers.give_item(@rice)
    |> Helpers.give_item(@soup)
    |> then(fn c ->
      Room.put_state_by_id(room_id, @ricewater_key, remaining - 1)
      c
    end)
  end

  defp serve(conn, room_id, _remaining),
    do: Helpers.broadcast_vision(conn, room_id, @text_sold_out)

  defp ricewater(conn, room_id) do
    case Room.get_state_by_id(room_id, @ricewater_key) do
      n when is_integer(n) -> n
      _ -> @default_ricewater
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
