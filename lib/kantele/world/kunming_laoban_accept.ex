defmodule Kantele.World.KunmingLaobanAccept do
  @moduledoc """
  昆明 元财 `accept_object/2`（`d/kunming/npc/laoban.c:21-32`）：

  ```c
  int accept_object(object who, object ob)
  {
      if (ob->query("money_id") && ob->value() >= 5000)
      {
          tell_object(who, CYN "元财一哈腰，说道：多谢客官，楼上请。\n" NOR);
          who->set_temp("rent_paid",1);
          return 1;
      }
      return 0;
  }
  ```

  收下 >= 5000 文钱币，私有文案 + 写 `rent_paid = 1` 到赠予者 `meta.temp`
  （对应 `Kantele.World.Trap.KunmingKedian` 的上楼放行与
  `Kantele.World.RoomLeaveHandlers` 下楼清除）。不足或非钱币拒收，不广播。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items

  @min_value 5000
  @temp_key "rent_paid"
  @accept_msg "元财一哈腰，说道：多谢客官，楼上请。\n"

  def handle(_conn, _npc, item_instance, data, _from_name) do
    if currency_value(item_instance) >= @min_value do
      reply(data, %{
        ok: true,
        instance_id: Map.get(item_instance, :id),
        message: @accept_msg,
        temp_set: %{@temp_key => 1}
      })
    end

    :ok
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
