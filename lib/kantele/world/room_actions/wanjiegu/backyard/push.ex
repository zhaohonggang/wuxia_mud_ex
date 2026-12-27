defmodule Kantele.World.RoomActions.Wanjiegu.Backyard.Push do
  @moduledoc """
  万劫谷后院（`d/wanjiegu/backyard.c`）的 `do_push` / `pushstone` /
  `check_trigger` / `reset`（`add_action("do_push", "push")`）。

  LPC 原文门序：

      if (me->is_busy()) { message_vision("你的上一个动作还没有完成！\\n", me); return 1; }
      if (!arg || arg=="") { write("你要干什么？\\n"); return 1; }
      if (arg == "rock") {
          if (me->query_str() < 25) { tell_object(me,"你的力气太小了，用点内力试试看！\\n"); return 1; }
          me->start_busy(2);
          message_vision(HIW "$N气运丹田，发内力推动大石头。\\n" NOR, me);
          call_out("pushstone", 2, me);
          me->stop_busy();
          check_trigger();
          return 1;
      }

  `pushstone(me)` 在 2 秒后判定 `me->query("neili") >= me->query("neili_factor")`，
  成功则播 `大石头动了一下。`、扣 `neili_factor` 内力、房间 `add("trigger", 1)`；
  失败则私发 `你的内力不够了，休息一会再推吧！`。

  `check_trigger()` 在 `trigger == 9 && !query("exits/north")` 时广播
  `大石终于被推开了，露出通向石屋的通道。`、开 `north -> wanjiegu:stone_room`、
  清 `trigger`；`reset()` 清 `trigger` 与 `exits/north`。

  ## 忠实保留的两处原版细节

  1. **全 LPC 树只有本文件查询 `neili_factor`，没有任何 `set("neili_factor", ...)`**，
     故原版 `query("neili_factor")` 恒为 0：`neili >= 0` 恒成立、扣 0 内力，
     「内力不够」分支在原版不可达。本实现读 `meta.env["neili_factor"]`（缺省 0），
     与原版一致；若日后数据补上该字段则自动生效。
  2. `do_push` 在 `call_out("pushstone", 2, me)` **之后**同步调用 `check_trigger()`，
     而 `pushstone` 自己不调 `check_trigger()`。因此第 9 次推的计数在 2 秒后才到 9，
     要第 10 次 `push rock` 才会真正打开北面通道 —— 这里保持相同相位。
     另 `start_busy(2)` 之后紧跟 `stop_busy()`，忙乱在本动词内立即清空。
  """

  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @room_id "wanjiegu:backyard"
  @target_room "wanjiegu:stone_room"
  @dir "north"
  @trigger_key "trigger"
  @required_trigger 9
  @min_str 25
  @delay_ms 2_000

  @busy_msg "你的上一个动作还没有完成！\n"
  @empty_msg "你要干什么？\n"
  @weak_msg "你的力气太小了，用点内力试试看！\n"
  @push_vision "$N气运丹田，发内力推动大石头。\n"
  @stone_moved "大石头动了一下。\n"
  @not_enough "你的内力不够了，休息一会再推吧！\n"
  @open_vision "大石终于被推开了，露出通向石屋的通道。\n"

  @impl true
  def run(conn, %{verb: "push", trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")
    character = Helpers.current(conn)

    cond do
      busy?(character) ->
        Helpers.broadcast_vision(conn, room_id, @busy_msg)

      arg == "" ->
        Helpers.render_to_player(conn, @empty_msg)

      arg != "rock" ->
        :not_handled

      Stats.query_str(stats_of(character)) < @min_str ->
        Helpers.render_to_player(conn, @weak_msg)

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, @push_vision)
        |> schedule_pushstone(room_id, character)
        |> check_trigger(room_id)
    end
  end

  def run(conn, _params), do: conn

  @doc "`call_out(\"pushstone\", 2, me)` 的延时回调（由 `:timer.apply_after` 在独立进程调用）。"
  def pushstone(pid, room_id, neili, cost) when is_pid(pid) do
    effects =
      if neili >= cost do
        Room.put_state_by_id(room_id, @trigger_key, trigger_count(room_id) + 1)
        [{:vision, @stone_moved}, {:add, :neili, -cost}]
      else
        [{:text, @not_enough}]
      end

    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: effects}
    })

    :ok
  end

  def pushstone(_pid, _room_id, _neili, _cost), do: :ok

  @doc "LPC `check_trigger()`：计数满 9 且北出口未开时开通道并清计数。"
  def check_trigger(conn, room_id \\ @room_id) do
    if trigger_count(room_id) == @required_trigger and not Room.has_exit_by_id?(room_id, @dir) do
      Room.set_exit(room_id, @dir, @target_room)
      Room.delete_state_by_id(room_id, @trigger_key)
      Helpers.broadcast_vision(conn, room_id, @open_vision)
    else
      conn
    end
  end

  @doc "LPC `reset()`：`delete(\"trigger\"); delete(\"exits/north\");`。"
  def reset(room_id \\ @room_id) do
    Room.delete_state_by_id(room_id, @trigger_key)
    Room.delete_exit(room_id, @dir)
    :ok
  end

  defp schedule_pushstone(conn, room_id, character) do
    cost = neili_factor(character)
    neili = Map.get(vitals_of(character), :neili, 0) || 0

    :timer.apply_after(@delay_ms, __MODULE__, :pushstone, [
      Map.get(character, :pid),
      room_id,
      neili,
      cost
    ])

    conn
  end

  defp trigger_count(room_id) do
    case Room.get_state_by_id(room_id, @trigger_key) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  defp busy?(%{meta: %{combat: %Combat{} = combat}}) do
    Combat.busy?(combat)
  end

  defp busy?(_), do: false

  defp stats_of(character), do: Map.get(Map.get(character, :meta) || %{}, :stats) || %{}
  defp vitals_of(character), do: Map.get(Map.get(character, :meta) || %{}, :vitals) || %{}

  # LPC `query("neili_factor")` 全树无 set，恒 0。
  defp neili_factor(%{meta: %{env: env}}) when is_map(env) do
    Map.get(env, "neili_factor", Map.get(env, :neili_factor, 0)) || 0
  end

  defp neili_factor(_), do: 0
end
