defmodule Kantele.World.RoomActions.Xiakedao.Haigang.Enter do
  @moduledoc """
  侠客岛渔港（`d/xiakedao/haigang.c`）的 `do_enter`（`add_action("do_enter", "enter")`）。

  LPC 原文：

      int do_enter(string arg)
      {
              object ob, lingpai;

              if (arg != "boat")
                      return notify_fail("你要去哪儿？\\n" );

              ob = this_player();

              if (! lingpai = present("shangfa ling", ob))
                      return notify_fail(HIC "船夫说道：“你没有赏善罚恶令，不能到侠客岛去！\\n" NOR);

              message_vision(HIG "船夫点了点头道：“既然阁下有赏善罚恶令，我就送你到侠客岛去！”\\n" NOR, ob);

              destruct(lingpai);

              message_vision("船夫一见有人上船，忙叫了一声：开船喽！\\n", ob);
              message_vision("船夫升起帆，船就向南方航行。\\n", ob);

              ob->move("/d/xiakedao/duchuan");
              tell_object(ob, BLU "你在海上航行了一整天.......\\n" NOR ) ;
              call_out("home", 7, ob);
              return 1;
      }

      void home(object ob)
      {
              if (! objectp(ob)) return;

              tell_object(ob, "大船终于抵达了南海岸边。你走下船来。\\n");
              ob->move (__DIR__"haitan");
              message("vision", ob->name() + "下了小舟，走了过来。\\n",
                      environment(ob), ob);
      }

  - 需背包内有「赏善罚恶令」（`present("shangfa ling")`，按物品名/别名匹配），
    上船即销毁令牌。
  - 7 秒后（`call_out("home", 7, ob)`）抵达 `xiakedao:haitan`：只对本人补「抵达」
    一句，并在海滩广播（排除本人）「下了小舟，走了过来」。
  - 延迟用 `Process.send_after/3` 投 `trap/effect`：`force_move_if_in/4` 带
    「仍在 `xiakedao:duchuan` 才传送」守卫，对应 LPC `home()` 里对玩家是否还在
    船上的隐含假设。
  """
  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.World.RoomActions.Helpers

  @self_room "xiakedao:haigang"
  @boat_room "xiakedao:duchuan"
  @target_room "xiakedao:haitan"
  @token "shangfa ling"

  @what "你要去哪儿？\n"
  @no_token "船夫说道：“你没有赏善罚恶令，不能到侠客岛去！\n"
  @granted "船夫点了点头道：“既然阁下有赏善罚恶令，我就送你到侠客岛去！”\n"
  @board "船夫一见有人上船，忙叫了一声：开船喽！\n"
  @south "船夫升起帆，船就向南方航行。\n"
  @sailing "你在海上航行了一整天.......\n"
  @arrive "大船终于抵达了南海岸边。你走下船来。\n"
  @others "{npc}下了小舟，走了过来。\n"
  @delay_ms 7_000

  @impl true
  def run(conn, %{trailing: arg}) do
    cond do
      String.trim(arg || "") != "boat" ->
        Helpers.render_to_player(conn, @what)

      not Helpers.carries?(Helpers.current(conn), @token) ->
        Helpers.render_to_player(conn, @no_token)

      true ->
        board(conn)
    end
  end

  defp board(conn) do
    conn = Helpers.broadcast_vision(conn, @self_room, @granted)
    {_removed?, conn} = Helpers.take_item(conn, @token)

    character = Helpers.current(conn)

    conn
    |> Helpers.broadcast_vision(@self_room, @board)
    |> Helpers.broadcast_vision(@self_room, @south)
    |> Helpers.move_to(@boat_room)
    |> Helpers.render_to_player(@sailing)
    |> then(fn conn ->
      schedule_home(character.pid, @boat_room, @target_room, @arrive, @others, @delay_ms)
      conn
    end)
  end

  @doc """
  LPC `call_out("home", seconds, ob)`：延迟投一条 `trap/effect` 到玩家进程，
  到期若仍在 `expected_room` 则传送并播报。
  """
  def schedule_home(pid, expected_room, target_room, tell, others, delay_ms) do
    if is_pid(pid) do
      Process.send_after(
        pid,
        %Event{
          topic: "trap/effect",
          data: %{
            effects: [
              {:force_move_if_in, expected_room, target_room, tell},
              {:vision, others, [exclude_actor: true]}
            ]
          }
        },
        delay_ms
      )
    end

    :ok
  end
end
