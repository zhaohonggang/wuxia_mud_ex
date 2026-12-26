defmodule Kantele.World.HuangheMazeiAccept do
  @moduledoc """
  黄河 马贼 `accept_object/2`（`d/huanghe/npc/mazei.c:65-76`）：

  ```c
  int accept_object(object who, object ob) {
      if (ob->query("money_id") && ob->value() >= 5000) {
          say("马贼大喊一声：既然交了钱，就请马前过。\\n");
          ob->delete_temp("mazei");
          return 1;
      }
      say("马贼大怒：就这么点钱？\\n");
      return 0;
  }
  ```

  LPC 原文的 `ob->delete_temp("mazei")` 把标记删在钱币对象上而非玩家身上
  （明显笔误），导致交钱后重进房间仍会被 `init()` 追杀。本端口按意图在
  赠予者（玩家）身上清除 `mazei` temp；差额提示与广播文案照抄 LPC。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items
  alias Kantele.World.RoomActions.Helpers

  @min_value 5000
  @temp_key "mazei"
  @accept_msg "马贼大喊一声：既然交了钱，就请马前过。\n"
  @refuse_msg "马贼大怒：就这么点钱？\n"

  def handle(conn, npc, item_instance, data, _from_name) do
    room_id = Map.get(data, :npc_room_id) || Map.get(npc, :room_id)

    if currency_value(item_instance) >= @min_value do
      conn = Helpers.broadcast_vision(conn, room_id, @accept_msg)
      reply(data, %{ok: true, temp_delete: [@temp_key]})
      conn
    else
      Helpers.broadcast_vision(conn, room_id, @refuse_msg)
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
