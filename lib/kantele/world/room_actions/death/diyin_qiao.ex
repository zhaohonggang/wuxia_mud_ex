defmodule Kantele.World.RoomActions.Death.Diyin.Qiao do
  @moduledoc """
  `d/death/diyin.c` 的 `do_qiao`（`add_action("do_qiao", "qiao")`）。

  玩家敲击血红晶体：
  1. 参数必须为 "jingti" 或 "晶体"，否则 :not_handled
  2. 广播 "$N一跃而起，飞身一掌劈在血红色晶体一侧。\n"
  3. 若 room state not_xuemai=1 或 combat_exp < 1,500,000：提示晶体轻微晃动，无反应
  4. 否则：发放 death:diyin 到角色背包，广播碎片落地，置 not_xuemai=1（24小时后再生）
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @not_xuemai_key "not_xuemai"
  @diyin_item_id "death:diyin"

  @need_arg "你要敲什么？\n"
  @swing_vision "$N一跃而起，飞身一掌劈在血红色晶体一侧。\n"
  @no_effect "可是晶体只是轻微的晃动了一下，再没其它反应。\n"
  @success_vision "只见晶体受震，「喀嚓」一声，一小块晶体碎片落在了地上。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    trimmed = String.trim(arg)

    cond do
      trimmed == "" or not (trimmed in ["jingti", "晶体"]) ->
        :not_handled

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, @swing_vision)
        |> handle_qiao(room_id)
    end
  end

  defp handle_qiao(conn, room_id) do
    character = Helpers.current(conn)
    exp = Map.get(character.meta.stats || %{}, :combat_exp, 0) || 0
    blocked = room_not_xuemai?(room_id) or exp < 1_500_000

    cond do
      blocked ->
        Helpers.render_to_player(conn, @no_effect)

      true ->
        conn
        |> Helpers.give_item(@diyin_item_id)
        |> Helpers.broadcast_vision(room_id, @success_vision)
        |> put_not_xuemai(room_id)
    end
  end

  defp room_not_xuemai?(room_id) do
    case Room.get_state_by_id(room_id, @not_xuemai_key) do
      1 -> true
      _ -> false
    end
  end

  defp put_not_xuemai(conn, room_id) do
    Room.put_state_by_id(room_id, @not_xuemai_key, 1)
    conn
  end
end
