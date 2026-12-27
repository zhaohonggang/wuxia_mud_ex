defmodule Kantele.World.ItemActions.FuzhouTiexiang do
  @moduledoc """
  `d/fuzhou/npc/obj/tiexiang.c::do_climb`（`add_action("do_climb", "climb")`）。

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
                     message("vision",this_player()->name() + "爬上箱子。\\n",
                              environment(me), ({me}) );
                     write("你爬上箱子。\\n");
                      this_player()->set_temp("marks/跳1", 1);
              return 1;
              }
      }

  与 `d/meizhuang/obj/tizi.c` 同形，仅文案为「爬上箱子」；同样置 `marks/跳1`。
  """
  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{PlayerMeta, Records}
  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers

  @temp_key "marks/跳1"
  @ask_where "你要往哪儿爬？\n"
  @again "你怎么爬个没完没了？\n"
  @self_climb "你爬上箱子。\n"
  @others_climb "爬上箱子。\n"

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
