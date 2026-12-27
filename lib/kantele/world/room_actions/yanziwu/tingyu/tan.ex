defmodule Kantele.World.RoomActions.Yanziwu.Tingyu.Tan do
  @moduledoc """
  `d/yanziwu/tingyu.c` 的 `do_tan`（`add_action("do_tan","tan")` / `do_tan`,
  `"play"`）—— 听雨居九弦瑶琴的沉船暗道。

  LPC 原文：

      int do_tan (string arg)
      {
          object room;
          object ob = this_player();
          if (! arg || arg != "qin")
              return notify_fail("你要弹什么？\\n");

          message_vision("$N轻轻的在琴上一拨，铛的一声，声音颇为宏亮。\\n\\n" +
                         "似乎这琴有点古怪.....\\n" +
                         "$N正纳闷间，忽觉脚底一虚，身子往下直沉.....\\n", ob);
          tell_object(ob, "\\n你忍不住啊哟一声，便掉入了一个软绵绵的所在！原来是"
              "一艘小船。\\n\\n" ) ;
          room = load_object("d/yanziwu/hu");
          ob->move(room) ;

          call_out("mantuo", 10, ob);
          return 1;
      }

      void mantuo(object ob)
      {
          if (! objectp(ob))
              return;

          tell_object(ob, "船来到了一个不知名的地方，你下得船来，"
                      "茫然的看看四周，不知所处。\\n");
          ob->move(__DIR__"hupan");
          return;
      }

  ## 移植要点

  - 目标词只认 `qin`，否则 `notify_fail("你要弹什么？\\n")`（`:not_handled`）。
  - 先房间广播三段 vision，再 `tell_object` 私发「掉入小船」，最后移到
    `yanziwu:hu`。
  - 10 秒 `call_out("mantuo", 10, ob)` 由 `:timer.apply_after/4` +
    `trap/effect` 事件实现；LPC `mantuo` 不检查玩家是否仍在 `hu`，但
    `ob->move(__DIR__"hupan")` 对任何存活玩家都生效，故用
    `{:force_move_if_in, "yanziwu:hu", "yanziwu:hupan", ""}` 与玩家私发文本
    分别下发，并跳过空文案。
  """

  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.World.RoomActions.Helpers

  @vision "$N轻轻的在琴上一拨，铛的一声，声音颇为宏亮。\n\n似乎这琴有点古怪.....\n$N正纳闷间，忽觉脚底一虚，身子往下直沉.....\n"
  @boat_text "\n你忍不住啊哟一声，便掉入了一个软绵绵的所在！原来是一艘小船。\n\n"
  @arrived "船来到了一个不知名的地方，你下得船来，茫然的看看四周，不知所处。\n"
  @boat_room "yanziwu:hu"
  @dest_room "yanziwu:hupan"
  @delay_ms 10_000

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg) == "qin" do
      conn
      |> Helpers.broadcast_vision(room_id, @vision)
      |> Helpers.render_to_player(@boat_text)
      |> Helpers.move_to(@boat_room)
      |> schedule_mantuo()
    else
      :not_handled
    end
  end

  defp schedule_mantuo(conn) do
    pid = (conn.private.update_character || conn.character).pid
    :timer.apply_after(@delay_ms, __MODULE__, :fire_mantuo, [pid])
    conn
  end

  @doc "`call_out(\"mantuo\", 10, ob)` 的独立进程回调。"
  def fire_mantuo(pid) when is_pid(pid) do
    effects = [
      {:text, @arrived},
      {:force_move_if_in, @boat_room, @dest_room, ""}
    ]

    send(pid, %Event{from_pid: self(), topic: "trap/effect", data: %{effects: effects}})
    :ok
  end
end
