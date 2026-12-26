defmodule Kantele.World.RoomActions.Gumu.Hanshuitan.Qian do
  @moduledoc """
  古墓寒水潭 `d/gumu/hanshuitan.c` 的 `do_qian`（`add_action("do_qian", "qian")`）。

  LPC 原文：

      if (! arg || arg != "tan" )
              return notify_fail("你要往哪里潜水？\\n");
      message_sort(HIG "$N纵身一跃，跳入水摊之中，许多游鱼从"
                   "你身边游过，你伸手一捞，却抓了空。突然$N "
                   HIG "眼前一亮，一股暗流扑面而来，将$N" HIG
                   "冲入一个所在。\\n" NOR, this_player());
      me->move(__DIR__"mishi1");
      return 1;

  `message_sort` 与 `message_vision` 同义（仅多一道 `sort_string` 折行），
  故此处按房间广播处理；`move_to/2` 的房间描述在广播之后按引擎 flush 顺序呈现。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @wrong "你要往哪里潜水？\n"
  @vision "$N纵身一跃，跳入水摊之中，许多游鱼从你身边游过，你伸手一捞，却抓了空。突然$N 眼前一亮，一股暗流扑面而来，将$N冲入一个所在。\n"
  @target "gumu:mishi1"

  @impl true
  def run(conn, %{verb: "qian", trailing: arg, room_id: room_id}) do
    if String.trim(arg) == "tan" do
      conn
      |> Helpers.broadcast_vision(room_id, @vision)
      |> Helpers.move_to(@target)
    else
      Helpers.render_to_player(conn, @wrong)
    end
  end

  def run(conn, _params), do: conn
end
