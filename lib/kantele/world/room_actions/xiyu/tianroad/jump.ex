defmodule Kantele.World.RoomActions.Xiyu.Tianroad.Jump do
  @moduledoc """
  天山山路 `d/xiyu/tianroad3.c` 与 `tianroad4.c` 的 `do_jump("valley")`
  （两个动词 `jump` / `tiao` 共用）：

  ```c
  if (! arg || arg != "valley") return notify_fail("你要往哪跳？\\n");
  message_vision(HIY "\\n$N豫了一下，鼓气勇气，朝着对面的山崖跳了过去。\\n\\n" NOR, me);
  if ((int)me->query_skill("dodge", 1) < 150) {
      me->move(__DIR__"shanjiao");
      me->receive_wound("qi", 300);
      me->unconcious();
      message("vision", HIR "\\n突然听得「砰」的一声，只见一个人从上面"
                        "的山峰上坠了下来，真是壮观。\\n" NOR, environment(me), ({me}));
  } else {
      me->move(__DIR__"tianroad4");   // tianroad3 的对岸；tianroad4 则跳回 tianroad3
      message("vision", HIY "\\n只见" + me->name() + HIY "从对面的山崖"
                        "上跳了过来。\\n" NOR, environment(me), ({me}));
  }
  return 1;
  ```

  失败时 `receive_wound("qi", 300)` 与 `unconcious()` 按 LPC 顺序执行；
  两条 `message("vision", ..., ({me}))` 均排除行动者本人。
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @arg_msg "你要往哪跳？\n"
  @attempt "\n{npc}豫了一下，鼓气勇气，朝着对面的山崖跳了过去。\n\n"
  @fall_vision "\n突然听得「砰」的一声，只见一个人从上面的山峰上坠了下来，真是壮观。\n"
  @land_vision "\n只见"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg || "") != "valley" do
      Helpers.render_to_player(conn, @arg_msg)
    else
      conn = Helpers.broadcast_vision(conn, room_id, @attempt)
      {success_dest, fail_dest} = destinations(room_id)

      if dodge_skill(Helpers.current(conn)) < 150 do
        conn
        |> Helpers.move_to(fail_dest)
        |> Break.wound_qi(300)
        |> Break.unconcious()
        |> Helpers.broadcast_except(fail_dest, @fall_vision)
      else
        name = Helpers.current(conn).name

        conn
        |> Helpers.move_to(success_dest)
        |> Helpers.broadcast_except(success_dest, @land_vision <> name <> "从对面的山崖上跳了过来。\n")
      end
    end
  end

  defp destinations("xiyu:tianroad4"), do: {"xiyu:tianroad3", "xiyu:shanjiao"}
  defp destinations(_), do: {"xiyu:tianroad4", "xiyu:shanjiao"}

  defp dodge_skill(%{meta: %{stats: stats}}) when is_map(stats), do: Stats.skill(stats, "dodge")
  defp dodge_skill(_), do: 0
end
