defmodule Kantele.World.RoomActions.Tulong.Road1.Leave do
  @moduledoc """
  `d/tulong/yitian/road1.c` 的 `do_leave()`（万安寺脱身通道）。

  LPC 原文：

      int do_leave()
      {
              object me = this_player();
              if (me->query_temp("want_leave"))
              {
                      tell_object(me, HIR "你决定离开万安寺。\n" NOR);
                      me->move("/d/heimuya/road3");
              }
              return 1;
      }

  `want_leave = 1` 由 `Kantele.World.RoomActions.Tulong.Init.on_enter/2`
  在进屋时置位（对应 `road1.c::init`）；无该标记时按 LPC 静默（仍返回 1）。
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActions.Helpers

  @self_room "tulong:road1"
  @target_room "heimuya:road3"
  @want_leave "want_leave"
  @text "你决定离开万安寺。\n"

  @impl true
  def run(conn, %{room_id: @self_room}) do
    char = Helpers.current(conn)

    if truthy?(PlayerMeta.get_temp(char.meta, @want_leave)) do
      conn
      |> Helpers.render_to_player(@text)
      |> Helpers.move_to(@target_room)
    else
      conn
    end
  end

  def run(conn, _params), do: conn

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
