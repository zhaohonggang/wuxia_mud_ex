defmodule Kantele.World.RoomActions.Hengyang.TianquanHole.He do
  @moduledoc """
  天泉洞（`d/hengyang/tianquan-hole.c`）的 `do_he`（`add_action("do_he","he")`）。

  `he quanshui`：非忙/非战斗、未喝过（`D_TIANQUAN`），加 `water` 200，
  置 `D_TIANQUAN = 1`，提示泉水甘甜。参数不符 / 已喝过均拒绝。

  LPC 原文见 `d/hengyang/tianquan-hole.c:77-96`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @flag "D_TIANQUAN"
  @text "你俯下身喝了一口泉水，只觉得泉水甘甜无比，平生从未尝过。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: _room_id}) do
    c = Helpers.current(conn)
    combat = c.meta.combat || %Combat{}
    vitals = c.meta.vitals || Vitals.new()

    cond do
      String.trim(arg || "") != "quanshui" ->
        Helpers.render_to_player(conn, "你想喝什么？\n")

      Combat.busy?(combat) or Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, "你现在正忙着呢。\n")

      Helpers.flag?(c, @flag) ->
        Helpers.render_to_player(conn, "你已经喝过天泉水了。\n")

      true ->
        vitals2 = %{vitals | water: (vitals.water || 0) + 200}
        c = %{c | meta: %{c.meta | vitals: vitals2, env: Map.put(c.meta.env || %{}, @flag, 1)}}

        conn
        |> Helpers.render_to_player(@text)
        |> put_character(c)
    end
  end

  def run(conn, _params), do: conn
end
