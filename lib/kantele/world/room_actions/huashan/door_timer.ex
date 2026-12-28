defmodule Kantele.World.RoomActions.Huashan.DoorTimer do
  @moduledoc """
  华山小筑竹门 `force_open` / `close_men` 延时回调
  （`#64`：`d/huashan/xiaolu2.c::force_open`、`close_men`）。

  LPC `call_out("force_open", 300, room)` 在玩家经 `xiaolu2` 往 `east` 进入
  `xiuxishi` 时排定；若 300 秒内房间 state `person_inside` 仍 > 0，陆大有会
  把门强行打开、清除占用计数，并排 10 秒后自动关门。
  """

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.DynamicExit

  @outside "huashan:xiaolu2"
  @inside "huashan:xiuxishi"
  @force_timer "exit_timer:force_open"
  @close_timer "exit_timer:close_men"
  @force_delay_ms 300_000
  @close_delay_ms 10_000

  @closed_message "门咿咿呀呀地自己合上了。\n"
  @force_message "外面突然响起粗重的脚步声，由远而近，到门前停了下来．．．\n陆大有啪地把门打开，伸个头进来，一脸狐疑：呆大半天了还不出\n去，搞什么鬼？\n"

  @doc "进入小筑时刷新 300 秒强制开门定时器（等价 `remove_call_out` + `call_out`）。"
  def schedule_force_open do
    cancel_force_open()

    case :timer.apply_after(@force_delay_ms, __MODULE__, :force_open, []) do
      {:ok, tref} ->
        Room.put_state_by_id(@outside, @force_timer, tref)
        :ok

      _ ->
        :ok
    end
  end

  def cancel_force_open do
    case Room.get_state_by_id(@outside, @force_timer) do
      nil ->
        :ok

      tref ->
        :timer.cancel(tref)
        Room.delete_state_by_id(@outside, @force_timer)
        :ok
    end
  end

  @doc "300 秒后由 `:timer` 进程调用；仅当 `person_inside > 0` 才开门。"
  def force_open do
    Room.delete_state_by_id(@outside, @force_timer)

    if person_inside() > 0 do
      Room.delete_state_by_id(@inside, "person_inside")
      Room.set_exit(@outside, "east", @inside)
      Room.set_exit(@inside, "west", @outside)
      Room.tell_room(%Room{id: @inside}, @force_message)
      schedule_close_men()
    end

    :ok
  end

  @doc "10 秒后自动双向关门（带 `only_if_open` 守卫）。"
  def schedule_close_men do
    DynamicExit.close_after(
      @close_delay_ms,
      @outside,
      @close_timer,
      [
        {@outside, "east", @closed_message},
        {@inside, "west", @closed_message}
      ],
      only_if_open: true
    )
  end

  def person_inside do
    case Room.get_state_by_id(@inside, "person_inside") do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  def add_person_inside do
    Room.put_state_by_id(@inside, "person_inside", person_inside() + 1)
  end

  def remove_person_inside do
    remaining = person_inside() - 1

    if remaining <= 0 do
      Room.delete_state_by_id(@inside, "person_inside")
    else
      Room.put_state_by_id(@inside, "person_inside", remaining)
    end

    :ok
  end
end
