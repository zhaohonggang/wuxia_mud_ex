defmodule Kantele.World.RoomActions.Emei.DgtSheShenYa.Sheshen do
  @moduledoc """
  `d/emei/dgtsheshenya.c` 的 `do_sheshen`（舍身崖跳崖）。

  LPC 源核对（d/emei/dgtsheshenya.c :: do_sheshen）：

      message_vision("$N觉得活着太没意思了，决定舍身成仁。\n", me);
      message_vision("$N毅然跳出舍身崖，长声尖叫，凄厉的声音响彻山谷。\n", me);
      if (me->query_skill("dodge", 1) >= 220) {
          me->move(__DIR__"st0");
          me->unconcious();
      } else {
          command("chat 有人跳下舍身崖自杀了。\n\n");
          me->move(__DIR__"st0");
          me->die();
      }

  两分支均先移至 `emei:st0`；轻功 >= 220 → 昏厥，轻功 < 220 → 广播聊天频道并死亡。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Stats

  @impl true
  def run(conn, %{room_id: room_id}) do
    c = Break.current(conn)
    dodge = Stats.skill(c.meta.stats, "dodge")

    conn
    |> Break.broadcast(room_id, "$N觉得活着太没意思了，决定舍身成仁。\n")
    |> Break.broadcast(room_id, "$N毅然跳出舍身崖，长声尖叫，凄厉的声音响彻山谷。\n")

    cond do
      dodge >= 220 ->
        conn
        |> Helpers.move_to("emei:st0")
        |> Break.unconcious()

      true ->
        conn
        |> Break.broadcast(room_id, "有人跳下舍身崖自杀了。\n\n")
        |> Helpers.move_to("emei:st0")
        |> Break.die()
    end
  end
end
