defmodule Kantele.World.RoomActions.Shaolin.Smdian.Open do
  @moduledoc """
  `d/shaolin/smdian.c` 的 `do_open`（`add_action("do_open", "open")`）。

  LPC 原文：

      int do_open(string arg)
      {
          object room;

          if (query("exits/south"))
              return notify_fail("大门已经是开着了。\\n");

          if (!arg || (arg != "gate" && arg != "south"))
              return notify_fail("你要开什么？\\n");

          if(!( room = find_object(__DIR__"guangchang1")) )
              room = load_object(__DIR__"guangchang1");
          if(objectp(room))
          {
              set("exits/south", __DIR__"guangchang1");
              message_vision(HIY "$N" HIY "使劲把大门打了开来。\\n" NOR, this_player());
              room->set("exits/north", __FILE__);
              message("vision", HIY "只听吱地一声，里面有人把大门打开了。\\n" NOR, room);
              remove_call_out("close_gate");
              call_out("close_gate", 10);
          }

          return 1;
      }

  ## 移植要点

  - 双向门：`shaolin:smdian` 的 `south` ↔ `shaolin:guangchang1` 的 `north`，
    10 秒后 `close_gate` 两边一起关。
  - 两处守卫顺序照抄：先判「已经开着」，再判参数（`gate` / `south` 两个别名）。
  - 邻居房那句是 `message("vision", ..., room)`，说给广场上的人听，行动者不在那个
    房间，没有 `VisionView` 可渲染，所以用 `Room.tell_room/2` 发纯文本。
  - `close_gate` **没有** `if (query("exits/south"))` 守卫 → `only_if_open` 保持
    默认 `false`。
  - 本房还有 `look_gate`（`item_desc.gate` 的闭包），属 look 子系统，不在本批。
  - `open` 是全局命令；本房 UCL 没有 `doors` 配置，遮蔽不损失既有功能。
  - 本模块已改为委托 `Kantele.World.RoomActions.OpenAction.run/2`，配置下沉至
    `shaolin.ucl` 房间块的 `action_config.open`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.OpenAction

  @impl true
  def run(conn, params), do: OpenAction.run(conn, params)
end
