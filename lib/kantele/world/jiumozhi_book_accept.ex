defmodule Kantele.World.JiumozhiBookAccept do
  @moduledoc """
  鸠摩智收六脉神剑谱 `accept_object`（对应 LPC `kungfu/class/tianlongsi/jiumozhi.c:176-212`）。

  LPC 原文：

      int accept_object(object who, object ob)
      {
              object me;
              me = this_player();

              if (base_name(ob) != MIJI)
              {
                  command("say 你给我这个干啥？");
                  return -1;
              }

              if (me->query_skill("huoyan-dao", 1))
              {
                  command("say 我已经没什么可教给你了，还来凑什么热闹？");
                  return -1;
              }

              if (me->query("family/family_name") == "雪山派")
              {
                  me->add("skybook/tianlong/jiumozhi", 8);
                  command("say 原来是我雪山的后辈！");
              }

              if (me->add("skybook/tianlong/jiumozhi", 1 + random(6)) < 10)
              {
                  command("say 谢谢施主送来的六脉剑谱。");
                  command("heihei");
              }else
              {
                  command("haha");
                  tell_object(who, HIC "\\n鸠摩智同意传授你「火焰刀」。\\n" NOR);
                  me->set_skill("huoyan-dao", 10);
              }

              destruct(ob);
              return 1;
      }

  所有分支都依赖**玩家**状态（火焰刀等级 / 门派 / skybook 计数），而 NPC 进程
  看不到玩家元数据。因此本模块只把请求转发给赠与人进程，由
  `Kantele.Character.GiveEvent.jiumozhi_book_accepted/2` 逐分支执行
  （含拒收时物品留在玩家背包、接受时 destruct）。
  """

  alias Kalevala.Event

  import Kalevala.Character.Conn, only: [put_character: 2]

  def handle(conn, npc, item_instance, data, _from_name, _rule) do
    reply_to = Map.get(data, :reply_to)

    if is_pid(reply_to) do
      send(reply_to, %Event{
        from_pid: self(),
        topic: "jiumozhi/book_accepted",
        data: %{
          item_id: item_instance.item_id,
          instance_id: item_instance.id,
          to_id: npc.id,
          from_id: Map.get(data, :from_id),
          npc_name: npc.name,
          room_id: npc.room_id
        }
      })
    end

    put_character(conn, npc)
  end
end
