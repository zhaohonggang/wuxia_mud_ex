defmodule Kantele.World.RoomActions.Tiezhang.Shishi.Qian do
  @moduledoc """
  铁掌帮石室（`tiezhang:shishi`）的 `do_qian`（`add_action("do_qian", "qian")`）。

  LPC 原文（`d/tiezhang/shishi.c`）：

      int do_qian(string arg)
      {
              object me, ob;
              me = this_player();

              if ( ! arg || arg != "shouyin")
                      return notify_fail("你要干什么？\\n");

              if ((int)me->query_skill("tie-zhang", 1) < 50 )
              {
                      message_vision(HIY "$N" HIY "将双手嵌在石桌的手印上，结果什么都没有发生。\\n" NOR, me);
                      return 1;
              }

              if( query("mishi_book") == 1 )
              {
                      message_vision(HIR "$N" HIR "将双手嵌在石桌的手印上，只听「轰隆隆」一阵闷响，石桌下豁"
                                     "然有一本书籍。\\n" NOR + HIC "$N" HIC "见状大喜，立忙将其拣了起来。\\n"
                                     NOR, me);
                      add("mishi_book", -1);
                      ob = new(__DIR__"obj/zhangpu");
                      ob->move(me);
              } else
                      return notify_fail(HIR "\\n你将双手嵌在石桌的手印上，只听「轰隆隆」一阵闷响，石桌"
                                         "移开，可是下面什么也没有。\\n" NOR);

              return 1;
      }

  ## 移植要点

  - arg 必须是 `shouyin`，否则 `notify_fail("你要干什么？\\n")`。
  - `tie-zhang < 50`：`message_vision(..., me)` 含行动者（仅这一条，不另加 write）。
  - 成功：`add("mishi_book", -1)`（房间 state 递减，等价删除）→ 给予
    `tiezhang:zhangpu`；`message_vision` 含行动者。
  - 已取过（mishi_book != 1）：`notify_fail` 文案「……石桌移开，可是下面什么也没有。」
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.Stats
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @self_room "tiezhang:shishi"

  @what "你要干什么？\n"
  @low_tiezhang "$N将双手嵌在石桌的手印上，结果什么都没有发生。\n"
  @empty_msg "\n你将双手嵌在石桌的手印上，只听「轰隆隆」一阵闷响，石桌移开，可是下面什么也没有。\n"
  @success_vision "$N将双手嵌在石桌的手印上，只听「轰隆隆」一阵闷响，石桌下豁然有一本书籍。\n" <>
                    "$N见状大喜，立忙将其拣了起来。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    char = Helpers.current(conn)

    cond do
      String.trim(to_string(arg)) != "shouyin" ->
        Helpers.render_to_player(conn, @what)

      Stats.skill(char.meta.stats, "tie-zhang") < 50 ->
        Helpers.broadcast_vision(conn, @self_room, @low_tiezhang)

      true ->
        qian(conn)
    end
  end

  defp qian(conn) do
    if Room.get_state_by_id(@self_room, "mishi_book") == 1 do
      give_book(conn)
    else
      Helpers.render_to_player(conn, @empty_msg)
    end
  end

  defp give_book(conn) do
    # LPC `add("mishi_book", -1)`：房间 state 递减；原值为 1，减后归 0。
    Room.put_state_by_id(@self_room, "mishi_book", 0)

    conn
    |> Helpers.give_item("tiezhang:zhangpu")
    |> Helpers.broadcast_vision(@self_room, @success_vision)
  end
end
