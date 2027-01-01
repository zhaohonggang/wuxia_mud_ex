defmodule Kantele.World.RoomActions.Chengdu.Guangchang.Get do
  @moduledoc """
  成都广场（`d/chengdu/guangchang.c`）的 `do_get`（`add_action("do_get", "get")`）。

  LPC 原文：

      int do_get(string arg)
      {
             object me = this_player();
             if (!arg) return 0;
             if (arg == "all") {
                     write("不要贪心，还是一样一样地拣吧！\\n");
                     return 1;
             }
             if (me->is_busy() || me->is_fighting()) {
                     write("你还是忙完了再说吧！\\n");
                     return 1;
             }
             if (me->query_temp("pick_gift")) {
                     write("你刚拣过了，等等再拣吧！\\n");
                     return 1;
             }
             me->set_temp("pick_gift", 1);
             call_out("clear_flag", 2, me);
             return 0;
      }

  LPC `return 0` 分支（正常拣取 / 空参数）放行全局 `get` 命令，对应
  EX 返回 `:not_handled`；置位 `pick_gift` 后 2 秒用 `trap/effect` 的
  `{:delete_temp, "pick_gift"}` 清理，等价 LPC `call_out("clear_flag", 2, me)`。
  """

  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "chengdu:guangchang"
  @flag "pick_gift"
  @cooldown_ms 2_000

  @msg_all "不要贪心，还是一样一样地拣吧！\n"
  @msg_busy "你还是忙完了再说吧！\n"
  @msg_cooldown "你刚拣过了，等等再拣吧！\n"

  @impl true
  def run(conn, %{verb: "get", trailing: arg, room_id: @room_id}) do
    cond do
      String.trim(arg) == "" ->
        :not_handled

      String.trim(arg) == "all" ->
        Common.render(conn, @msg_all)

      Common.busy_or_fighting?(Common.current(conn)) ->
        Common.render(conn, @msg_busy)

      Common.truthy?(Common.temp(Common.current(conn))[@flag]) ->
        Common.render(conn, @msg_cooldown)

      true ->
        arm_cooldown(conn)
    end
  end

  def run(_conn, _params), do: :not_handled

  # `:not_handled` 会丢弃 conn 上暂存的 update_character，故 set_temp 与
  # 2 秒后的 delete_temp 均通过 trap/effect 事件投递到玩家进程（等价 LPC
  # me->set_temp + call_out("clear_flag", 2, me)），随后放行全局 get。
  defp arm_cooldown(conn) do
    pid = Common.current(conn).pid
    send_effect(pid, {:set_temp, @flag, 1})
    schedule_clear_flag(pid)
    :not_handled
  end

  defp send_effect(pid, effect) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [effect]}
    })
  end

  defp send_effect(_pid, _effect), do: :ok

  defp schedule_clear_flag(pid) when is_pid(pid) do
    :timer.apply_after(@cooldown_ms, __MODULE__, :fire, [pid])
  end

  defp schedule_clear_flag(_pid), do: :ok

  def fire(pid) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:delete_temp, @flag}]}
    })

    :ok
  end

  def fire(_pid), do: :ok
end
