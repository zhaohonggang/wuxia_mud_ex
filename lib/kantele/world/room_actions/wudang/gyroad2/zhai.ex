defmodule Kantele.World.RoomActions.Wudang.Gyroad2.Zhai do
  @moduledoc """
  武当果园（`d/wudang/gyroad2.c`）的 `do_zhai`（`add_action("zhai","do_zhai")`）。

  摘人参果：果树有 `guocount` 计数，每次 1/10 概率摘下一只成熟人参果。
  树上无果则提示已被采摘。对应 LPC：

      if (arg == "guo" || arg == "renshen guo") {
        if (uptime() < 1800) { /* 未成熟 */ return 1; }
        else if (query("guocount") > 0 && random(10) == 1) {
          guo = new(__DIR__"obj/renshenguo"); guo->move(me, 1); add("guocount", -1); return 1;
        } else { set("guocount", 0); /* 已被采摘 */ return 1; }
      }
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.MoveStone
  alias Kantele.World.RoomActions.Helpers

  @self_room "wudang:gyroad2"
  @item_id "wudang:items.renshenguo"

  @msg_not_mature "$N看了看人参果树，发现树上的果子都未成熟，不禁失望地叹了口气。\n"
  @msg_picked "\n$N从人参果树上摘下一个熟透的人参果，不禁大喜过望。\n\n"
  @msg_picked_already "$N看了看人参果树，发现果树的枝叶上有刚被采摘过的痕迹。\n"
  @msg_no_arg "$N看了看人参果树，这是一株冠盖数亩的大树。\n"

  @init_guocount 5

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    cond do
      arg in ["", nil] ->
        Helpers.broadcast_vision(conn, room_id, @msg_no_arg)

      arg in ["guo", "renshen guo"] ->
        do_zhai(conn, room_id)

      true ->
        :ok
    end
  end

  defp do_zhai(conn, room_id) do
    guocount = MoveStone.room_temp(room_id, "guocount", @init_guocount)

    cond do
      guocount <= 0 ->
        MoveStone.put_room_temp(room_id, "guocount", 0)
        Helpers.broadcast_vision(conn, room_id, @msg_picked_already)

      :rand.uniform(10) == 1 ->
        MoveStone.put_room_temp(room_id, "guocount", guocount - 1)
        conn = Helpers.give_item(conn, @item_id)
        Helpers.broadcast_vision(conn, room_id, @msg_picked)

      true ->
        Helpers.broadcast_vision(conn, room_id, @msg_picked_already)
    end
  end
end
