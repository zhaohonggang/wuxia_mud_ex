defmodule Kantele.World.RoomActions.Hengyang.Ontree2.La do
  @moduledoc """
  古树顶（`d/hengyang/ontree2.c`）的 `do_la`（`add_action("do_la", "la")`）。

  `la teng`：拉住树藤，置 `temp["la_teng"] = 1`，供 `tiao hole` 使用。
  参数非 `teng`、正忙/战斗中、已拉住均拒绝。

  LPC 原文见 `d/hengyang/ontree2.c:33-55`。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Trigger

  @mark_key "la_teng"
  @vision "$N双手紧紧拉住树藤，看起来很结实。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    c = Trigger.current(conn)
    combat = c.meta.combat || %Combat{}

    cond do
      String.trim(arg || "") != "teng" ->
        Helpers.render_to_player(conn, "你想干什么？\n")

      Combat.busy?(combat) or Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, "等你忙完了再说。\n")

      Trigger.temp(conn, @mark_key) ->
        Helpers.render_to_player(conn, "你已经拉着了啊？\n")

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, @vision)
        |> Trigger.put_temp(@mark_key, 1)
    end
  end

  def run(conn, _params), do: conn
end
