defmodule Kantele.World.RoomActions.Shenfeng.Shishi.Tiao do
  @moduledoc """
  `d/shenfeng/shishi.c::do_tiao`（`jump|tiao down` → `shenfeng:yongdao2`），
  共用 `DarkCave.tiao_down/3`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Shenfeng.DarkCave

  @config %{
    dest_room: "shenfeng:yongdao2",
    destroy_fire: false
  }

  @impl true
  def run(conn, params), do: DarkCave.tiao_down(conn, params, @config)
end
