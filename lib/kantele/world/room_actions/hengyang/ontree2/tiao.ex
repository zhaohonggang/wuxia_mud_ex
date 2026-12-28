defmodule Kantele.World.RoomActions.Hengyang.Ontree2.Tiao do
  @moduledoc """
  古树顶（`d/hengyang/ontree2.c`）的 `do_tiao`（`add_action("do_tiao", "tiao")`）。

  `tiao hole`：须已 `la teng`（`temp["la_teng"]`）、非忙/非战斗。
  `random(6) != 1`（5/6）树藤断掉，落到 `hengyang:xuanyadi` 并昏厥；
  `random(6) == 1`（1/6）成功落到 `hengyang:outzhushendong`。删 `la_teng`。

  LPC 原文见 `d/hengyang/ontree2.c:57-90`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Trigger

  @mark_key "la_teng"
  @fail_room "hengyang:xuanyadi"
  @ok_room "hengyang:outzhushendong"
  @fail_vision "\n$N双手紧紧拉住树藤，腾空而起，向山洞跳去。但是树藤“啪~”的一声在半空断掉，$N 重重地摔了下去……\n\n"
  @ok_vision "\n$N双手紧紧拉住树藤，腾空而起，向山洞跳去，树藤在空中划出一道美妙的弧线。$N只觉耳边风声呼呼……很快$N轻轻地落在了洞口，回头望见树藤在空中摇摆着！\n\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    c = Trigger.current(conn)
    combat = c.meta.combat || %Combat{}

    cond do
      String.trim(arg || "") != "hole" ->
        Helpers.render_to_player(conn, "你想干什么？\n")

      Combat.busy?(combat) or Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, "等你忙完了再说。\n")

      not Trigger.temp(conn, @mark_key) ->
        Helpers.render_to_player(conn, "太远了，这样恐怕跳不过去！\n")

      true ->
        failed = :rand.uniform(6) != 1

        conn =
          Helpers.broadcast_vision(conn, room_id, if(failed, do: @fail_vision, else: @ok_vision))

        conn = clear_mark(conn)
        conn = Helpers.move_to(conn, if(failed, do: @fail_room, else: @ok_room))

        if failed, do: Break.unconcious(conn), else: conn
    end
  end

  def run(conn, _params), do: conn

  defp clear_mark(conn) do
    c = Trigger.current(conn)
    put_character(conn, %{c | meta: PlayerMeta.delete_temp(c.meta, @mark_key)})
  end
end
