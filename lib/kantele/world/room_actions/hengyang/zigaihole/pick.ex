defmodule Kantele.World.RoomActions.Hengyang.Zigaihole.Pick do
  @moduledoc """
  紫盖仙洞（`d/hengyang/zigaihole.c`）的 `do_pick`（`add_action("do_pick", "pick")`）。

  `pick book`：须房间 `marks/移` 已置且 `marks/拿` 未置（石桌推开且书未被取），
  发给玩家 `hengyang:zigai_book`（「紫盖剑谱」）并置 `marks/拿`。

  LPC 原文见 `d/hengyang/zigaihole.c:68-96`。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @move_key "marks/移"
  @taken_key "marks/拿"
  @book "hengyang:zigai_book"
  @vision "$N从坑中将「紫盖剑谱」拿了出来。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    cond do
      String.trim(arg || "") != "book" ->
        Helpers.render_to_player(conn, "你要拿什么？\n")

      truthy?(Room.get_state_by_id(room_id, @taken_key)) or
          not truthy?(Room.get_state_by_id(room_id, @move_key)) ->
        Helpers.render_to_player(conn, "你要拿什么？\n")

      true ->
        Room.put_state_by_id(room_id, @taken_key, 1)

        conn
        |> Helpers.broadcast_vision(room_id, @vision)
        |> Helpers.give_item(@book)
    end
  end

  def run(conn, _params), do: conn

  defp truthy?(value), do: value not in [nil, false]
end
