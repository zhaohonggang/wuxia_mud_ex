defmodule Kantele.World.RoomActions.Mingjiao.Didao2.Zou do
  @moduledoc """
  `d/mingjiao/didao2.c::do_zou`：试走地道入 `/d/mingjiao/neishi`。

  - `is_busy() || is_fighting()` → 「你还是忙完了再说吧！」
  - 广播「$N快步向前走去 ……」→ 移到 `mingjiao:neishi` → 广播「$N从地道中跳了出来！」→ `start_busy(2)`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.World.RoomActions.Helpers

  @deny "你还是忙完了再说吧！\n"
  @vision "$N快步向前走去 ……\n"
  @arrive "$N从地道中跳了出来！\n"
  @target "mingjiao:neishi"

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = Helpers.current(conn)
    combat = character.meta.combat || %Combat{}

    if Combat.busy?(combat) or Combat.fighting?(combat) do
      Helpers.render_to_player(conn, @deny)
    else
      conn
      |> Helpers.broadcast_vision(room_id, @vision)
      |> Helpers.move_to(@target)
      |> Helpers.broadcast_vision(@target, @arrive)
      |> start_busy(2)
    end
  end

  defp start_busy(conn, rounds) do
    character = Helpers.current(conn)
    combat = Combat.start_busy(character.meta.combat, rounds)
    put_character(conn, %{character | meta: %{character.meta | combat: combat}})
  end
end
