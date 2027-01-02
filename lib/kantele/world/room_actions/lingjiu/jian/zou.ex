defmodule Kantele.World.RoomActions.Lingjiu.Jian.Zou do
  @moduledoc """
  d/lingjiu/jian.c do_zou — 百丈涧铁索走(zou)向仙愁门。

  LPC 逻辑：
    do_zou(arg)：
      - arg != "tiesuo" → 提示“要走哪条路？”
      - 否则 → 找到 __DIR__"xianchou" 房间，移动玩家过去

  ex 实现：RoomAction.handler，动词 `zou`，注册于 `lingjiu:jian`。
  UCL 端：`data/world/lingjiu.ucl` `rooms.jian.actions = { zou = "do_zou" }`（已存在）。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Teleport

  @not_tiesuo "你要走哪条路？\n"
  @move_msg "你抓紧铁索，小心翼翼地向对面走去……\n"

  @impl true
  def run(conn, %{room_id: _room_id, trailing: trailing}) do
    arg = String.trim(trailing || "")

    cond do
      arg != "tiesuo" ->
        Helpers.render_to_player(conn, @not_tiesuo)
        conn

      true ->
        # 传送到 lingjiu:xianchou（对应 LPC move_object(me, find_object(__DIR__"xianchou"))）
        character = Teleport.teleport(conn.character, "lingjiu:xianchou")

        conn
        |> put_character(character)
        |> Helpers.render_to_player(@move_msg)
    end
  end
end
