defmodule Kantele.World.RoomActions.Hangzhou.Loveroom.Broadcast do
  @moduledoc """
  #56 杭州楼外楼「相约轩」`broadcast`（`d/hangzhou/loveroom.c::do_broadcast`）。

  LPC 原文：

      int do_broadcast(string arg)
      {
              string type;
              string mesg;
              object me;

              me = this_player();
              if (query("order_owner") != me->query("id"))
                      return 0;
              type = query("order_type");
              if (type == "party") {
                      mesg = me->name() + "在杭州楼外楼和某人幽会！！！\n";
              message("channel:chat", RED+"【江湖通告】"+mesg+NOR, users() );
              message("channel:chat", GRN+"【江湖通告】"+mesg+NOR, users() );
              message("channel:chat", CYN+"【江湖通告】"+mesg+NOR, users() );
              return 1;}
      }

  仅包租者本人且包租类型为 `party` 时连发三条不同颜色的【江湖通告】；
  未包租 / 非本人 / 非 party 均返回 `:not_handled`（对应 LPC `return 0`，
  让命令继续走全局 `broadcast` 通道）。与 Order/Open/Close 一致，
  全服 `users()` 频道以本房广播近似。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @room "hangzhou:loveroom"
  @msg "【江湖通告】{name}在杭州楼外楼和某人幽会！！！\n"

  @impl true
  def run(%{character: nil}, _params), do: :not_handled

  def run(conn, %{room_id: @room, verb: "do_broadcast"}) do
    character = Helpers.current(conn)
    state = Room.get_state_by_id(@room, "loveroom")

    case state do
      %{owner: owner, type: "party"} when owner == character.id ->
        text = String.replace(@msg, "{name}", character.name)

        Enum.reduce(1..3, conn, fn _i, acc ->
          Helpers.broadcast_vision(acc, @room, text)
        end)

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled
end
