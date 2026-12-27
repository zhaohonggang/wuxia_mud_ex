defmodule Kantele.World.RoomActions.Shenfeng.Feicui1.Jump do
  @moduledoc """
  `d/shenfeng/feicui1.c` 的 `do_jump`（`add_action("do_jump", "jump")` / `"tiao"`）。

  `jump|tiao pool`：两段 vision 后跳进 `shenfeng:feicui2`，若身上穿着衣服
  （`query_temp("armor/cloth")`）则按 `cloth->washed(120 + random(120))` 打湿并
  私发「你身上的<衣名>全湿透了。」。LPC 原文：

      if (! arg || arg == "") return 0;
      if (arg == "pool") {
          message_vision("\\n$N望着翡翠池，再也禁不住诱惑，扑通一声跳进了水中。\\n\\n", me);
          me->move(__DIR__"feicui2");
          message_vision("\\n$N扑通一声跳进了翡翠池中。\\n\\n", me);
          if (cloth && cloth->washed(120 + random(120)))
              tell_object(me, "你身上的" + cloth->name() + "全湿透了。\\n");
          return 1;
      }

  空参数或 `arg != "pool"` → LPC 隐含 `return 0` → `:not_handled`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shenfeng.Feicui1.ClothWet

  @dest_room "shenfeng:feicui2"
  @leave_vision "\n$N望着翡翠池，再也禁不住诱惑，扑通一声跳进了水中。\n\n"
  @arrive_vision "\n$N扑通一声跳进了翡翠池中。\n\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg || "") != "pool" do
      :not_handled
    else
      conn
      |> Helpers.broadcast_vision(room_id, @leave_vision)
      |> Helpers.move_to(@dest_room)
      |> Helpers.broadcast_vision(@dest_room, @arrive_vision)
      |> wet_cloth()
    end
  end

  defp wet_cloth(conn) do
    roll = Map.get(conn.private || %{}, :feicui1_wet_roll)
    {conn, text} = ClothWet.wash(conn, roll)

    if is_binary(text), do: Helpers.render_to_player(conn, text), else: conn
  end
end
