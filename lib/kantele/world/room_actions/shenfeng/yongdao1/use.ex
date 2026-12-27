defmodule Kantele.World.RoomActions.Shenfeng.Yongdao1.Use do
  @moduledoc """
  `d/shenfeng/yongdao1.c::do_use`（`use fire`），共用 `DarkCave.use_fire/3`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Shenfeng.DarkCave

  @config %{
    use_vision: "\n$N取出火折一晃，发现从这下去离地面至少有十七八丈，峰内地面远比外面的为低。\n\n",
    lit_long: "凭借火折的微光，你可以看到从这下去离地面至少有十七\n八丈高，峰内地面远比外面的为低。\n"
  }

  @impl true
  def run(conn, params), do: DarkCave.use_fire(conn, params, @config)
end
