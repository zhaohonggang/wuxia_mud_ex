defmodule Kantele.World.XiyuShaonvAccept do
  @moduledoc """
  维吾尔少女 `accept_object/2`（`d/xiyu/npc/shaonv.c`）：

  ```c
  int accept_object(object who, object ob)
  {
      if (ob->query("money_id") && ob->value() >= 5000) {
          tell_object(who, CYN "维吾尔少女忙说道：多谢您啦！请上楼歇息吧。\\n" NOR);
          who->set_temp("rent_paid",1);
          return 1;
      }
      return 0;
  }
  ```

  >= 5000 文钱币 → 私有文案 + 置 `rent_paid = 1`（对应 `xiyu:kedian` 上楼放行
  与 `xiyu:kedian3` 出房清除），其余物品拒收。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items

  @min_value 5000
  @temp_key "rent_paid"
  @accept_msg "维吾尔少女忙说道：多谢您啦！请上楼歇息吧。\n"

  def handle(_conn, _npc, item_instance, data, _from_name) do
    if currency_value(item_instance) >= @min_value do
      reply(data, %{
        ok: true,
        instance_id: Map.get(item_instance, :id),
        message: @accept_msg,
        temp_set: %{@temp_key => 1}
      })
    else
      reply(data, %{ok: false, reason: "维吾尔少女不肯要。"})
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
