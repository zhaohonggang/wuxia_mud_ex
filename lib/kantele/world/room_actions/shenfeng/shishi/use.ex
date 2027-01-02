defmodule Kantele.World.RoomActions.Shenfeng.Shishi.Use do
  @moduledoc """
  `d/shenfeng/shishi.c::do_use`（`use fire`），共用 `DarkCave.use_fire/3`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Shenfeng.DarkCave

  @config %{
    use_vision:
      "\n$N取出火折一晃，火光下只见四面石壁都是晶莹白玉，地下放着几张桌椅，伸手在桌上一按，桌子居然仍是坚牢完固，原来山洞密闭，不受风侵，是以洞中物事并不朽烂。\n\n",
    lit_long:
      "借着微弱的火光，只见四面石壁(wall)都是晶莹白玉，地下放着几张木制桌椅。你伸手在桌上一按，桌子居然仍是坚牢完固，原来山洞密闭，不受风侵，是以洞中物事并不朽烂。\n"
  }

  @impl true
  def run(conn, params), do: DarkCave.use_fire(conn, params, @config)
end
