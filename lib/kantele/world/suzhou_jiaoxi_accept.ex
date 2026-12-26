defmodule Kantele.World.SuzhouJiaoxiAccept do
  @moduledoc """
  苏州 老夫子 `accept_object/2`（`d/suzhou/npc/jiaoxi.c:37-47`）：

  ```c
  int accept_object(object who, object ob) {
      if (!(int)who->query_temp("mark/朱2")) who->set_temp("mark/朱2", 0);
      if (ob->query("money_id") && ob->value() >= 500) {
          message_vision("老夫子同意指点$N一些读书写字的问题。\n", who);
          who->add_temp("mark/朱2", ob->value() / 50);
          return 1;
      }
  }
  ```

  收下 >= 500 银两后按 `value / 50` 累加 `mark/朱2`，与
  `Kantele.SectMaster` 的 `suzhou_jiaoxi` recognize profile 逐次消耗 1 点配套。
  不足或非钱币拒收，不广播。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items
  alias Kantele.World.RoomActions.Helpers

  @min_value 500
  @marks_per_unit 50
  @mark_key "mark/朱2"
  @accept_msg "老夫子同意指点$N一些读书写字的问题。\n"

  def handle(conn, npc, item_instance, data, _from_name) do
    room_id = Map.get(data, :npc_room_id) || Map.get(npc, :room_id)
    amount = currency_value(item_instance)

    if amount >= @min_value do
      conn = Helpers.broadcast_vision(conn, room_id, @accept_msg)

      reply(data, %{
        ok: true,
        temp_add: %{@mark_key => div(amount, @marks_per_unit)}
      })

      conn
    else
      conn
    end
  end

  defp currency_value(%{item_id: item_id}) do
    case Items.get(item_id) do
      {:ok, item} when is_map(item) ->
        if KItem.is_currency?(item), do: KItem.currency_amount(item), else: 0

      _ ->
        0
    end
  end

  defp currency_value(_), do: 0

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

      _ ->
        :ok
    end
  end
end
