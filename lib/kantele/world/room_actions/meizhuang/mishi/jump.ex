defmodule Kantele.World.RoomActions.Meizhuang.Mishi.Jump do
  @moduledoc """
  `d/meizhuang/mishi.c` 的 `do_jump`（`add_action("do_jump", "jump")`）。

  LPC 原文：

      int do_jump(string arg)
      {
          object me;
          me = this_player();

          if( !arg || arg=="" )
              return 0;
          if( arg=="shu jia")
          {
              if (me->query_temp("marks/跳1") ) {
                  if (me->query_skill("dodge",1)<100)
                      write("你试图跳上书架的顶端，但老是跳不上去。\\n");
                  else {
                      write("你纵身跃上了书架顶端。\\n");
                      message("vision", me->name() + "一纵身跃上了书架顶端。\\n",
                              environment(me), ({me}) );
                      me->move(__DIR__"dingduan");
                      message("vision", me->name() + "从下面跃了上来。\\n",
                              environment(me), ({me}) );
                  }
                  return 1;
              }
          }
      }

  ## 移植要点

  - `marks/跳1` 由同区 `obj/tizi.c::do_climb` 置位；`mishi.c::valid_leave` 任意方向
    离开都清此标记，由 `RoomLeaveHandlers` 承担。
  - 两条 `message("vision", me->name() + ..., environment(me), ({me}))` 都排除
    行动者本人，且第二条发生在 `me->move` 之后：故分别向旧房/新房广播已插好
    玩家姓名的文本，并给本人 `write` 一句「你纵身跃上了书架顶端。」。
  - 空参数或非 `shu jia` → LPC 隐含 `return 0` → `:not_handled`。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  @temp_key "marks/跳1"
  @dest_room "meizhuang:dingduan"
  @too_low "你试图跳上书架的顶端，但老是跳不上去。\n"
  @self_jump "你纵身跃上了书架顶端。\n"
  @leave_vision "一纵身跃上了书架顶端。\n"
  @arrive_vision "从下面跃了上来。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg) == "shu jia" and climbed?(conn) do
      character = current(conn)
      dodge = Stats.skill(Map.get(character.meta, :stats) || %{}, "dodge")

      if dodge < 100 do
        Helpers.render_to_player(conn, @too_low)
      else
        conn
        |> Helpers.render_to_player(@self_jump)
        |> Helpers.broadcast_vision(room_id, "#{character.name}#{@leave_vision}",
          exclude_actor: true
        )
        |> Helpers.move_to(@dest_room)
        |> Helpers.broadcast_vision(@dest_room, "#{character.name}#{@arrive_vision}",
          exclude_actor: true
        )
      end
    else
      :not_handled
    end
  end

  defp climbed?(conn) do
    case PlayerMeta.get_temp(current(conn).meta, @temp_key) do
      nil -> false
      false -> false
      0 -> false
      _ -> true
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
