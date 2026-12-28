defmodule Kantele.World.RoomActions.Mingjiao.Gudi1.Climb do
  @moduledoc """
  `d/mingjiao/gudi1.c::do_climb`：大平台沿雪壁向上爬。

  `dodge > 80` → `mingjiao:gudi2` 并播报「终于爬了上来」；否则滑落，
  `receive_damage("qi", 50)` + `receive_wound("qi", 30)`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @start "\n$N深吸了一口气，慢慢沿着雪壁向上爬。\n"
  @ok "$N爬了半天，手肘膝盖都已被坚冰割得鲜血淋漓，终于爬了上来。\n\n"
  @fail "$N爬了一会，一不小心滑了下来，摔得满身是血。\n"
  @target "mingjiao:gudi2"

  @impl true
  def run(conn, %{room_id: room_id}) do
    conn = Helpers.broadcast_vision(conn, room_id, @start)
    character = Helpers.current(conn)
    stats = character.meta.stats || %Stats{}

    if Stats.skill(stats, "dodge") > 80 do
      conn
      |> Helpers.move_to(@target)
      |> Helpers.broadcast_vision(@target, @ok)
    else
      {:ok, character} = Damage.receive_damage(character, :qi, 50)
      {:ok, character} = Damage.receive_wound(character, :qi, 30)
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(room_id, @fail)
    end
  end
end
