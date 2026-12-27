defmodule Kantele.World.RoomActions.Taohua.Mudi do
  @moduledoc """
  桃花岛墓地 `d/taohua/mudi.c::do_push` / `check_trigger` / `close_passage` / `reset`
  （`add_action("do_push", "push")`）：

  ```c
  if (! arg || arg == "") return 0;
  if (query("exits/down")) { write("墓门都已经开了，你还推墓碑干嘛。\\n"); return 1; }
  if (arg == "bei") { write("你试著推动墓碑，发现它可以左右推动。\\n"); return 1; }
  if (this_player()->query("max_neili") < 1000) {
      write("你试著推动墓碑，可怎么也推之不动。\\n"); return 1;
  }
  if (sscanf(arg, "bei %s", dir) == 1) {
      if (dir == "right") {
          message_vision("$N将墓碑往右推去，忽然轧轧几声墓碑又移回原位。\\n", this_player());
          add("right_trigger", 1); check_trigger(); return 1;
      } else if (dir == "left") {
          message_vision("$N将墓碑往左推去，忽然轧轧几声墓碑又移回原位。\\n", this_player());
          add("left_trigger", 1); check_trigger(); return 1;
      } else {
          write("你要将墓碑推向那个方向？\\n"); return 1;
      }
  }
  ```

  `check_trigger()` 在左右各累计 3 次且墓门未开时打开 `mudi.down → mudao`
  与 `mudao.up → mudi`，广播阶梯开启文案，清计数并 30 秒后 `close_passage()`；
  `close_passage()` 若门仍开则关掉两侧出口并广播合拢文案。`reset()` 清左右计数
  （在 UCL 中以 `state` 初值 0 体现）。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @room_id "taohua:mudi"
  @mudao_id "taohua:mudao"
  @left_key "left_trigger"
  @right_key "right_trigger"
  @required 3
  @min_max_neili 1000
  @close_delay_ms 30_000

  @already_open "墓门都已经开了，你还推墓碑干嘛。\n"
  @hint "你试著推动墓碑，发现它可以左右推动。\n"
  @too_weak "你试著推动墓碑，可怎么也推之不动。\n"
  @bad_dir "你要将墓碑推向那个方向？\n"
  @push_left "$N将墓碑往左推去，忽然轧轧几声墓碑又移回原位。\n"
  @push_right "$N将墓碑往右推去，忽然轧轧几声墓碑又移回原位。\n"
  @open_vision "\n墓门忽然轧轧作响，缓缓向两边移动著，露出一个向下的阶梯。\n\n"
  @close_mudi "\n墓门忽然发出轧轧的声音，缓缓合拢，将向下的通道盖住了。\n\n"
  @close_mudao "\n墓门忽然发出轧轧的声音，缓缓合拢，将向上的通道盖住了。\n\n"

  @impl true
  def run(conn, %{verb: "push", trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    if arg == "" do
      :not_handled
    else
      cond do
        down_open?(conn, room_id) ->
          Helpers.render_to_player(conn, @already_open)

        arg == "bei" ->
          Helpers.render_to_player(conn, @hint)

        max_neili(current(conn)) < @min_max_neili ->
          Helpers.render_to_player(conn, @too_weak)

        true ->
          case push_direction(arg) do
            :invalid ->
              Helpers.render_to_player(conn, @bad_dir)

            dir ->
              vision = if dir == "left", do: @push_left, else: @push_right
              key = if dir == "left", do: @left_key, else: @right_key
              count = trigger_count(conn, room_id, key) + 1

              conn
              |> Helpers.broadcast_vision(room_id, vision)
              |> then(fn c ->
                Room.put_state_by_id(room_id, key, count)
                check_trigger(c, room_id)
              end)
          end
      end
    end
  end

  def run(conn, _params), do: conn

  @doc "解析 `sscanf(arg, \"bei %s\", dir)` 的左右方向。"
  def push_direction(arg) when is_binary(arg) do
    case String.split(arg, ~r/\s+/, parts: 2) do
      ["bei", "left"] -> "left"
      ["bei", "right"] -> "right"
      _ -> :invalid
    end
  end

  def push_direction(_), do: :invalid

  @doc "纯判定：是否达到开门条件。"
  def ready?(left, right, down_open? \\ false) do
    left == @required and right == @required and not down_open?
  end

  @doc "`check_trigger()`：左右各满 3 次开墓门并排 30 秒后关闭。"
  def check_trigger(conn, room_id \\ @room_id) do
    left = trigger_count(conn, room_id, @left_key)
    right = trigger_count(conn, room_id, @right_key)

    if ready?(left, right, down_open?(conn, room_id)) do
      Room.put_state_by_id(room_id, @left_key, 0)
      Room.put_state_by_id(room_id, @right_key, 0)
      Room.set_exit(room_id, "down", @mudao_id)
      Room.set_exit(@mudao_id, "up", room_id)
      Room.tell_room(%Room{id: room_id}, @open_vision)
      Room.tell_room(%Room{id: @mudao_id}, @open_vision)
      :timer.apply_after(@close_delay_ms, __MODULE__, :close_passage, [room_id])
    end

    conn
  end

  @doc "`close_passage()`：若墓门仍开则合拢并广播。"
  def close_passage(room_id \\ @room_id) do
    if Room.has_exit_by_id?(room_id, "down") do
      Room.tell_room(%Room{id: room_id}, @close_mudi)
      Room.tell_room(%Room{id: @mudao_id}, @close_mudao)
      Room.delete_exit(@mudao_id, "up")
      Room.delete_exit(room_id, "down")
    end

    :ok
  end

  defp down_open?(conn, room_id) do
    case Map.get(conn.private || %{}, :taohua_mudi_down) do
      flag when is_boolean(flag) -> flag
      _ -> Room.has_exit_by_id?(room_id, "down")
    end
  end

  defp trigger_count(conn, room_id, key) do
    override = Map.get(conn.private || %{}, String.to_atom("taohua_mudi_#{key}"))

    case override do
      n when is_integer(n) ->
        n

      _ ->
        case Room.get_state_by_id(room_id, key) do
          n when is_integer(n) -> n
          _ -> 0
        end
    end
  end

  defp max_neili(character) do
    case Map.get(character.meta || %{}, :vitals) do
      %{max_neili: n} when is_integer(n) -> n
      _ -> 0
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
