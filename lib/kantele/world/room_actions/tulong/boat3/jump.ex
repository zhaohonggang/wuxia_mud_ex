defmodule Kantele.World.RoomActions.Tulong.Boat3.Jump do
  @moduledoc """
  `d/tulong/tulong/boat3.c` 的 `do_jump`（`add_action("do_jump", "jump")`）。

  LPC 原文：

      int do_jump(string arg)
      {
              object me = this_player();
              if (!arg || arg=="") return notify_fail("你要往哪里跳？\n");
              if (arg=="deck")
              {
                      if (me->is_busy()) return notify_fail("你的动作还没有完成，不能移动。\n");
                      message("vision", me->name() + "轻轻一跃，从大船的甲板上跳了下来。\n",
                              environment(me), ({me}));
                      me->move("/d/tulong/tulong/shatan");
                      message("vision", me->name() + "跳下了船，从远处的海边走了过来。\n",
                              environment(me), ({me}));
                      return 1;
              }
      }

  甲板 `deck` 上跳下到 `tulong:shatan`：先在船上广播（排除行动者），瞬移后
  在沙滩广播（排除行动者）；忙时拒绝。其它参数 `return 0` 放行全局命令。
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.World.RoomActions.Helpers

  @self_room "tulong:boat3"
  @target_room "tulong:shatan"
  @leave_vision "轻轻一跃，从大船的甲板上跳了下来。\n"
  @arrive_vision "跳下了船，从远处的海边走了过来。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    cond do
      arg == "" ->
        Helpers.render_to_player(conn, "你要往哪里跳？\n")

      arg != "deck" ->
        :not_handled

      true ->
        char = Helpers.current(conn)

        if Combat.busy?(char.meta.combat) do
          Helpers.render_to_player(conn, "你的动作还没有完成，不能移动。\n")
        else
          conn
          |> Helpers.broadcast_except(room_id, "#{char.name}#{@leave_vision}")
          |> Helpers.move_to(@target_room)
          |> Helpers.broadcast_except(@target_room, "#{char.name}#{@arrive_vision}")
        end
    end
  end
end
