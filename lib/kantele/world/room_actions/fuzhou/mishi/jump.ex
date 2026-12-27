defmodule Kantele.World.RoomActions.Fuzhou.Mishi.Jump do
  @moduledoc """
  `d/fuzhou/mishi.c` 的 `do_jump`（`add_action("do_jump", "jump")`）。

  LPC 原文要点：

      if ( !arg || arg != "liang" ) return(0);
      if ( me->query_temp("marks/辟2") ) {
          if ( me->query_dex() < 40 )
              write("你试图跳上房梁，无奈身法不够敏捷，只好做罢。\\n");
          else {
              foreach (ob in deep_inventory(me)) if (ob->is_character()) { ... }
              message("vision", HIY "只见" + me->name() + HIY "一纵身跃上了房梁。\\n" NOR,
                      environment(me), me);
              set("move", 1);
              write(HIY "\\n你纵身轻轻一跃，跳上了房梁。\\n\\n" NOR);
              me->move(__DIR__"liang");
              message("vision", HIY "只见" + me->name() + HIY "从下面的柴房跃了上来。\\n" NOR,
                      environment(me), me);
          }
          return(1);
      }
      write("什么？\\n");
      return(1);

  ## 移植要点

  - `marks/辟2` 由 `item_desc_handlers/player_temp_branch.ex` 在 `look liang` 时置位；
    `mishi.c::valid_leave` 任意方向离开清 `marks/辟1`/`marks/辟2`（`RoomLeaveHandlers`）。
  - `set("move", 1)` 写入房间运行期 state（字符串键 `"move"`），供 `look liang`
    的 `PlayerTempBranch` 用 `room_key = "move"` 判定「崭新刮痕」文本。
  - `deep_inventory(me)` 中被背/被骑的角色，在 ex 中通过 `conn.private[:fuzhou_mishi_carried]`
    注入（每项 `%{name: ...}`）；骑乘者另看 `meta.temp["is_riding"]` 并清该标记。
  - 两条 `message("vision", ...)` 均排除行动者本人，第二条发生在 `move` 之后。
  - 非 `liang` 参数对应 LPC `return(0)` → `:not_handled`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{PlayerMeta, Records, Stats}
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @temp_key "marks/辟2"
  @dest_room "fuzhou:liang"
  @dex_min 40
  @too_low "你试图跳上房梁，无奈身法不够敏捷，只好做罢。\n"
  @what "什么？\n"
  @self_jump "\n你纵身轻轻一跃，跳上了房梁。\n\n"
  @leave_vision "只见{npc}一纵身跃上了房梁。\n"
  @arrive_vision "只见{npc}从下面的柴房跃了上来。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    cond do
      String.trim(arg) != "liang" ->
        :not_handled

      !temp_set?(conn, @temp_key) ->
        Helpers.render_to_player(conn, @what)

      dex_below_min?(conn) ->
        Helpers.render_to_player(conn, @too_low)

      true ->
        character = current(conn)
        name = character.name || "你"

        conn =
          Enum.reduce(carried_characters(conn), conn, fn carried, acc ->
            drop_carried(acc, character, carried)
          end)

        conn =
          if Map.get(conn.private || %{}, :fuzhou_mishi_move) == :skip do
            conn
          else
            Room.put_state_by_id(room_id, "move", 1)
            conn
          end

        conn
        |> Helpers.broadcast_vision(room_id, String.replace(@leave_vision, "{npc}", name),
          exclude_actor: true
        )
        |> write_exact(@self_jump)
        |> Helpers.move_to(@dest_room)
        |> Helpers.broadcast_vision(@dest_room, String.replace(@arrive_vision, "{npc}", name),
          exclude_actor: true
        )
    end
  end

  defp drop_carried(conn, character, %{name: carried_name}) do
    current_char = current(conn)
    riding_name = PlayerMeta.get_temp(current_char.meta, "is_riding")

    if riding_name == carried_name do
      character = %{
        current_char
        | meta: PlayerMeta.delete_temp(current_char.meta, "is_riding")
      }

      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(character.room_id, "#{character.name}从#{carried_name}上飞身跳下。\n",
        exclude_actor: true
      )
    else
      Helpers.broadcast_vision(
        conn,
        character.room_id,
        "\n{npc}将#{carried_name}从背上放了下来，躺在地上。\n\n",
        exclude_actor: true
      )
    end
  end

  # LPC write 原文末尾自带 \n\n，无需 Conn.Text 再补换行。
  defp write_exact(conn, text) do
    entry = %Kalevala.Character.Conn.Text{data: text, newline: false}
    Map.put(conn, :output, conn.output ++ [entry])
  end

  defp dex_below_min?(conn) do
    character = current(conn)
    stats = Map.get(character.meta, :stats) || %{}
    Stats.dex(stats) < @dex_min
  end

  defp temp_set?(conn, key) do
    case PlayerMeta.get_temp(current(conn).meta, key) do
      nil -> false
      false -> false
      0 -> false
      _ -> true
    end
  end

  defp carried_characters(conn) do
    case Map.get(conn.private || %{}, :fuzhou_mishi_carried) do
      list when is_list(list) -> list
      _ -> []
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
