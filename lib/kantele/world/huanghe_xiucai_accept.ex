defmodule Kantele.World.HuangheXiucaiAccept do
  @moduledoc """
  黄河 老秀才 `accept_object/2`（`d/huanghe/npc/xiucai.c:36-46`）：

  ```c
  int accept_object(object who, object ob) {
      if (!(int)who->query_temp("mark/朱"))
          who->set_temp("mark/朱", 0);
      if (ob->query("money_id") && ob->value() >= 5000) {
          message_vision("老秀才同意指点$N一些问题。\\n", who);
          who->add_temp("mark/朱", ob->value() / 250);
          return 1;
      }
      return 0;
  }
  ```

  收下 >= 5000 文钱币后按 `value / 250` 累加 `mark/朱`（与 `recognize_apprentice`
  的逐次消耗配套，见 `Kantele.SectMaster` 的 `huanghe_xiucai` profile）。
  不足 5000 或非钱币拒收，不广播。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items
  alias Kantele.World.RoomActions.Helpers

  @min_value 5000
  @marks_per_unit 250
  @mark_key "mark/朱"
  @accept_msg "老秀才同意指点$N一些问题。\n"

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
