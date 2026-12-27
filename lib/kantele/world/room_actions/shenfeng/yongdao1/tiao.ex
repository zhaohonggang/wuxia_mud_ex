defmodule Kantele.World.RoomActions.Shenfeng.Yongdao1.Tiao do
  @moduledoc """
  `d/shenfeng/yongdao1.c::do_tiao`（`jump|tiao down` → `shenfeng:shishi`），
  共用 `DarkCave.tiao_down/3`；两支都销毁火折，成功支另播「手一松」文案。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Shenfeng.DarkCave

  @config %{
    dest_room: "shenfeng:shishi",
    destroy_fire: true
  }

  @impl true
  def run(conn, params), do: DarkCave.tiao_down(conn, params, @config)
end
