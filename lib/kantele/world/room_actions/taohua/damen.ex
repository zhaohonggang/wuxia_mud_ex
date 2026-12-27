defmodule Kantele.World.RoomActions.Taohua.Damen do
  @moduledoc """
  桃花山庄正门 `d/taohua/damen.c::do_ride` / `taohua`（`add_action("do_ride", "ride")`）：
  桃花岛弟子骑白雕飞回中原。

  - `arg != "diao"` → `notify_fail("你要骑什么？\\n")`
  - `query("sb_ride")` 非零 → `notify_fail("现在白雕已经被人骑走了，等会儿再来吧。\\n")`
  - 非桃花岛弟子 → 白雕猛颠，摔个鼻青脸肿（不移动）
  - 桃花岛弟子 → `sb_ride = 1`，展翅高飞，移到 `taohua:lantian`，
    私有「你不断地飞呀飞，万水千山身下飘过……」，1 秒后 `taohua()`
    落到 `guiyun:qianyuan`、播「你终于飞到了中原，白雕落了下来。」并 `sb_ride - 1`

  与 `Kantele.World.RoomActions.Guiyun.Qianyuan` 是反向航线（中原 → 桃花岛 /
  桃花岛 → 中原），但两边各自读自己房间的 `sb_ride`，互不共享。
  `call_out("taohua", 1, ob)` 由 `:timer.apply_after/4` + `trap/effect` 事件等价实现。
  """

  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.MoveStone

  @family "桃花岛"
  @room_id "taohua:damen"
  @sb_ride_key "sb_ride"
  @delay_ms 1_000

  @what "你要骑什么？\n"
  @taken "现在白雕已经被人骑走了，等会儿再来吧。\n"
  @reject_vision "\n$N一跃身跨上了白雕。只见白雕仰天长唳，突然猛然一颠……\n结果$N摔了个鼻青脸肿，看来白雕对$N并不太感兴趣。\n"
  @fly_vision "\n$N一跃身跨上了白雕。只见白雕仰天长唳，突然展翅高飞。但\n看一雕一人身形渐渐缩小，终至不见。\n\n"
  @flying "\n你不断地飞呀飞，万水千山身下飘过……\n\n"
  @landed "\n你终于飞到了中原，白雕落了下来。\n\n"

  @impl true
  def run(conn, %{verb: "ride", trailing: arg, room_id: room_id}) do
    cond do
      String.trim(arg || "") != "diao" ->
        Helpers.render_to_player(conn, @what)

      taken?(conn, room_id) ->
        Helpers.render_to_player(conn, @taken)

      MoveStone.family_name(current(conn)) != @family ->
        Helpers.broadcast_vision(conn, room_id, @reject_vision)

      true ->
        conn
        |> then(fn c ->
          Room.put_state_by_id(room_id, @sb_ride_key, 1)
          c
        end)
        |> Helpers.broadcast_vision(room_id, @fly_vision)
        |> Helpers.move_to("taohua:lantian")
        |> Helpers.render_to_player(@flying)
        |> schedule_landing(current(conn).pid)
    end
  end

  def run(conn, _params), do: conn

  defp taken?(conn, room_id) do
    value =
      case Map.get(conn.private || %{}, :taohua_damen_sb_ride) do
        n when is_integer(n) -> n
        _ -> Room.get_state_by_id(room_id, @sb_ride_key)
      end

    is_integer(value) and value != 0
  end

  defp schedule_landing(conn, pid) when is_pid(pid) do
    :timer.apply_after(@delay_ms, __MODULE__, :fire_taohua, [pid])
    conn
  end

  defp schedule_landing(conn, _pid), do: conn

  @doc "`taohua(ob)` 延时回调：落 `guiyun:qianyuan` 并释放白雕。"
  def fire_taohua(pid) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{
        effects: [
          {:text, @landed},
          {:force_move, "guiyun:qianyuan"}
        ]
      }
    })

    case Room.get_state_by_id(@room_id, @sb_ride_key) do
      n when is_integer(n) -> Room.put_state_by_id(@room_id, @sb_ride_key, n - 1)
      _ -> :ok
    end

    :ok
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
