defmodule Kantele.World.RoomActions.Shenlong.Haitan.Enter do
  @moduledoc """
  d/shenlong/haitan.c do_enter — 海滩上船(chuan)前往大海。

  LPC 逻辑：
    do_enter(arg)：
      - arg != "chuan" → tell_object("你要 enter 哪儿？\n")
      - 否则 → 移动玩家到 __DIR__"dahai"（大海）

  ex 实现：RoomAction.handler，动词 `enter`，注册于 `shenlong:haitan`。
  UCL 端：`data/world/shenlong.ucl` `rooms.haitan.actions = { enter = "do_enter" }`（已存在）。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Teleport

  @not_chuan "你要 enter 哪儿？\n"
  @board_msg "你上了大船，船夫扬帆起航，驶向茫茫大海……\n"

  @impl true
  def run(conn, %{room_id: _room_id, trailing: trailing}) do
    arg = String.trim(trailing || "")

    cond do
      arg != "chuan" ->
        Helpers.render_to_player(conn, @not_chuan)
        conn

      true ->
        character = Teleport.teleport(conn.character, "shenlong:dahai")

        conn
        |> put_character(character)
        |> Helpers.render_to_player(@board_msg)
    end
  end
end
