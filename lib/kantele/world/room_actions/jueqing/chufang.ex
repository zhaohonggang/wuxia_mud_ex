defmodule Kantele.World.RoomActions.Jueqing.Chufang do
  @moduledoc """
  `d/jueqing/chufang.c::do_serve`（`add_action("do_serve", "serve")`）。

  LPC 原文要点（逐条对齐）：
  - `me->query("family/family_name") != "绝情谷"` →
    `notify_fail("厨师大眼一瞪，说道：你又不是绝情谷的，吃白食啊？\\n")`。
  - `present("man tou", this_player())` →
    `notify_fail("厨师眉头一皱，说道：吃完了再拿，别浪费食物。\\n")`。
  - `present("water", this_object())` → 同一句拒绝（注意查的是**房间地上**，不是背包）。
  - `query("ricewater") > 0`（`create()` 置 5）→ 广播「厨师将一个馒头和一碗清水递到$N手中，笑道：你慢用。\\n」，
    发 `jueqing:npc/obj/mantou` 与 `jueqing:npc/obj/water` 各一件，`add("ricewater", -1)`。
  - 否则广播「厨师对$N歉声道：嗨，吃的喝的都没了。\\n」。

  `ricewater` 初值 5 对应 LPC `create()` 的 `set("ricewater", 5)`；运行期由
  `Kantele.World.Room.get_state_by_id/2` / `put_state_by_id/3` 读写房间 state。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @mantou "jueqing:mantou"
  @water "jueqing:water"
  @ricewater_key "ricewater"
  @default_ricewater 5

  @deny_family "厨师大眼一瞪，说道：你又不是绝情谷的，吃白食啊？\n"
  @deny_waste "厨师眉头一皱，说道：吃完了再拿，别浪费食物。\n"
  @text_serve "厨师将一个馒头和一碗清水递到{npc}手中，笑道：你慢用。\n"
  @text_sold_out "厨师对{npc}歉声道：嗨，吃的喝的都没了。\n"

  @impl true
  def run(conn, %{verb: "serve", room_id: room_id}) do
    character = current(conn)

    cond do
      NpcHelpers.family_name(character) != "绝情谷" ->
        Helpers.render_to_player(conn, @deny_family)

      Helpers.carries?(character, "man tou") ->
        Helpers.render_to_player(conn, @deny_waste)

      room_water?(conn, room_id) ->
        Helpers.render_to_player(conn, @deny_waste)

      true ->
        serve(conn, room_id, ricewater(conn, room_id))
    end
  end

  def run(conn, _params), do: conn

  defp serve(conn, room_id, remaining) when remaining > 0 do
    conn
    |> Helpers.broadcast_vision(room_id, @text_serve)
    |> Helpers.give_item(@mantou)
    |> Helpers.give_item(@water)
    |> then(fn c ->
      Room.put_state_by_id(room_id, @ricewater_key, remaining - 1)
      c
    end)
  end

  defp serve(conn, room_id, _remaining),
    do: Helpers.broadcast_vision(conn, room_id, @text_sold_out)

  # `present("water", this_object())`：房间地上是否有清水（测试可注入）。
  defp room_water?(conn, room_id) do
    case Map.get(conn.private || %{}, :chufang_room_water) do
      bool when is_boolean(bool) -> bool
      _ -> NpcHelpers.room_has_item?(room_id, "water")
    end
  end

  defp ricewater(conn, room_id) do
    case Map.get(conn.private || %{}, :chufang_ricewater) do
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
