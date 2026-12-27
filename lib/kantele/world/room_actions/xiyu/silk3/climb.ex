defmodule Kantele.World.RoomActions.Xiyu.Silk3.Climb do
  @moduledoc """
  丝绸之路 `d/xiyu/silk3.c::do_climb("mount")`：

  ```c
  if (! arg || arg == "") return 0;
  if (arg == "mount") {
      message("vision", HIY + me->name() + HIY "吭吃吭吃向沙山上爬去。\\n" NOR,
              environment(me), ({me}));
      me->move("/d/xiyu/shashan");
      message("vision", HIY + me->name() + HIY "从沙山下爬了上来，粘了一身沙子。\\n",
              environment(me), me);
      return 1;
  }
  ```

  两条广播都显式拼 `me->name()`（包括行动者本人），故这里预先把姓名拼进文案，
  第一条排除行动者，第二条在 `xiyu:shashan` 向所有人广播。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @dest "xiyu:shashan"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    if arg == "mount" do
      name = Helpers.current(conn).name

      conn
      |> Helpers.broadcast_except(room_id, "#{name}吭吃吭吃向沙山上爬去。\n")
      |> Helpers.move_to(@dest)
      |> Helpers.broadcast_vision(@dest, "#{name}从沙山下爬了上来，粘了一身沙子。\n")
    else
      :not_handled
    end
  end
end
