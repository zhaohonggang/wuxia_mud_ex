defmodule Kantele.World.RoomActions.Shenfeng.Feicui2.Zuan do
  @moduledoc """
  `d/shenfeng/feicui2.c` 的 `do_zuan`（`add_action("do_zuan", "zuan")`）。

  `zuan hole`：旧房广播（排除行动者）→ 私发暗流文案 → 移到 `shenfeng:lake3` →
  新房广播暗流抛出现象。LPC 原文：

      if (! arg || arg != "hole") return notify_fail("你要钻什么？\\n");
      message("vision", "只见" + me->name() + "紧闭呼吸，一个猛子朝池底的洞钻去。\\n",
              environment(me), ({me}));
      write("\\n你朝池底的洞钻去，哪知突然一道暗流冲来，把你扯入旋涡中。\\n\\n");
      me->move(__DIR__"lake3");
      message_vision("\\n$N被暗流从瀑布里抛了出来。\\n\\n", me);
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @dest_room "shenfeng:lake3"
  @what "你要钻什么？\n"
  @leave_vision "只见"
  @leave_tail "紧闭呼吸，一个猛子朝池底的洞钻去。\n"
  @self_text "\n你朝池底的洞钻去，哪知突然一道暗流冲来，把你扯入旋涡中。\n\n"
  @arrive_vision "\n$N被暗流从瀑布里抛了出来。\n\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg || "") != "hole" do
      Helpers.render_to_player(conn, @what)
    else
      name = current(conn).name

      conn
      |> Helpers.broadcast_vision(
        room_id,
        @leave_vision <> name <> @leave_tail,
        exclude_actor: true
      )
      |> Helpers.render_to_player(@self_text)
      |> Helpers.move_to(@dest_room)
      |> Helpers.broadcast_vision(@dest_room, @arrive_vision)
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
