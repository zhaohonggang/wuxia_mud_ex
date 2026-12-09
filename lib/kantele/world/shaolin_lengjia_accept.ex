defmodule Kantele.World.ShaolinLengjiaAccept do
  @moduledoc """
  觉远大师收「楞伽经」 accept_object（对应 LPC `kungfu/class/shaolin/jue-yuan.c` `accept_object`）。

  LPC 原文：

      int accept_object(object who, object ob)
      {
          if (ob->query("id") == "lengjia jing")
          {
              destruct(ob);  # 始终销毁经书
              if (who->query("can_learn/jiuyang-shengong/kunlun"))
              {
                  if (who->query("can_learn/jiuyang-shengong/shaolin"))
                  {
                      command("say 多谢，多谢。");
                      return 1;
                  } else
                      # ... set can_learn/jiuyang-shengong/shaolin, tell player,
                      # improve martial-cognize, return 1
              }
              # 未持 kunlun mark：仍收书但不置 shaolin mark，return 1
              return 1;
          }
          return 0;
      }

  本模块在 NPC 进程内执行（give_event `handle_accept_give` 呗中 `kind:"shaolin_lengjia"`
  规则时调用）。玩家侧 marks 只能在玩家进程修改，故发 `shaolin_lengjia/give`
  事件给玩家，由玩家侧 handler 置位 `can_learn/jiuyang-shengong/shaolin`。
  """

  alias Kalevala.Event
  alias Kantele.Character.CommandView

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

  def handle(conn, npc, item_instance, data, _from_name) do
    reply_to = Map.get(data, :reply_to)

    # 向玩家发送 shaolin_lengjia/give 事件，由玩家进程判定并置位 mark
    send(
      reply_to,
      %Event{
        from_pid: self(),
        topic: "shaolin_lengjia/give",
        data: %{
          item_id: item_instance.item_id,
          instance_id: item_instance.id,
          from_id: Map.get(data, :from_id),
          to_id: npc.id,
          npc_name: npc.name,
          room_id: npc.room_id
        }
      }
    )

    conn
    |> put_character(npc)
    |> render(CommandView, "text", %{
      text: "#{npc.name}接过「楞伽经」，翻了翻，满脸欢喜地对你道：施主宅心仁厚，日后必有大成，贫僧多谢了。\n"
    })
    |> prompt(CommandView, "prompt", %{})
  end
end
