defmodule Kantele.World.ItemActions.TaohuaXiang do
  @moduledoc """
  桃花岛布阵箱 `d/taohua/obj/xiang.c::do_array`（`add_action("do_array", "array"/"buzhen")`）：

  严格按 LPC 判定顺序：

  1. busy / `pending/exercising` / `exit_blocked` →「你现在正忙着呢。\n」
  2. `qimen-wuxing < 1` →「你把布阵箱翻来覆去摆弄了半天，却不知如何下手。\n」
  3. 箱中 `count < 1` →「布阵箱中的对象已经用完了。\n」
  4. `< 120` →「你对奇门五行的研究不够，尚且无法布阵。\n」
  5. 无房间 →「这里无法布阵。\n」
  6. `wiz_level < 3` 且房间 no_fight/sleep_room/skybook/no_sleep_room →「这里不是你嚣张的地方。\n」
  7. `wiz_level < 3` 且非户外 →「室内空间过于狭小，难以布阵。\n」
  8. 房间已有 `th_buzhen` →「这里已经布有奇门阵法。\n」
  9. `max_jingli < 800` / `jingli < 500` / `jing < 300` 三道门
  10. 成功：`count -1`、`jing -200`、`jingli -300`、busy 5、广播布阵文案、
      保存原房描述/出口/消耗并改写长描述与出口、排 `div(skill, 2)` 秒后 `remove_effect`

  与铁八卦 `do_break` 共用 `Kantele.World.RoomActions.Taohua.Formation`。
  """

  use Kantele.World.ItemAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Taohua.Formation

  @skill "qimen-wuxing"
  @array_vision "\n$N微微一笑，蓦地摆出布阵箱，随后身形急转，飘舞不定，在四周迅速布下奇门阵法。霎时烟尘四起，砂石乱飞，声势煞为惊人。不一刻，又见$N收势凝形负手而立，四下里从寂静中隐隐透出一股肃杀之气。\n\n"

  @impl true
  def run(conn, %{verb: verb, room_id: room_id, item: item, instance: instance})
      when verb in ["array", "buzhen"] and is_binary(room_id) do
    character = current(conn)
    snapshot = Room.snapshot(room_id)
    skill = Formation.stats_skill(character, @skill)
    count = Formation.instance_count(instance, item)

    case Formation.array_guard(character, snapshot, skill, count) do
      {:error, msg} ->
        Helpers.render_to_player(conn, msg)

      :ok ->
        conn
        |> Formation.update_instance_count(instance, count - 1)
        |> Formation.update_vitals(jing_delta: -200, jingli_delta: -300, busy: 5)
        |> Helpers.broadcast_vision(room_id, @array_vision)
        |> then(fn c ->
          Formation.apply_array(room_id, snapshot, character, skill)
          c
        end)
    end
  end

  def run(conn, _params), do: conn

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
