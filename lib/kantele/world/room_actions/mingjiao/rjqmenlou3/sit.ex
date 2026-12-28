defmodule Kantele.World.RoomActions.Mingjiao.Rjqmenlou3.Sit do
  @moduledoc """
  `d/mingjiao/rjqmenlou3.c::do_sit`：坐石椅思考棋局，置 temp `allsit = 1`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActions.Helpers

  @deny "你一下坐了个屁股墩。\n"
  @already "你已经坐下了。\n"
  @ok "你找了个空椅子座下，开始思考棋局。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    if String.trim(arg) != "chair" do
      Helpers.render_to_player(conn, @deny)
    else
      character = Helpers.current(conn)
      meta = character.meta

      if PlayerMeta.get_temp(meta, "allsit") == 1 do
        Helpers.render_to_player(conn, @already)
      else
        put_character(conn, %{character | meta: PlayerMeta.put_temp(meta, "allsit", 1)})
        |> Helpers.render_to_player(@ok)
      end
    end
  end
end
