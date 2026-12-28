defmodule Kantele.World.RoomActions.Wudu.TaohuaFall do
  @moduledoc """
  #65 `d/wudu/taohua.c::fall_down` 的延时回调（1 秒后昏倒）。

  LPC：

      remove_call_out("fall_down");
      call_out("fall_down", 1, who, environment(who));
      ...
      void fall_down(object who, object where)
      {
              who->move(where);
              this_player()->unconcious();
      }

  EX 侧通过 `:timer.apply_after/4` 在独立进程里向角色 pid 投递 `trap/effect`
  事件（`{:faint}` → `Damage.unconcious/1`），等价于 LPC 的 `unconcious()`。
  `who->move(where)` 是原地移动（玩家被 valid_leave 拦下，仍在 where），
  因此只需附带 `{:force_move, room_id}` 保持语义一致。
  """

  alias Kalevala.Event

  @delay_ms 1000

  def schedule(pid, room_id) when is_pid(pid) and is_binary(room_id) do
    :timer.apply_after(@delay_ms, __MODULE__, :fire, [pid, room_id])
  end

  def schedule(_pid, _room_id), do: :ok

  def schedule(_pid, _room_id), do: :ok

  @doc "`:timer.apply_after/4` 回调：向角色进程投递昏倒效果。"
  def fire(pid, room_id) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:force_move, room_id}, {:faint}]}
    })
  end

  def fire(_pid, _room_id), do: :ok
end
