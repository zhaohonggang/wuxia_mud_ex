defmodule Kantele.World.RoomActions.Taohua.Haitan do
  @moduledoc """
  桃花岛海滩 `d/taohua/haitan.c::do_enter` / `rtaohua`（`add_action("do_enter", "enter")`）：

  ```c
  if (arg != "chuan") { tell_object(this_player(), "你要 enter 哪儿？\\n"); return 1; }
  message_vision("船夫一见有人上船，忙叫了一声：开船喽！\\n", ob);
  message_vision("船夫升起帆，船就向西方航行。\\n", ob);
  ob->move(__DIR__"dahai");
  tell_object(ob, BLU "你在海上航行了很久很久.......\\n" NOR);
  call_out("rtaohua", 5, ob);
  ob->start_busy(5);
  return 1;

  void rtaohua(object ob) {
      if (! objectp(ob) || find_object(__DIR__"dahai") != environment(ob))
          return;
      tell_object(ob, "大船终于抵达了中原的一个繁华城市。你走下船来。\\n");
      ob->move("/d/quanzhou/jiaxinggang");
  }
  ```

  `call_out("rtaohua", 5, ob)` 用 `:timer.apply_after/4` + `trap/effect` 落地；
  新增通用 effect `{:force_move_if_in, expected_room_id, dest_room_id, text}`
  复刻 LPC 的「必须仍在 `taohua:dahai` 才继续下船」检查。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.Records
  alias Kantele.World.RoomActions.Helpers

  @wrong "你要 enter 哪儿？\n"
  @vision_a "船夫一见有人上船，忙叫了一声：开船喽！\n"
  @vision_b "船夫升起帆，船就向西方航行。\n"
  @sailing "你在海上航行了很久很久.......\n"
  @arrived "大船终于抵达了中原的一个繁华城市。你走下船来。\n"
  @sea_room "taohua:dahai"
  @dest_room "quanzhou:jiaxinggang"
  @delay_ms 5_000

  @impl true
  def run(conn, %{verb: "enter", trailing: arg, room_id: room_id}) do
    if String.trim(arg || "") != "chuan" do
      Helpers.render_to_player(conn, @wrong)
    else
      conn
      |> Helpers.broadcast_vision(room_id, @vision_a)
      |> Helpers.broadcast_vision(room_id, @vision_b)
      |> Helpers.move_to(@sea_room)
      |> Helpers.render_to_player(@sailing)
      |> then(fn c ->
        c
        |> apply_busy()
        |> schedule_rtaohua(current(c).pid)
      end)
    end
  end

  def run(conn, _params), do: conn

  defp apply_busy(conn) do
    character = current(conn)
    combat = character.meta.combat || %Combat{}
    combat = Combat.start_busy(combat, 5)
    character = %{character | meta: %{character.meta | combat: combat}}
    Records.save(character)
    put_character(conn, character)
  end

  defp schedule_rtaohua(conn, pid) when is_pid(pid) do
    :timer.apply_after(@delay_ms, __MODULE__, :fire_rtaohua, [pid])
    conn
  end

  defp schedule_rtaohua(conn, _pid), do: conn

  @doc "`rtaohua(ob)` 延时回调：仍在海上时抵达泉州嘉兴港。"
  def fire_rtaohua(pid) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{
        effects: [
          {:force_move_if_in, @sea_room, @dest_room, @arrived}
        ]
      }
    })

    :ok
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
