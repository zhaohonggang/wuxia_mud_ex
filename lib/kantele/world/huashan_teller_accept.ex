defmodule Kantele.World.HuashanTellerAccept do
  @moduledoc """
  #64 华山李铁嘴 `accept_object/2`（`d/huashan/npc/teller.c:53-115`）。

  LPC 状态机由赠予者 `query_temp("marks/李"[234])` 与物品 `id`/`value()` 共同决定：

  * `id == "letter paper"`（即 `huashan:paper`）且 `marks/李` → 收纸并置
    `marks/李3 = 1`、`marks/李 = 0`：「造封信容易，先拿五十两银子来。」；
  * `id == "letter paper"` 且 `marks/李2` → 收纸并置 `marks/李4 = 1`、
    `marks/李2 = 0`：「伪造这封信可是关系重大啊，得多收五十两。」；
  * `value >= 5000`（50 两银）且 `marks/李4` → 发 `huashan:letter` 手信、
    清 `marks/李4`；
  * `value >= 5000` 且 `marks/李3` → 置 `marks/李4 = 1`、`marks/李3 = 0`；
  * `value >= 5000` 且 `marks/李` → 置 `marks/李2 = 1`、`marks/李 = 0`；
  * `value >= 5000` → 收下不知来由的银子；
  * `value >= 500`（5 两）→ 条幅写好了；
  * `value >= 50`（50 文）→ 信写完了；
  * 其余 → 拒收。

  由 `huashan.ucl` 的 `characters "teller"` 中 `{ kind = "huashan_teller" }`
  规则触发；临时标记经 `give_command` / `GiveRequestEvent` 随 `room/give`
  透传为 `from_temp_marks_li*`，结算结果通过 `give_character_object/result`
  回给赠予者进程（含 `temp_set` 与 `grant_items`）。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items
  alias Kantele.World.Room

  @paper_item "huashan:paper"
  @forged_letter "huashan:letter"

  @paper_need_money "李铁嘴对你说道：造封信容易，先拿五十两银子来。\n"
  @paper_need_more "李铁嘴皮笑肉不笑的对你说道：伪造这封信可是关系重大啊，得多收五十两。\n"
  @letter_done "李铁嘴对你说道：这封信是造好了，但{respect}要是出了事，千万别把我说出来呀。\n"
  @letter_say "李铁嘴给了{name}一封手信。\n"
  @money_need_sample "李铁嘴对你说道：你想伪造什么啊? 总得拿个样子来吧。\n"
  @money_thanks "李铁嘴一面急忙把钱收起来，一面笑嘻嘻说道：{respect}，这怎么敢当。\n"
  @banner_done "李铁嘴笑嘻嘻说道：条幅写好了，请您收起来吧，多谢关照。\n"
  @letter_write_done "李铁嘴笑嘻嘻说道：信写完了，您收好了，多谢关照。\n"

  def handle(_conn, npc, item_instance, data, _from_name) do
    data = Map.put(data, :given_instance_id, Map.get(item_instance, :id))
    value = item_value(item_instance)
    marks = marks_of(data)
    room_id = Map.get(data, :npc_room_id) || Map.get(npc, :room_id)
    respect = Map.get(data, :respect) || "客官"
    from_name = Map.get(data, :from_name) || "某人"

    cond do
      is_paper?(item_instance) and truthy?(marks["marks/李"]) ->
        accept(data, %{
          message: @paper_need_money,
          temp_set: %{"marks/李3" => 1, "marks/李" => 0}
        })

      is_paper?(item_instance) and truthy?(marks["marks/李2"]) ->
        accept(data, %{
          message: @paper_need_more,
          temp_set: %{"marks/李4" => 1, "marks/李2" => 0}
        })

      is_paper?(item_instance) ->
        decline(data, "李铁嘴摇摇头，不肯收下这张纸。")

      value >= 5000 and truthy?(marks["marks/李4"]) ->
        broadcast(room_id, String.replace(@letter_say, "{name}", from_name))

        accept(data, %{
          message: String.replace(@letter_done, "{respect}", respect),
          temp_set: %{"marks/李4" => 0},
          grant_items: [@forged_letter]
        })

      value >= 5000 and truthy?(marks["marks/李3"]) ->
        accept(data, %{
          message: @paper_need_more,
          temp_set: %{"marks/李4" => 1, "marks/李3" => 0}
        })

      value >= 5000 and truthy?(marks["marks/李"]) ->
        accept(data, %{
          message: @money_need_sample,
          temp_set: %{"marks/李2" => 1, "marks/李" => 0}
        })

      value >= 5000 ->
        broadcast(room_id, String.replace(@money_thanks, "{respect}", respect))
        accept(data, %{message: ""})

      value >= 500 ->
        broadcast(room_id, @banner_done)
        accept(data, %{message: ""})

      value >= 50 ->
        broadcast(room_id, @letter_write_done)
        accept(data, %{message: ""})

      true ->
        decline(data, "李铁嘴不肯要。")
    end
  end

  defp is_paper?(%{item_id: @paper_item}), do: true

  defp is_paper?(%{item_id: item_id}) when is_binary(item_id) do
    case Items.get(item_id) do
      {:ok, item} when is_map(item) ->
        "letter paper" in [Map.get(item, :id) | Map.get(item, :aliases) || []]

      _ ->
        false
    end
  end

  defp is_paper?(_), do: false

  defp marks_of(data) do
    %{
      "marks/李" => Map.get(data, :from_temp_marks_li) || 0,
      "marks/李2" => Map.get(data, :from_temp_marks_li2) || 0,
      "marks/李3" => Map.get(data, :from_temp_marks_li3) || 0,
      "marks/李4" => Map.get(data, :from_temp_marks_li4) || 0
    }
  end

  defp item_value(%{item_id: item_id} = instance) do
    case Items.get(item_id) do
      {:ok, item} when is_map(item) ->
        if KItem.is_currency?(item) do
          meta = instance.meta || %{}
          Map.get(meta, :amount) || Map.get(meta, "amount") || KItem.currency_amount(item)
        else
          Map.get(item.meta || %{}, "value") || Map.get(item.meta || %{}, :value) || 0
        end

      _ ->
        0
    end
  end

  defp item_value(_), do: 0

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true

  defp broadcast(room_id, text) when is_binary(room_id) and is_binary(text) and text != "" do
    Room.tell_room(%{id: room_id}, text)
  end

  defp broadcast(_, _), do: :ok

  defp accept(data, payload) do
    reply(
      data,
      Map.put(payload, :ok, true) |> Map.put(:instance_id, Map.get(data, :given_instance_id))
    )
  end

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
