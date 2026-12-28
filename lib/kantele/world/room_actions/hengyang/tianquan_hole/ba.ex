defmodule Kantele.World.RoomActions.Hengyang.TianquanHole.Ba do
  @moduledoc """
  天泉洞（`d/hengyang/tianquan-hole.c`）的 `do_ba`（`add_action("do_ba","ba")`）。

  `ba jian` / `ba mu jian` / `ba 木剑`：需 `neili >= 5000`，成功拔出木剑
  并发 `hengyang:mujian`；否则「木剑却纹丝不动」。

  LPC 原文见 `d/hengyang/tianquan-hole.c:185-206`。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @mujian "hengyang:mujian"
  @fail_vision "$N用力想要将木剑从石壁中拔出来，但是木剑却纹丝不动。\n"
  @ok_vision "唰~！的一声，$N已将木剑从石壁中拔了出来。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    cond do
      arg not in ["jian", "mu jian", "木剑"] ->
        Helpers.render_to_player(conn, "你要拔什么？\n")

      (Helpers.current(conn).meta.vitals.neili || 0) < 5000 ->
        Helpers.broadcast_vision(conn, room_id, @fail_vision)

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, @ok_vision)
        |> Helpers.give_item(@mujian)
    end
  end

  def run(conn, _params), do: conn
end
