defmodule Kantele.World.RoomActions.Hengyang.Inhole3.Zou do
  @moduledoc """
  水帘洞内（`d/hengyang/inhole3.c`）的 `do_zou`（`add_action("do_zou", "zou")`）。

  `zou`：须先 `use fire` 置 `temp["marks/走1"]`；成功后删标记并
  `call_out("enter_furong", 6)` 延时 6 秒移到 `hengyang:furong`、
  打印「这条路弯弯曲曲…」。未点火则提示「你想往哪儿走？」。

  LPC 原文见 `d/hengyang/inhole3.c:52-83`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Trigger

  @mark_key "marks/走1"
  @target_room "hengyang:furong"
  @start_msg "\n你拿着火折顺着路不停地走...\n\n"
  @arrival_msg "这条路弯弯曲曲，你感觉走了很久，道路越来越低，像是通往另一个山峰的。\n\n"
  @prompt "你想往哪儿走？\n"

  @impl true
  def run(conn, %{trailing: _arg}) do
    if Trigger.temp(conn, @mark_key) do
      conn
      |> Trigger.render(@start_msg)
      |> delete_mark()
      |> schedule_arrival()
    else
      Helpers.render_to_player(conn, @prompt)
    end
  end

  def run(conn, _params), do: conn

  defp delete_mark(conn) do
    c = Trigger.current(conn)
    put_character(conn, %{c | meta: PlayerMeta.delete_temp(c.meta, @mark_key)})
  end

  defp schedule_arrival(conn) do
    pid = Trigger.current(conn).pid
    :timer.apply_after(6000, __MODULE__, :fire_effect, [pid, @target_room])
    conn
  end

  def fire_effect(pid, to_room_id) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{
        effects: [
          {:text, @arrival_msg},
          {:force_move, to_room_id}
        ]
      }
    })

    :ok
  end
end
