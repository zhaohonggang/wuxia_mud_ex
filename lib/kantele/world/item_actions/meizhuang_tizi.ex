defmodule Kantele.World.ItemActions.MeizhuangTizi do
  @moduledoc """
  `d/meizhuang/obj/tizi.c::do_climb`（`add_action("do_climb", "climb")`）。

  LPC 原文：

      int do_climb(string arg)
      {
              object me = this_player();
              if (!id(arg))
                      return notify_fail("你要往哪儿爬？\\n");
              if (this_player()->query_temp("marks/跳1") ) {
                      write("你怎么爬个没完没了？\\n");
                      return 1;
              }
              else {
                     message("vision",this_player()->name() + "爬上梯子。\\n",
                              environment(me), ({me}) );
                     write("你爬上梯子。\\n");
                      this_player()->set_temp("marks/跳1", 1);
              return 1;
              }
      }

  ## 移植要点

  - `marks/跳1` 是 `mishi.c::do_jump shu jia` 与 `neitang`→`mishi` 密室链的
    前置门槛；`mishi.c::valid_leave` 任意方向离开密室时清标记
    （`RoomLeaveHandlers`）。
  - `message("vision", name + "爬上梯子。", environment(me), ({me}))` 排除行动者
    本人，故房间广播用插好姓名的文本 + `exclude_actor: true`，本人用 `write`。
  """
  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers

  @temp_key "marks/跳1"
  @ask_where "你要往哪儿爬？\n"
  @again "你怎么爬个没完没了？\n"
  @self_climb "你爬上梯子。\n"
  @others_climb "爬上梯子。\n"

  @impl true
  def run(conn, %{verb: "climb", trailing: arg, room_id: room_id, item: item}) do
    cond do
      not is_binary(arg) or String.trim(arg) == "" or not Item.matches?(item, arg) ->
        Helpers.render_to_player(conn, @ask_where)

      PlayerMeta.get_temp(current(conn).meta, @temp_key) ->
        Helpers.render_to_player(conn, @again)

      true ->
        character = current(conn)

        conn
        |> Helpers.broadcast_vision(
          room_id,
          "#{character.name}#{@others_climb}",
          exclude_actor: true
        )
        |> Helpers.render_to_player(@self_climb)
        |> mark_climbed()
    end
  end

  def run(conn, _params), do: conn

  defp mark_climbed(conn) do
    character = current(conn)
    meta = PlayerMeta.put_temp(character.meta, @temp_key, 1)
    character = %{character | meta: meta}
    Records.save(character)
    put_character(conn, character)
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
