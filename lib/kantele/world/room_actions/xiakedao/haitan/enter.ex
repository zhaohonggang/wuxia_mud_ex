defmodule Kantele.World.RoomActions.Xiakedao.Haitan.Enter do
  @moduledoc """
  侠客岛海滩（`d/xiakedao/haitan.c`）的 `do_enter`（`add_action("do_enter", "enter")`）。

  LPC 原文：

      int do_enter(string arg)
      {
              object ob;

              if (arg != "boat")
                      return notify_fail("你要去哪儿？\\n" );

              ob = this_player();
              message_vision("船夫一见有人上船，忙叫了一声：开船喽！\\n", ob);
              message_vision("船夫升起帆，船就向北方航行。\\n", ob);
              ob->move("/d/xiakedao/dahai") ;
              tell_object(ob, BLU "你在海上航行了一天一夜.......\\n" NOR ) ;
              call_out("home", 10, ob);
              return 1;
      }

      void home(object ob)
      {
              if (! objectp(ob)) return;

              tell_object(ob, "大船终于抵达了南海岸边。你走下船来。\\n");
              ob->move (__DIR__"haigang");
              message("vision", ob->name() + "下了海船，走了过来。\\n",
                      environment(ob), ob);
      }

  上船即入 `xiakedao:dahai`，10 秒后抵达 `xiakedao:haigang`（延迟走
  `Process.send_after` 投 `trap/effect` 的 `force_move_if_in/4`，仍在海上才传送）。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Xiakedao.Haigang.Enter, as: HaigangEnter

  @self_room "xiakedao:haitan"
  @boat_room "xiakedao:dahai"
  @target_room "xiakedao:haigang"

  @what "你要去哪儿？\n"
  @board "船夫一见有人上船，忙叫了一声：开船喽！\n"
  @north "船夫升起帆，船就向北方航行。\n"
  @sailing "你在海上航行了一天一夜.......\n"
  @arrive "大船终于抵达了南海岸边。你走下船来。\n"
  @others "{npc}下了海船，走了过来。\n"
  @delay_ms 10_000

  @impl true
  def run(conn, %{trailing: arg}) do
    if String.trim(arg || "") != "boat" do
      Helpers.render_to_player(conn, @what)
    else
      sail(conn)
    end
  end

  defp sail(conn) do
    character = Helpers.current(conn)

    conn
    |> Helpers.broadcast_vision(@self_room, @board)
    |> Helpers.broadcast_vision(@self_room, @north)
    |> Helpers.move_to(@boat_room)
    |> Helpers.render_to_player(@sailing)
    |> then(fn conn ->
      HaigangEnter.schedule_home(
        character.pid,
        @boat_room,
        @target_room,
        @arrive,
        @others,
        @delay_ms
      )

      conn
    end)
  end
end
