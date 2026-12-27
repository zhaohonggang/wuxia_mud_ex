defmodule Kantele.World.RoomActions.Tiezhang.Hhyuan3.Cross do
  @moduledoc """
  铁掌帮假山（`tiezhang:hhyuan_3`）的 `do_cross`（`d/tiezhang/hhyuan-3.c`）。

  LPC 原文：

      void init()
      {
      //        add_action("do_cross", "cross");
      }

      int do_cross(string arg)
      {
              object me;
              me = this_player();

              if (arg != "瀑布" || arg != "pubu")
                      return notify_fail("你要往哪儿穿？\\n");
              {
                      write(HIY "你纵身一闪，向瀑布里穿去。\\n" NOR);
                      message("vision", HIY + me->name() + HIY "身行一闪突然不见了。\\n" NOR, environment(me), ({me}) );
                      me->move(__DIR__"mishi");
                      message("vision", HIW + me->name() + HIW "全身湿淋淋地从瀑布里穿了进来。\\n" NOR, environment(me), ({me}) );
              }
              return 1;
  }

  ## 与 LPC 的忠实对齐

  - 原版 `init()` 里 `add_action("do_cross", "cross")` 被注释掉，且 `do_cross`
    的参数判断写成 `arg != "瀑布" || arg != "pubu"`（恒真，任何参数都失败），
    因此穿瀑布在 LPC 中实际**恒不可达**：永远返回 `notify_fail("你要往哪儿穿？\\n")`。
    本实现照原版保留该恒失败语义（不擅自「修好」参数判断，也不移除已登记的
    UCL 动词，保证若将来上游修复 `init` 只需改这里）。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @what "你要往哪儿穿？\n"

  @impl true
  def run(conn, _params) do
    Helpers.render_to_player(conn, @what)
  end
end
