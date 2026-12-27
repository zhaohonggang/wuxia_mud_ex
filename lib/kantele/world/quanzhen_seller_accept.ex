defmodule Kantele.World.QuanzhenSellerAccept do
  @moduledoc """
  #57 全真小贩 `accept_object/2`（`d/quanzhen/npc/seller.c:66-101`）：

  ```c
  if (! ob->query("money_id")) { write("小贩诧异地说道：你给我这个干什么？\\n"); return 0; }
  if (query("count") < 1) { write("小贩抱歉地说道：实在对不住，现在我手里也没货了？\\n"); return 0; }
  if (! who->query_temp("tmark/药")) { write("小贩疑惑地说道：我又不是乞丐，你没事给我钱干嘛？\\n"); return 0; }
  if (ob->value() < 10000) { write("小贩阴笑着说道：嘿嘿，给我这么多钱哪。\\n"); return 0; }
  obj = new(__DIR__"obj/shouwu");
  obj->move(this_object());
  add("count", -1);
  command("give he shouwu to " + who->query("id"));
  write("小贩说道：既然您出得起价钱，这味药可就归您了。\\n");
  return 1;
  ```

  非钱币由 `accept` 规则的 `{ kind = "any" accept = false }` 拒收；
  这里按原版顺序判库存（`room state "quanzhen_seller/count"`，初始 3）、
  玩家 `tmark/药` 临时标记、以及钱币面值 >= 10000（1 两黄金），
  成功则扣库存并发 `quanzhen:shouwu` 给赠予者。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items
  alias Kantele.World.Room

  @min_value 10_000
  @tmark "tmark/药"
  @count_key "quanzhen_seller/count"
  @initial_count 3
  @shouwu "quanzhen:shouwu"

  @not_money "小贩诧异地说道：你给我这个干什么？"
  @no_stock "小贩抱歉地说道：实在对不住，现在我手里也没货了？"
  @no_tmark "小贩疑惑地说道：我又不是乞丐，你没事给我钱干嘛？"
  @too_cheap "小贩阴笑着说道：嘿嘿，给我这么多钱哪。"
  @success "小贩说道：既然您出得起价钱，这味药可就归您了。\n"

  def handle(_conn, npc, item_instance, data, _from_name) do
    room_id = Map.get(npc, :room_id)
    count = Room.get_state_by_id(room_id, @count_key)

    count = if is_integer(count), do: count, else: @initial_count

    cond do
      currency_value(item_instance) <= 0 ->
        decline(data, @not_money)

      count < 1 ->
        decline(data, @no_stock)

      !truthy?(Map.get(data, :from_temp_tmark_yao)) ->
        decline(data, @no_tmark)

      currency_value(item_instance) < @min_value ->
        decline(data, @too_cheap)

      true ->
        Room.put_state_by_id(room_id, @count_key, count - 1)

        reply(data, %{
          ok: true,
          instance_id: Map.get(item_instance, :id),
          message: @success,
          grant_items: [@shouwu]
        })
    end
  end

  defp currency_value(%{item_id: item_id} = instance) do
    case Items.get(item_id) do
      {:ok, item} when is_map(item) ->
        if KItem.is_currency?(item) do
          Map.get(instance.meta || %{}, :amount) ||
            Map.get(instance.meta || %{}, "amount") ||
            KItem.currency_amount(item)
        else
          0
        end

      _ ->
        0
    end
  end

  defp currency_value(_), do: 0

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true

  defp decline(data, reason), do: reply(data, %{ok: false, reason: reason})

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

      _ ->
        :ok
    end
  end
end
