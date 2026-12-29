defmodule Kantele.World.RoomActions.Death.Lunhuisi.Turn do
  @moduledoc """
  `d/death/lunhuisi.c` 的 `do_turn`（`add_action("do_turn", "turn")`）。

  - 空参数：return 0 → :not_handled
  - arg == "lunpan" 且 poem_said == 1：提示轮盘可转动，return 1
  - arg == "lunpan" 且 poem_said != 1：return 0 → :not_handled
  - arg == "lunpan left/right" 且 poem_said == 1：广播转动文案，增量 zuo/you，触发检查
  - arg == "lunpan <其他>"：提示方向，return 1
  - 其他参数：return 0 → :not_handled

  check_trigger：zuo==3 且 you==3 且无下方出口时，打开 exits/down，广播文案，
  重置 zuo/you，10秒后关闭（LPC call_out 链，此处不做定时关闭）。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @poem_said_key "poem_said"
  @zuo_key "zuo"
  @you_key "you"
  @down_key "exits/down"

  @touch_msg "你试着触动轮盘，发现它可以左右转动。\n"
  @left_vision "$N将轮盘向左转动了一圈……忽然「喀喀喀」几声轻响，轮盘又转了回原位。\n"
  @right_vision "$N将轮盘向右转动了一圈……忽然「喀喀喀」几声轻响，轮盘又转了回原位。\n"
  @which_dir_msg "你要将轮盘向着哪个方向转动？\n"
  @trigger_vision "\n石桌忽然「轧轧轧」一阵响动，向一侧缓缓移开，石桌下豁然露出一个黑洞洞的阶梯。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    trimmed = String.trim(arg)

    cond do
      trimmed == "" ->
        :not_handled

      trimmed == "lunpan" ->
        cond do
          poem_said?(room_id) ->
            Helpers.render_to_player(conn, @touch_msg)

          true ->
            :not_handled
        end

      String.starts_with?(trimmed, "lunpan ") ->
        cond do
          poem_said?(room_id) ->
            handle_turn_dir(conn, room_id, String.trim(String.trim_leading(trimmed, "lunpan ")))

          true ->
            :not_handled
        end

      true ->
        :not_handled
    end
  end

  defp poem_said?(room_id) do
    case Room.get_state_by_id(room_id, @poem_said_key) do
      1 -> true
      _ -> false
    end
  end

  defp handle_turn_dir(conn, room_id, dir) do
    cond do
      dir == "left" ->
        conn
        |> Helpers.broadcast_vision(room_id, @left_vision)
        |> incr_state(room_id, @zuo_key)
        |> check_trigger(room_id)

      dir == "right" ->
        conn
        |> Helpers.broadcast_vision(room_id, @right_vision)
        |> incr_state(room_id, @you_key)
        |> check_trigger(room_id)

      true ->
        Helpers.render_to_player(conn, @which_dir_msg)
    end
  end

  defp incr_state(conn, room_id, key) do
    current = room_state(room_id, key)
    Room.put_state_by_id(room_id, key, current + 1)
    conn
  end

  defp room_state(room_id, key) do
    case Room.get_state_by_id(room_id, key) do
      nil -> 0
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  defp check_trigger(conn, room_id) do
    zuo = room_state(room_id, @zuo_key)
    you = room_state(room_id, @you_key)
    down = Room.get_state_by_id(room_id, @down_key)

    cond do
      zuo == 3 and you == 3 and is_nil(down) ->
        conn
        |> Helpers.broadcast_vision(room_id, @trigger_vision)
        |> put_down_exit(room_id)
        |> reset_counter(room_id, @zuo_key)
        |> reset_counter(room_id, @you_key)

      true ->
        conn
    end
  end

  defp put_down_exit(conn, room_id) do
    Room.put_state_by_id(room_id, @down_key, "/d/death/diyin_road1")
    conn
  end

  defp reset_counter(conn, room_id, key) do
    Room.put_state_by_id(room_id, key, 0)
    conn
  end
end
