defmodule Kantele.World.RoomActions.Mingjiao.Mishi.Ketou do
  @moduledoc """
  `d/mingjiao/mishi.c::do_ketou`：在阳教主遗骨前磕头，取遗信与《乾坤大挪移》羊皮。

  `xin_count < 1` 或羊皮已在世界中 → 「遗骨似乎被别人翻弄过」；否则置 `xin_count = 0`
  并给 `mingjiao:yixin`、`clone_lib:qiankun_book`。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @ketou "$N虔诚地跪下来，在阳教主遗骨前恭恭敬敬地磕了个头。\n"
  @taken "你忽然发现遗骨似乎被别人翻弄过，莫非被人取走了什么东西？\n"
  @found "突然你抬眼看到遗骨下面，有一些东西，你看了看，原来是一封信和一张羊皮。\n"
  @xin_count_key "xin_count"
  @book_id "clone_lib:qiankun_book"

  @impl true
  def run(conn, %{room_id: room_id}) do
    conn = Helpers.broadcast_vision(conn, room_id, @ketou)

    if taken?(room_id) do
      Helpers.render_to_player(conn, @taken)
    else
      Room.put_state_by_id(room_id, @xin_count_key, 0)

      conn
      |> Helpers.give_item("mingjiao:yixin")
      |> Helpers.give_item(@book_id)
      |> Helpers.render_to_player(@found)
    end
  end

  defp taken?(room_id) do
    case Room.get_state_by_id(room_id, @xin_count_key) do
      nil -> true
      false -> true
      count when is_integer(count) and count < 1 -> true
      _ -> book_exists?(room_id)
    end
  end

  defp book_exists?(room_id) do
    case Room.snapshot(room_id) do
      %{items: items} when is_list(items) ->
        Enum.any?(items, fn item ->
          Map.get(item, :id) == @book_id or Map.get(item, "id") == @book_id
        end)

      _ ->
        false
    end
  end
end
