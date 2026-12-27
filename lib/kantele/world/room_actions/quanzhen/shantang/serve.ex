defmodule Kantele.World.RoomActions.Quanzhen.Shantang.Serve do
  @moduledoc """
  全真膳堂（`d/quanzhen/shantang.c`）的 `do_serve`（`add_action("do_serve", "serve")`）。

  LPC 原文：

      if (me->query("family/family_name") != "全真教") return notify_fail("火工道人大眼一瞪...");
      if (present("rice", this_player())) return notify_fail("火工道人眉头一皱...");
      if (present("wan", this_object())) return notify_fail("火工道人眉头一皱...");
      if (query("ricewater") > 0) {
          message_vision("火工道人将热气腾腾的饭菜递到你手中，笑道：你慢用。\\n", me);
          food = new(__DIR__"obj/rice"); water = new(__DIR__"obj/bowl");
          food->move(me); water->move(me);
          add("ricewater", -1);
      } else
          message_vision("火工道人对$N歉声道：嗨，吃的喝的都没了。\\n", me);
      return 1;

  `query("ricewater")` 对应房间 state `"ricewater"`（UCL 初始 5）。
  `present("wan", this_object())` 查房间地面 `quanzhen:bowl` 实例。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @family "全真教"
  @rice_item "quanzhen:rice"
  @bowl_item "quanzhen:bowl"
  @state_key "ricewater"

  @outsider "火工道人大眼一瞪，说道：你是哪来的，敢来混饭吃！\n"
  @waste "火工道人眉头一皱，说道：吃完了再拿，别浪费食物。\n"
  @serve_vision "火工道人将热气腾腾的饭菜递到你手中，笑道：你慢用。\n"
  @empty_vision "火工道人对{npc}歉声道：嗨，吃的喝的都没了。\n"

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = Helpers.current(conn)
    family = Map.get(character.meta.family || %{}, :name) || character.meta.family

    cond do
      family != @family ->
        Helpers.render_to_player(conn, @outsider)

      carries?(character.inventory, @rice_item) or bowl_in_room?(room_id) ->
        Helpers.render_to_player(conn, @waste)

      true ->
        ricewater = Room.get_state_by_id(room_id, @state_key) || 0

        if is_integer(ricewater) and ricewater > 0 do
          Room.put_state_by_id(room_id, @state_key, ricewater - 1)

          conn
          |> Helpers.broadcast_vision(room_id, @serve_vision)
          |> Helpers.give_item(@rice_item)
          |> Helpers.give_item(@bowl_item)
        else
          Helpers.broadcast_vision(conn, room_id, @empty_vision)
        end
    end
  end

  defp carries?(inventory, item_id) do
    Enum.any?(List.wrap(inventory), fn instance ->
      Map.get(instance, :item_id) == item_id
    end)
  end

  defp bowl_in_room?(room_id) do
    case Room.snapshot(room_id) do
      %{items: items} when is_list(items) ->
        Enum.any?(items, fn instance -> Map.get(instance, :item_id) == @bowl_item end)

      _ ->
        false
    end
  rescue
    _ -> false
  end
end
