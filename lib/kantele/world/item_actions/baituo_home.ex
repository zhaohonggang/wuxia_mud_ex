defmodule Kantele.World.ItemActions.BaituoHome do
  @moduledoc """
  引路神蛇 `do_home`（`d/baituo/obj/shenshe.c::init` 中 `add_action("do_home", "home")`）。

  LPC 原文：

      int do_home()
      {
          object me = this_player();
          object env = environment(me);
          if (env->short() != "大沙漠")
              return notify_fail("使用引路神蛇必须在西域沙漠。\\n");
          if (me->query("family/family_name") != "欧阳世家")
              return notify_fail("你挠挠脑袋，不知道怎么使用「引路神蛇」。\\n");
          message_vision("$N从怀中掏出「引路神蛇」，口里不知念了些什么，\\n"
                         "就见「引路神蛇」吐吐芯子，摇头摆尾地把$N往白驼山带去~~~~~~\\n", me);
          me->move("/d/baituo/damen");
          return 1;
      }
  """

  use Kantele.World.ItemAction

  alias Kantele.Character.Family
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @desert "大沙漠"
  @dest "baituo:damen"
  @desert_deny "使用引路神蛇必须在西域沙漠。\n"
  @family_deny "你挠挠脑袋，不知道怎么使用「引路神蛇」。\n"
  @vision "$N从怀中掏出「引路神蛇」，口里不知念了些什么，\n就见「引路神蛇」吐吐芯子，摇头摆尾地把$N往白驼山带去~~~~~~\n"

  @impl true
  def run(conn, %{handler: "do_home_shenshe"}) do
    character = Helpers.current(conn)
    room_short = Room.snapshot(character.room_id).attrs["short"]

    cond do
      room_short != @desert ->
        Helpers.render_to_player(conn, @desert_deny)

      family_name(character) != "欧阳世家" ->
        Helpers.render_to_player(conn, @family_deny)

      true ->
        conn
        |> Helpers.broadcast_vision(character.room_id, @vision)
        |> Helpers.move_to(@dest)
    end
  end

  def run(_conn, _params), do: :not_handled

  defp family_name(%{meta: %{family: family}}) when is_map(family), do: Family.name(family)
  defp family_name(_), do: nil
end
