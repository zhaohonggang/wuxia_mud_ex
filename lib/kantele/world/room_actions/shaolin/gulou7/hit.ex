defmodule Kantele.World.RoomActions.Shaolin.Gulou7.Hit do
  @moduledoc """
  `d/shaolin/gulou7.c` 的 `do_hit`（`hit drum`）。

  LPC 原文要点：

  - `arg != "drum"` → `notify_fail("你要敲什麽？\n")`
  - `receive_damage("qi", 30)`
  - `random(dex) < 5` →「一不小心敲到自己头上了」+ `unconcious()`
  - 否则广播鼓声、私发「得赶快离开这里」提示，再 `random(2)`：
    - 0：`potential - learned_points < 100` 时总 `potential += 1`
    - 1：`potential - learned_points > 0` 时减 1（ex 以 `learned_points + 1` 等价表达）

  `look_drum` 的 ASCII 鼓面文案已由 UCL `item_desc.drum` 承接。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Stats
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support

  @wrong "你要敲什麽？\n"
  @hit_vision "$N敲了一下大鼓，『咚……』声音传遍整个寺庙。\n"
  @self_hit "$N一不小心敲到自己头上了。\n"
  @echo "鼓声如迅雷般在你耳边炸响，你头脑中一片糊涂，\n" <>
          "全身摇摇欲坠，勉力支撑着不倒在地上。心中一个\n" <>
          "声音告诉你，得赶快离开这里，不然就没命了。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg) != "drum" do
      Helpers.render_to_player(conn, @wrong)
    else
      character = Support.current(conn)
      dex = Support.attr(character, :dex)

      case Damage.receive_damage(character, "qi", 30) do
        {:ok, character} ->
          if Support.random(dex) < 5 do
            conn
            |> put_character(character)
            |> Support.save(character)
            |> Helpers.broadcast_vision(room_id, @self_hit)
            |> Support.unconcious()
          else
            stats = adjust_potential(character.meta.stats)
            character = %{character | meta: %{character.meta | stats: stats}}

            conn
            |> Support.save(character)
            |> Helpers.broadcast_vision(room_id, @hit_vision)
            |> Helpers.render_to_player(@echo)
          end

        _ ->
          conn
      end
    end
  end

  defp adjust_potential(stats) do
    available = Stats.available_potential(stats)

    if Support.random(2) == 0 do
      if available < 100, do: %{stats | potential: (stats.potential || 0) + 1}, else: stats
    else
      if available > 0,
        do: %{stats | learned_points: (stats.learned_points || 0) + 1},
        else: stats
    end
  end
end
