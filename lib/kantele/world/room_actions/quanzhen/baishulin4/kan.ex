defmodule Kantele.World.RoomActions.Quanzhen.Baishulin4.Kan do
  @moduledoc """
  全真柏树林（`d/quanzhen/baishulin4.c`）的 `do_kan`（`add_action("do_kan","kan")`）。

  LPC 原文：

      if (! arg || arg != "frutex") return notify_fail("你要砍什么？\\n");
      if (!objectp(weapon = me->query_temp("weapon")))
          return notify_fail("不用家伙恐怕不行吧！\\n");
      if (query("count") > 0) {
          message_sort("...竟然是一块成型的茯苓。\\n", me);
          add("count", -1);
          ob = new(__DIR__"obj/fuling");
          ob->move(me, 1);
      } else
          message_sort("...可下面却什么都没有，将$N累得够呛。\\n", me);
      return 1;

  `query("count")`/`add("count", -1)` 对应房间初始 state `"count" = 1`；
  `me->query_temp("weapon")` 对应 `meta.combat.equipped[:weapon]`。
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @what "你要砍什么？\n"
  @no_weapon "不用家伙恐怕不行吧！\n"

  @found_vision "\n{npc}拔出兵刃，走到灌木丛跟前一阵乱砍，把面前一些耸立的灌木砍倒以后，" <>
                  "{npc}发觉下面生长着一棵什么小草，于是顺手拔了起来，没想到下面连着好大一块根茎，" <>
                  "竟然是一块成型的茯苓。\n"
  @empty_vision "\n{npc}拔出兵刃，走到灌木丛跟前一阵乱砍，把面前一些耸立的灌木砍倒，" <>
                  "可下面却什么都没有，将{npc}累得够呛。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    character = Helpers.current(conn)

    cond do
      arg != "frutex" ->
        Helpers.render_to_player(conn, @what)

      Combat.weapon(character.meta.combat) == nil ->
        Helpers.render_to_player(conn, @no_weapon)

      true ->
        count = Room.get_state_by_id(room_id, "count") || 0

        if is_integer(count) and count > 0 do
          Room.put_state_by_id(room_id, "count", count - 1)

          conn
          |> Helpers.broadcast_vision(room_id, @found_vision)
          |> Helpers.give_item("quanzhen:fuling")
        else
          Helpers.broadcast_vision(conn, room_id, @empty_vision)
        end
    end
  end
end
