defmodule Kantele.World.FuzhouXiaoerAccept do
  @moduledoc """
  福州 荣城驿店小二 `accept_object/2`（`d/fuzhou/npc/xiaoer.c:47-60`）：

  ```c
  int accept_object(object who, object ob)
  {
      if (ob->query("money_id") && ob->value() >= 5000)
      {
              tell_object(who, "小二一哈腰，说道：多谢您老，客官请上楼歇息。\\n");
              who->set_temp("rent_paid",1);
              return 1;
      }
      return 0;
  }
  ```

  收下 >= 5000 文钱币，私有文案 + `rent_paid = 1` 写入赠予者 `meta.temp`
  （对应 `fuzhou:rongcheng` 的 `! me->query_temp('rent_paid') && dir == 'up'` 放行、
  `me->query_temp('rent_paid') && dir == 'west'` 拦阻，以及 `fuzhou:rongcheng2`
  `out` 离房清除）。不足或非钱币由后续 `accept` 规则拒收。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items

  @min_value 5000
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
