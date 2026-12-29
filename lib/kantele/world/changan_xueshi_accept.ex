defmodule Kantele.World.ChanganXueshiAccept do
  @moduledoc """
  #66 国子监大学士李博渊 `accept_object/2`（`d/changan/npc/xueshi.c`）：

      if (! (int)who->query_temp("mark/李"))
          who->set_temp("mark/李", 0);
      if (ob->query("money_id") && ob->value() >= 10000)
      {
              message_vision("李博渊同意指点$N一些读书写字的问题。\n", who);
              who->add_temp("mark/李", ob->value() / 50);
              return 1;
      }

  收 >= 10000 铜钱学费后按 `div(amount, 50)` 累加 `mark/李`（LPC 整数除法），
  供 `recognize_apprentice` 消耗（每授一次减 1）。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items

  @min_value 10000
  @mark_key "mark/李"
  @accept_msg "李博渊同意指点你一些读书写字的问题。\n"

  def handle(_conn, _npc, item_instance, data, _from_name) do
    amount = currency_value(item_instance)

    if amount >= @min_value do
      reply(data, %{
        ok: true,
        instance_id: Map.get(item_instance, :id),
        message: @accept_msg,
        temp_add: %{@mark_key => div(amount, 50)}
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
