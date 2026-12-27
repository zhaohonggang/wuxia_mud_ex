defmodule Kantele.World.HangzhouJiangongAccept do
  @moduledoc """
  #56 杭州监工 `accept_object/2`（`d/hangzhou/npc/jiangong.c:361-393`）：

  ```c
  int accept_object(object who, object ob)
  {
      int amount;
      if (!ob->query("money_id")) return 0;
      if ((amount = who->query("job/hz_cuprum_ore")) > 0) {
          amount = (amount + 99) / 100;
          if (ob->value() < amount * 10000) {
              message_vision(CYN "$N看了看$n递过来的钱，大喝道：“就这点？一边儿去！”\\n" NOR,
                             this_object(), who);
              return 0;
          }
          message_vision(CYN "$N鼻子哼了一声，接过" + ob->name() + NOR + CYN "，道：“算了，就不追究你了。”\\n" NOR,
                         this_object(), who);
          who->delete("job/hz_cuprum_ore");
      } else {
          message_vision(CYN "$N眉开眼笑，把" + ob->name() + NOR + CYN "接了过来，收入包囊，却不理会$n" + CYN "。\\n" NOR,
                         this_object(), who);
      }
      destruct(ob);
      return -1;
  }
  ```

  收钱币时按 `job/hz_cuprum_ore`（欠货数量）计价：每 100 斤需 1 两黄金
  （`amount * 10000` 文），不足则拒收并播「就这点？一边儿去！」；
  足额则清 `job/hz_cuprum_ore` 并播「算了，就不追究你了。」；
  无欠货时照收并播「眉开眼笑…却不理会$n」。非钱币走后续 `any accept=false` 拒收。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items
  alias Kantele.World.Room

  @gold_in_copper 10_000

  def handle(_conn, npc, item_instance, data, _from_name) do
    value = currency_value(item_instance)

    if value > 0 do
      debt = Map.get(data, :from_job_hz_cuprum_ore) || 0
      name = item_name(item_instance)
      who = Map.get(data, :from_name) || "你"
      room_id = Map.get(npc, :room_id)

      cond do
        debt > 0 and value < div(debt + 99, 100) * @gold_in_copper ->
          tell_room(room_id, "监工看了看#{who}递过来的钱，大喝道：“就这点？一边儿去！”\n")

          reply(data, %{
            ok: false,
            reason: "就这点？一边儿去！"
          })

        debt > 0 ->
          tell_room(room_id, "监工鼻子哼了一声，接过#{name}，道：“算了，就不追究你了。”\n")

          reply(data, %{
            ok: true,
            instance_id: Map.get(item_instance, :id),
            message: "",
            delete_marks: ["job/hz_cuprum_ore"]
          })

        true ->
          tell_room(room_id, "监工眉开眼笑，把#{name}接了过来，收入包囊，却不理会#{who}。\n")

          reply(data, %{
            ok: true,
            instance_id: Map.get(item_instance, :id),
            message: ""
          })
      end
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

  defp item_name(%{item_id: item_id}) do
    case Items.get(item_id) do
      {:ok, %{name: name}} when is_binary(name) -> name
      _ -> "钱"
    end
  end

  defp tell_room(room_id, text) when is_binary(room_id) do
    Room.tell_room(%{id: room_id}, text)
  rescue
    _ -> :ok
  end

  defp tell_room(_, _), do: :ok

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

      _ ->
        :ok
    end
  end
end
