defmodule Kantele.World.RoomActions.Hengyang.Xuanya.Climb do
  @moduledoc """
  悬崖边（`d/hengyang/xuanya.c`）的 `do_climb`（`add_action("do_climb", "climb")`）。

  `climb teng`：拉树藤爬上峭壁到 `hengyang:zigai`，广播 + 私聊文案。
  非 `teng` / 忙或战斗拒绝。

  LPC 原文见 `d/hengyang/xuanya.c:73-100`。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.World.RoomActions.Helpers

  @target "hengyang:zigai"
  @vision "\n$N拉着树藤往峭壁上爬去。\n\n"
  @self_msg "\n你终于爬了上来。\n\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    combat = Helpers.current(conn).meta.combat || %Combat{}

    cond do
      String.trim(arg || "") != "teng" ->
        Helpers.render_to_player(conn, "\n你要往哪儿爬。\n\n")

      Combat.busy?(combat) or Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, "\n你正忙着呢。\n\n")

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, @vision)
        |> Helpers.render_to_player(@self_msg)
        |> Helpers.move_to(@target)
    end
  end

  def run(conn, _params), do: conn
end
