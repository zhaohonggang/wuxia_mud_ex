defmodule Kantele.World.RoomActions.Xiaoyao.Shanthang.Order do
  @moduledoc """
  逍遥派酒家 `order` 动词处理器（LPC d/xiaoyao/shantang.c do_order/1）。

  LPC 原文：
      int do_order(string arg)
      {
          object me;
          object food;
          object water;

          me = this_player();

          if (arg)  return notify_fail(CYN "小二哥跑出来道：这样东西这里没有啊。\n" NOR);
          if (query("ricewater") > 0)
          {
              message_vision(CYN "小二哥连声答应，从内厅一溜烟跑出来。\n" HIY "不多"
                             "时，便端着一碗米饭和一碗水拿了给$N" HIY "。\n" NOR, me);
              food = new(__DIR__"obj/rice");
              water = new(__DIR__"obj/bowl");
              food->move(me);
              water->move(me);
              add("ricewater", -1);
          }
          else 
              message_vision(CYN "小二哥在内厅对$N" CYN "歉声道：吃的喝的都没了。\n" NOR, me);

          return 1; 
      }

  ex 中：注册为 shantang 房间动作（UCL actions = { order = "do_order" }），
  由 RoomActionDispatcher 在全局命令之前拦截。handler 检查玩家输入是否带 arg，
  带 arg 则提示没有此物；否则按房间 state `:ricewater` 计数发放米饭/水碗，
  计数归零则提示吃的喝的都没了。

  房间重置（LPC reset() 置 ricewater=5）：模块加载时启动周期性定时器
  （@on_load，每 5 分钟）将 ricewater 恢复为 5，对应 LPC reset() 周期。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @rice_item_id "xiaoyao.items.rice"
  @bowl_item_id "xiaoyao.items.bowl"
  @ricewater_key :ricewater
  @default_ricewater 5
  @shantang_room_id "xiaoyao:shantang"
  # 5 分钟重置一次，对应 LPC reset() 周期
  @reset_interval_ms 300_000

  @err_no_arg "小二哥跑出来道：这样东西这里没有啊。\n"
  @text_serve "小二哥连声答应，从内厅一溜烟跑出来。\n不多时，便端着一碗米饭和一碗水拿了给{npc}。\n"
  @text_sold_out "小二哥在内厅对{npc}歉声道：吃的喝的都没了。\n"

  @on_load :init_reset_timer

  @impl true
  def run(conn, %{verb: _verb, trailing: trailing, room_id: room_id}) do
    cond do
      has_arg?(trailing) ->
        Helpers.render_to_player(conn, @err_no_arg)

      true ->
        serve_order(conn, room_id)
    end
  end

  defp has_arg?(trailing) do
    is_binary(trailing) and String.trim(trailing) != ""
  end

  defp serve_order(conn, room_id) do
    ricewater = Room.get_state_by_id(room_id, @ricewater_key) || @default_ricewater

    cond do
      ricewater > 0 ->
        conn
        |> Helpers.broadcast_vision(room_id, @text_serve)
        |> Helpers.give_item(@rice_item_id)
        |> Helpers.give_item(@bowl_item_id)
        |> then(fn c ->
          Room.put_state_by_id(room_id, @ricewater_key, ricewater - 1)
          c
        end)

      true ->
        Helpers.broadcast_vision(conn, room_id, @text_sold_out)
    end
  end

  @doc "模块加载时启动周期性 reset 定时器，每隔 @reset_interval_ms 将 ricewater 恢复为 5。"
  def init_reset_timer do
    :timer.send_interval(@reset_interval_ms, __MODULE__, :reset_ricewater)
    :ok
  end

  @doc "LPC reset() 等价：将 shantang 房间 ricewater 重置为缺省值 5。"
  def reset_ricewater do
    case Room.put_state_by_id(@shantang_room_id, @ricewater_key, @default_ricewater) do
      :ok -> :ok
      # 房间未加载时静默忽略
      _error -> :ok
    end
  end
end
