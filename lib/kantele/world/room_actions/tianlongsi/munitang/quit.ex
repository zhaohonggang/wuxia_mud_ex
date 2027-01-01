defmodule Kantele.World.RoomActions.Tianlongsi.Munitang.Quit do
  @moduledoc """
  天龙寺牟尼堂（`d/tianlongsi/munitang.c`）的 `do_quit`（`add_action("do_quit", "quit")`）。

  LPC 原文：

      int do_quit()
      {
              object me;
              me = this_player();
              if (! mapp(query("exits"))) {
                      write("现在没有出路，你无法离开。\\n");
                      return 1;
              }
              return 0;
      }

  枯荣与五本在牟尼堂比武时 `close_exit()` 会 `delete("exits")` 封死整间房，
  此时玩家 `quit` 被本房拒绝（不能靠退出绕过闭门比武）；出口恢复后
  返回 `:not_handled` 放行全局 `quit`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "tianlongsi:munitang"
  @msg_no_exit "现在没有出路，你无法离开。\n"

  @impl true
  def run(conn, %{verb: "quit", room_id: @room_id}) do
    if exits_open?(conn) do
      :not_handled
    else
      Common.render(conn, @msg_no_exit)
    end
  end

  def run(_conn, _params), do: :not_handled

  # 与 LPC `mapp(query("exits"))` 对齐：出口表非空即放行。
  # 单测可注入 conn.private.room 走快速路径；生产读房间进程 state.data。
  # 无房间进程时视为静态出口仍在（放行），避免误锁玩家。
  def exits_open?(%{private: %{room: room}}) when is_map(room) do
    non_empty?(Map.get(room, :exits) || Map.get(room, "exits"))
  end

  def exits_open?(_conn) do
    case :global.whereis_name({Kalevala.World.Room, @room_id}) do
      pid when is_pid(pid) ->
        state = :sys.get_state(pid)
        non_empty?(Map.get(state.data || %{}, :exits))

      _ ->
        true
    end
  end

  defp non_empty?(exits) when is_map(exits), do: map_size(exits) > 0
  defp non_empty?(exits) when is_list(exits), do: exits != []
  defp non_empty?(_), do: false
end
