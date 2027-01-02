defmodule Kantele.World.XieyanAccept do
  @moduledoc """
  谢烟客收「玄铁令」的 accept_object 等价实现（LPC d/motianya/npc/xieyan.c:68-82）。

  LPC 原文：

      int accept_object(object me, object ob)
      {
          if (ob->query("id") != "xuantie ling")
          {
              command("say 你给我这种东西干什么？");
              return 0;
          } else
          {
              command("say 很好，很好！");
              command("say 我这里有一套碧针清掌，是我晚年创下的绝学，可以传授予你。");
              me->set("can_learn/xieyanke/bizhen-qingzhang", 1);
              destruct(ob);
              return -1;
          }
      }

  ex 侧：由 `Kantele.Character.GiveEvent.handle_accept_give/4` 在谢烟客进程里调用。
  - 物品非 xuantie ling → 拒收，房间广播谢烟客拒绝台词，向给于者回执 ok:false
  - 物品是 xuantie ling → 房间广播接受台词，向给于者发 `give_character_object/result`
    事件（ok:true, instance_id, can_learn_set），由玩家进程落地：
      * 从背包移除玄铁令实例（等价 LPC destruct(ob)）
      * 置位 can_learn/xieyanke/bizhen-qingzhang 标记
  """
  alias Kalevala.Event
  alias Kantele.World.RoomActions.Helpers

  @xuantie_ling_id "misc/xuantie-ling"
  @can_learn_key "can_learn/xieyanke/bizhen-qingzhang"

  @reject_msg "你给我这种东西干什么？"
  @accept_msg_1 "很好，很好！"
  @accept_msg_2 "我这里有一套碧针清掌，是我晚年创下的绝学，可以传授予你。"

  @doc """
  入口：由 GiveEvent.handle_accept_give/4 在谢烟客进程里调用。

  `data` 需包含：from_id, from_name, reply_to。
  """
  def handle(conn, _npc, item_instance, data, _rule \\ nil) do
    reply_to = Map.get(data, :reply_to)
    instance_id = item_instance.id

    cond do
      item_instance.item_id != @xuantie_ling_id ->
        # 拒收：房间广播拒绝台词 + 向给于者回执 ok:false
        conn = broadcast_say(conn, @reject_msg)
        send_reject(reply_to, instance_id)
        conn

      true ->
        # 收下：房间广播接受台词 + 向给于者发 give_character_object/result
        conn = broadcast_say(conn, @accept_msg_1)
        conn = broadcast_say(conn, @accept_msg_2)

        send(
          reply_to,
          %Event{
            from_pid: self(),
            topic: "give_character_object/result",
            data: %{
              ok: true,
              instance_id: instance_id,
              can_learn_set: %{@can_learn_key => 1},
              message: "你把玄铁令交给了谢烟客。\n"
            }
          }
        )

        conn
    end
  end

  defp broadcast_say(conn, text) do
    Helpers.broadcast_vision(conn, "motianya:mtdating", "谢烟客说道：#{text}\n")
  end

  defp send_reject(reply_to, instance_id) when is_pid(reply_to) do
    send(reply_to, %Event{
      from_pid: self(),
      topic: "give_character_object/result",
      data: %{
        ok: false,
        instance_id: instance_id,
        reason: "谢烟客不肯收下。"
      }
    })

    :ok
  end

  defp send_reject(_reply_to, _instance_id), do: :ok
end
