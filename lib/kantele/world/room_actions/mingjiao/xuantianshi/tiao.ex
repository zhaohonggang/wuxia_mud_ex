defmodule Kantele.World.RoomActions.Mingjiao.Xuantianshi.Tiao do
  @moduledoc """
  `d/mingjiao/xuantianshi.c::do_tiao`：悬天石跃下深渊落入 `mingjiao:gudi1`。

  `dex > 25` 无伤；`dex > 20` 昏厥；否则死亡。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @jump "\n$N迟疑了片刻猛地向深渊跳下，人影越飘越小。\n\n"
  @target "mingjiao:gudi1"

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = Helpers.current(conn)
    dex = Stats.dex(character.meta.stats || %Stats{})

    conn
    |> Helpers.broadcast_vision(room_id, @jump)
    |> Helpers.move_to(@target)
    |> finish(dex)
  end

  defp finish(conn, dex) when dex > 25, do: conn
  defp finish(conn, dex) when dex > 20, do: Break.unconcious(conn)
  defp finish(conn, _dex), do: Break.die(conn)
end
