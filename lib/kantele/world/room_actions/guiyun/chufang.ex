defmodule Kantele.World.RoomActions.Guiyun.Chufang do
  @moduledoc """
  `d/guiyun/chufang.c::do_serve`（`add_action("do_serve", "serve")`）：

  - `family/family_name != "桃花岛"` → `notify_fail("厨娘道：你不是桃花岛弟子，不能拿取食物。\\n")`
  - `present("zongzi", me) || present("tea", me)` →
    `notify_fail("厨娘道：吃完了再拿，别浪费食物。\\n")`
  - `query("ricewater") > 0`（`create()` 置 5）→ 广播「厨娘连声答应，递给$N一杯香茶和一个粽子。\\n」，
    发 `guiyun:zongzi` 与 `wudang:xiangcha` 各一件，房间 `ricewater` 减 1
  - 否则广播「厨娘对$N歉声道：嗨，吃的喝的都没了。\\n」
  """

  use Kantele.World.RoomAction

  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @family "桃花岛"
  @zongzi "guiyun:zongzi"
  @tea "wudang:xiangcha"
  @ricewater_key "ricewater"
  @default_ricewater 5

  @deny_family "厨娘道：你不是桃花岛弟子，不能拿取食物。\n"
  @deny_waste "厨娘道：吃完了再拿，别浪费食物。\n"
  @text_serve "厨娘连声答应，递给{npc}一杯香茶和一个粽子。\n"
  @text_sold_out "厨娘对{npc}歉声道：嗨，吃的喝的都没了。\n"

  @impl true
  def run(conn, %{verb: "serve", room_id: room_id}) do
    character = current(conn)

    cond do
      NpcHelpers.family_name(character) != @family ->
        Helpers.render_to_player(conn, @deny_family)

      Helpers.carries?(character, "zongzi") or Helpers.carries?(character, "tea") ->
        Helpers.render_to_player(conn, @deny_waste)

      true ->
        serve(conn, room_id, ricewater(conn, room_id))
    end
  end

  def run(conn, _params), do: conn

  defp serve(conn, room_id, remaining) when remaining > 0 do
    conn
    |> Helpers.broadcast_vision(room_id, @text_serve)
    |> Helpers.give_item(@zongzi)
    |> Helpers.give_item(@tea)
    |> then(fn c ->
      Room.put_state_by_id(room_id, @ricewater_key, remaining - 1)
      c
    end)
  end

  defp serve(conn, room_id, _remaining),
    do: Helpers.broadcast_vision(conn, room_id, @text_sold_out)

  defp ricewater(conn, room_id) do
    case Map.get(conn.private || %{}, :guiyun_chufang_ricewater) do
      n when is_integer(n) ->
        n

      _ ->
        case Room.get_state_by_id(room_id, @ricewater_key) do
          n when is_integer(n) -> n
          _ -> @default_ricewater
        end
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
