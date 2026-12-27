defmodule Kantele.World.HangzhouXiaoerAccept do
  @moduledoc """
  #56 杭州天外天客店店小二 `accept_object/2`（`d/hangzhou/npc/xiaoer.c:46-59`）：

  ```c
  int accept_object(object who, object ob)
  {
      if (ob->query("money_id") && ob->value() >= 500)
      {
              tell_object(who, "小二一哈腰，说道：多谢您老，客官请上楼歇息。\\n");
              who->set_temp("rent_paid",1);
              return 1;
      }
      return 0;
  }
  ```

  收下 >= 500 文钱币，私有文案 + `rent_paid = 1` 写入赠予者 `meta.temp`
  （对应 `hangzhou:kedian` 的 `!rent_paid && up` / `rent_paid && west` 两道门，
  以及 `hangzhou:kedian3` 的 `out` 离房清除）。不足或非钱币由后续 `accept` 规则拒收。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items

  @min_value 500
  @temp_key "rent_paid"
  @accept_msg "小二一哈腰，说道：多谢您老，客官请上楼歇息。\n"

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

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

      _ ->
        :ok
    end
  end
end
