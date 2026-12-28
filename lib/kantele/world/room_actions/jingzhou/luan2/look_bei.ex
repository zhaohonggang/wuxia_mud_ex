defmodule Kantele.World.RoomActions.Jingzhou.Luan2.LookBei do
  @moduledoc """
  荆州乱葬岗（`d/jingzhou/luan2.c`）的 `look_bei`（`add_action("look","look_bei")`）。

  `look bei`：显示凌霜华之墓的 ASCII 艺术碑文。
  其它 look 参数 → `:not_handled` 放行全局 look（item_desc 的 bei 条目会处理）。

  LPC 原文：

      int look_bei(string arg) {
          if (arg != "bei") return 0;
          write("###################     ##               ##     ##           爱  ##     ##           女  ##     ##               ##     ##       凌      ##     ##       霜      ##     ##       华      ##     ##               ##     ##       之      ##     ##       墓      ##     ##               ##     ##   凌          ##     ##   退          ##     ##   思          ##     ##   立          ##     ##               ##     ###################\\n");
          return 1;
      }
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @bei_ascii ~s"""
  ###################     ##               ##     ##           爱  ##     ##           女  ##     ##               ##     ##       凌      ##     ##       霜      ##     ##       华      ##     ##               ##     ##       之      ##     ##       墓      ##     ##               ##     ##   凌          ##     ##   退          ##     ##   思          ##     ##   立          ##     ##               ##     ###################
  """

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    cond do
      arg == "bei" ->
        conn
        |> Helpers.render_to_player(@bei_ascii)
        |> Helpers.broadcast_vision(conn, room_id, "$N凝视墓碑，读出碑上文字。\n", exclude_actor: true)

      true ->
        :not_handled
    end
  end

  def run(conn, _params), do: conn
end
