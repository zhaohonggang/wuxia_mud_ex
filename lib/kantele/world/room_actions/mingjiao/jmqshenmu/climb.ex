defmodule Kantele.World.RoomActions.Mingjiao.Jmqshenmu.Climb do
  @moduledoc """
  `d/mingjiao/jmqshenmu.c::do_climb`：攀神木上 `mingjiao:jmqdating`。

  `receive_damage("qi", 15)` + `receive_wound("qi", 15)`，爬上后给私聊与同室广播。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @climb "$N三下两下就顺树身爬了上去...\n"
  @arrive "你爬到了巨木旗大厅。\n"
  @others "只见%{name}顺树身爬了上来，靠在墙边直喘气！\n"
  @target "mingjiao:jmqdating"

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = Helpers.current(conn)
    {:ok, character} = Damage.receive_damage(character, :qi, 15)
    {:ok, character} = Damage.receive_wound(character, :qi, 15)
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(room_id, @climb)
    |> Helpers.move_to(@target)
    |> Helpers.render_to_player(@arrive)
    |> Helpers.broadcast_vision(
      @target,
      String.replace(@others, "%{name}", character.name),
      exclude_actor: true
    )
  end
end
