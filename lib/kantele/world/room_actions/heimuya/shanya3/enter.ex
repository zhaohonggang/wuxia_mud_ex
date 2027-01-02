defmodule Kantele.World.RoomActions.Heimuya.Shanya3.Enter do
  @moduledoc """
  黑木崖山崖（`d/heimuya/shanya3.c`）的 `do_enter`（`add_action("enter","do_enter")`）。

  进入吊篮：须 arg == "basket" 且 门派 == "日月神教"。达标则移至 heimuya:basket，
  5 秒后自动下降至 heimuya:shanya2。对应 LPC：

      if (!arg || arg != "basket")
          return 0;
      if (me->query("family/family_name") != "日月神教")
          return notify_fail("只有日月神教弟子才能使用吊篮。\\n");
      me->move(__DIR__"basket");
      call_out("down1", 5, me);
      return 1;
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]
  alias Kalevala.Event
  alias Kantele.World.RoomActions.Helpers

  @self_room "heimuya:shanya3"
  @basket_room "heimuya:basket"
  @dest_room "heimuya:shanya2"
  @descent_ms 5000

  @msg_not_basket "你要进入哪里？\n"
  @msg_not_family "只有日月神教弟子才能使用吊篮。\n"
  @msg_enter_basket "$N一纵身跃入吊篮。\n"
  @msg_descent "吊篮缓缓下降。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg)

    cond do
      arg != "basket" ->
        conn

      true ->
        character = conn.character

        family_name =
          case Map.get(character.meta, :family) do
            nil ->
              nil

            family when is_map(family) ->
              Map.get(family, :name) || Map.get(family, "name")
          end

        cond do
          family_name != "日月神教" ->
            conn = Helpers.render_to_player(conn, @msg_not_family)
            conn

          true ->
            conn = Helpers.broadcast_vision(conn, room_id, @msg_enter_basket)
            conn = Helpers.move_to(conn, @basket_room)
            schedule_descent(conn)
            conn
        end
    end
  end

  defp schedule_descent(conn) do
    pid = current(conn).pid

    effects = [
      {:text, @msg_descent},
      {:force_move, @dest_room}
    ]

    :timer.apply_after(@descent_ms, __MODULE__, :fire_effect, [pid, effects])
    :ok
  end

  # `:timer.apply_after` 的独立进程回调：按角色 pid 下发 trap 副作用。
  def fire_effect(pid, effects) when is_pid(pid) do
    send(pid, %Event{from_pid: self(), topic: "trap/effect", data: %{effects: effects}})
    :ok
  end

  defp current(%{private: %{update_character: c}} = _conn) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
