defmodule Kantele.World.RoomActions.Room.Sit do
  @moduledoc """
  私人宅院藤椅 `d/room/caihong/houyuan.c` 与 `d/room/panlong/huayuan.c` 的 `do_sit`。

  两房 LPC 实现逐字一致：

      void init() { add_action("do_sit", "sit"); this_player()->delete_temp("has_sit"); }
      int do_sit(string arg) {
          if (me->query_temp("has_sit")) {
              message_vision("$N坐在那里摇啊摇，好不惬意。\\n", me); return 1;
          }
          message_vision("$N找了的地方作了下来，看上去轻松多了。\\n", me);
          me->set_temp("has_sit", 1); return 1;
      }
      int valid_leave(object me, string dir) {
          if (me->query_temp("has_sit")) {
              message_vision("$N掸掸尘土，站了起来。\\n", me);
              me->delete_temp("has_sit");
          }
          return ::valid_leave(me, dir);
      }

  离开时的 `has_sit` 清除 /「掸掸尘土，站了起来」由 `RoomLeaveHandlers` 与
  `MoveEvent` 统一处理（对应 `valid_leave` 的副作用）。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.RoomActions.Helpers

  @again "$N坐在那里摇啊摇，好不惬意。\n"
  @sit_down "$N找了的地方作了下来，看上去轻松多了。\n"

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = current(conn)
    temp = Map.get(character.meta, :temp) || %{}

    if Map.get(temp, "has_sit") do
      Helpers.broadcast_vision(conn, room_id, @again)
    else
      character = %{character | meta: PlayerMeta.put_temp(character.meta, "has_sit", 1)}
      Records.save(character)

      conn
      |> Helpers.broadcast_vision(room_id, @sit_down)
      |> put_character(character)
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
