defmodule Kantele.World.RoomActions.Hengyang.HenshanChufang.Serve do
  @moduledoc """
  衡山派厨房（`d/hengyang/henshan_chufang.c`）的 `do_serve`（`add_action("do_serve", "serve")`）。

  `serve`：衡山派弟子可向厨师索要馒头+清水，房间 `ricewater` 计数递减，用完则提示没了。
  非衡山派、身上已有馒头/清水、ricewater 耗尽均拒绝。

  LPC 原文：

      if (me->query("family/family_name") != "衡山派") return notify_fail("...吃白食啊？");
      if (present("man tou", this_player())) return notify_fail("吃完了再拿，别浪费食物。");
      if (present("water", this_object())) return notify_fail("吃完了再拿，别浪费食物。");
      if (query("ricewater") > 0) {
          message_vision("厨师将一个馒头和一碗清水递到$N手中...", me);
          food = new(__DIR__"obj/mantou"); water = new(__DIR__"obj/water");
          food->move(me); water->move(me);
          add("ricewater", -1);
      } else {
          message_vision("厨师对$N抱歉道：嗨，吃的喝的都没了。", me);
      }
  """
  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers

  @family "衡山派"
  @mantou "hengyang:mantou"
  @water "hengyang:water"
  @ricewater_key "ricewater"
  @default_ricewater 5

  @deny_family "厨师大眼一瞪，说道：你又不是衡山派的，吃白食啊？\n"
  @deny_has_food "厨师眉头一皱，说道：吃完了再拿，别浪费食物。\n"
  @text_serve "厨师将一个馒头和一碗清水递到{npc}手中，笑道：你慢用。\n"
  @text_sold_out "厨师对{npc}歉声道：嗨，吃的喝的都没了。\n"

  @impl true
  def run(conn, %{verb: "serve", room_id: room_id}) do
    character = Helpers.current(conn)

    cond do
      NpcHelpers.family_name(character) != @family ->
        Helpers.render_to_player(conn, @deny_family)

      Helpers.carries?(character, "mantou") or Helpers.carries?(character, "water") ->
        Helpers.render_to_player(conn, @deny_has_food)

      true ->
        serve(conn, room_id, ricewater(room_id))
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

  defp ricewater(room_id) do
    case Room.get_state_by_id(room_id, @ricewater_key) do
      n when is_integer(n) -> n
      _ -> @default_ricewater
    end
  end
end
