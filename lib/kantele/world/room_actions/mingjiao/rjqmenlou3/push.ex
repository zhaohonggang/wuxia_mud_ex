defmodule Kantele.World.RoomActions.Mingjiao.Rjqmenlou3.Push do
  @moduledoc """
  `d/mingjiao/rjqmenlou3.c::do_push`：坐下后按黑/白棋子解棋局机关。

  - `allsit != 1` → 恍惚倒地、清 `hei`/`allsit`、`unconcious`
  - `hei zi`：按 0→1→2→2 递进，文案恒「什么反应也没有」
  - `bai zi`：`hei == 2` 时石椅下沉，掉进 `mingjiao:rjqmidao`
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @no_sit "$N只觉得一阵恍惚，倒在了地上。\n"
  @no_arg "你轻轻按了一下石桌，真是一块好玉呀！\n"
  @black "你轻轻按了一下黑棋子，什么反应也没有。\n"
  @white_idle "你轻轻按了一下白棋子，什么反应也没有。\n"
  @white_open "只见石椅猛的一沉，$N一声惨叫，直跌到洞中去了。\n"
  @target "mingjiao:rjqmidao"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    character = Helpers.current(conn)

    if PlayerMeta.get_temp(character.meta, "allsit") != 1 do
      conn
      |> clear_temps(character)
      |> Helpers.broadcast_vision(room_id, @no_sit)
      |> Break.unconcious()
    else
      case String.trim(arg) do
        "hei zi" -> push_black(conn, character)
        "bai zi" -> push_white(conn, character, room_id)
        _ -> Helpers.render_to_player(conn, @no_arg)
      end
    end
  end

  defp push_black(conn, character) do
    hei = PlayerMeta.get_temp(character.meta, "hei", 0)
    hei = if hei in [0, 1], do: hei + 1, else: 2

    conn =
      put_character(conn, %{character | meta: PlayerMeta.put_temp(character.meta, "hei", hei)})

    Helpers.render_to_player(conn, @black)
  end

  defp push_white(conn, character, room_id) do
    if PlayerMeta.get_temp(character.meta, "hei") != 2 do
      Helpers.render_to_player(conn, @white_idle)
    else
      conn
      |> clear_temps(character)
      |> Helpers.broadcast_vision(room_id, @white_open)
      |> Helpers.move_to(@target)
    end
  end

  defp clear_temps(conn, character) do
    meta =
      character.meta
      |> PlayerMeta.delete_temp("hei")
      |> PlayerMeta.delete_temp("allsit")

    put_character(conn, %{character | meta: meta})
  end
end
