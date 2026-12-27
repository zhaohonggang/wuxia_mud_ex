defmodule Kantele.World.ItemActions.TaohuaBagua do
  @moduledoc """
  桃花岛铁八卦 `d/taohua/obj/bagua.c::do_break`（`add_action("do_break", "break"/"pozhen")`）：

  严格按 LPC 判定顺序：

  1. busy / `pending/exercising` / `exit_blocked` →「你现在正忙着呢。\n」
  2. `qimen-wuxing < 1` →「你把铁八卦翻来覆去摆弄了半天，却不知如何下手。\n」
  3. `< 80` →「你对奇门五行的研究不够，尚且无法破阵。\n」
  4. 房间无 `th_buzhen` →「这里并没有被布下奇门阵法。\n」
  5. 布阵者不在线或不在本房 → 直接清阵 + 紫雾散去
  6. 非布阵者：`max_jingli < 500` / `jingli < 300` / `jing < 200` 三道门
  7. 非布阵者且 `skill < th_pozhen * 3 / 4` → 呕血 + `receive_wound("jing", 100)` + busy 3
  8. 布阵者本人 → 袍袖一拂 + busy 2；其余 → 凝思破阵 + `jing -100` + `jingli -150` + busy 3
  9. 清阵恢复原描述/出口/消耗

  阵法状态与清阵逻辑见 `Kantele.World.RoomActions.Taohua.Formation`。
  """

  use Kantele.World.ItemAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Taohua.Formation

  @skill "qimen-wuxing"
  @owner_vision "只见$N袍袖一拂，紫雾顿时朝四面散去，周围景致又恢复如初。\n"
  @weak_vision "$N坐在地上冥思苦想，突然脸色大变，呕出一口鲜血。\n"
  @break_vision "\n$N凝思片刻，须臾已将阵法的种种生克变化全盘了然于胸，不禁仰天一声长笑，袍袖一拂，掠入阵中。只见$N掌劈脚挑，直激得沙石四起，不一刻阵中之阴霾戾气四处飞散，消逝得无影无踪。\n\n"

  @impl true
  def run(conn, %{verb: verb, room_id: room_id})
      when verb in ["break", "pozhen"] and is_binary(room_id) do
    character = current(conn)
    snapshot = Room.snapshot(room_id)
    skill = Formation.stats_skill(character, @skill)
    owner_id = Room.get_state_by_id(room_id, "th_zhen_owner")

    case Formation.break_guard(character, snapshot, skill, owner_id) do
      {:error, msg} ->
        Helpers.render_to_player(conn, msg)

      :owner_gone ->
        Formation.clear_with_notice(room_id)
        conn

      {:weak_break, _} ->
        conn
        |> Helpers.broadcast_vision(room_id, @weak_vision)
        |> Formation.update_vitals(jing_delta: -100, busy: 3)

      :ok ->
        conn =
          if owner_id == character.id do
            conn
            |> Helpers.broadcast_vision(room_id, @owner_vision)
            |> Formation.update_vitals(busy: 2)
          else
            conn
            |> Helpers.broadcast_vision(room_id, @break_vision)
            |> Formation.update_vitals(jing_delta: -100, jingli_delta: -150, busy: 3)
          end

        Formation.remove_effect(room_id)
        conn
    end
  end

  def run(conn, _params), do: conn

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
