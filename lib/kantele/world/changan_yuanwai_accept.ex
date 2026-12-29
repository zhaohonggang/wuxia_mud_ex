defmodule Kantele.World.ChanganYuanwaiAccept do
  @moduledoc """
  #66 萧员外 `accept_object/2`（`d/changan/npc/yuanwai.c`）：收「家书」→ 发「龙凤玉佩」。

  LPC 原文（简化去 call_out 延时）：

      if (room->query("short") != "萧家大厅") return 0;
      if (ob->query("id") == "xin")
      {
          remove_call_out("read_letter");
          call_out("read_letter", 3, me, who, ob);   # destruct(ob) + 两段 vision
          call_out("send_to_fight", 3, me, who);     # 给玉佩 + 请托 vision
          return 1;
      }
      return 0;

  ## 移植要点

  - 房间门控：`room_id == "changan:xiaojiadt"`（LPC 的 `short == "萧家大厅"`）。
  - 物品：`changan:letter`（别名 `xin` / `letter`），命中即消费玩家背包中的实例。
  - LPC 两段 `call_out` 的读信/赠玉佩台词合并进回执 `message`，并立即发放
    `changan:yupei`（`grant_items` 由 `GiveEvent.result_character_object/2` 落包）。
  - 后续「带玉佩找湘湘 → 回萧家大厅」的救援链见
    `Kantele.World.RoomActions.Changan.Rescue`（由 `RoomItemInit` 进房钩子驱动）。
  """

  alias Kalevala.Event

  @letter_ids ["changan:letter", "changan:items.letter", "xin", "letter"]
  @room_id "changan:xiaojiadt"
  @yupei "changan:yupei"

  @message """
  萧员外看完信，不由得涕泪俱下。
  萧员外道：这些天我差人寻遍长安城，也没找到我那孩儿，原来竟被人拐卖到了青楼之中。

  萧员外对你道：若非这位大侠前来相告，我可能今生就见不到我的女儿了，这份恩德叫老夫如何报答啊！
  萧员外对你说道：还请这位大侠再帮帮忙，将我女儿搭救出来！

  萧员外从衣袋内取出一块玉佩交给你，道“这是我家传玉佩，湘湘见到会认得的！
  萧员外给你一块玉佩。
  """

  def handle(_conn, npc, item_instance, data, _from_name) do
    if Map.get(npc, :room_id) == @room_id and Map.get(item_instance, :item_id) in @letter_ids do
      reply(data, %{
        ok: true,
        instance_id: Map.get(item_instance, :id),
        message: @message,
        grant_items: [@yupei]
      })
    else
      reply(data, %{ok: false, reason: "萧员外摇了摇头，没有接过这封信。"})
    end

    :ok
  end

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

      _ ->
        :ok
    end
  end
end
