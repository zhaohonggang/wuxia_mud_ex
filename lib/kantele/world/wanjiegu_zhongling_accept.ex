defmodule Kantele.World.WanjieguZhonglingAccept do
  @moduledoc """
  万劫谷钟灵 `accept_object`（`d/wanjiegu/npc/zhongling.c`）。

  LPC 原文：

      int accept_object(object who, object ob)
      {
          object *inv, sh;
          int i;

          inv = all_inventory(this_object());

          if (ob->name() == "闪电貂") {
              tell_object(who,"钟灵说道：谢谢你帮我找回了闪电貂！\\n");
              tell_object(who,"钟灵说道：下次你见到段誉时，告诉他我已经回家了。\\n");
              if(!sizeof(inv) )
                  for ( i=0; i< sizeof(inv); i++ )
                      if ( inv[i]->name() == "绣花鞋" ) {
                          destruct(inv[i]);
                          tell_object("who, 钟灵脱下一双绣花鞋。\\n");
                          sh = new("/t/wanjiegu/npc/obj/shoes2");
                          tell_object(who, "钟灵说道：这是我的一双绣花鞋，请你带给段誉。\\n");
                          sh->move(who);
                          return 1;
                      }
              return 1;
          }
          return 0;
      }

  ## 原版不可达分支（忠实保留，不发明行为）

  1. `if(!sizeof(inv))` 内 `for(i=0; i<sizeof(inv); i++)` 的 `sizeof(inv)` 恒为 0，
     循环体永不执行；且体内 `tell_object("who, 钟灵脱下一双绣花鞋。\\n")` 把字符串
     当对象传，本身也不合法。故「脱绣花鞋交给段誉」在原版不可达。
  2. 全 LPC 树没有任何名为「闪电貂」的物品定义，因此实际游戏中 `accept_object`
     命中分支也不可达；这里仍按原版名称判定实现，供数据补齐后直接生效。
  """

  alias Kalevala.Event

  @diao_name "闪电貂"
  @line1 "钟灵说道：谢谢你帮我找回了闪电貂！\n"
  @line2 "钟灵说道：下次你见到段誉时，告诉他我已经回家了。\n"

  def handle(conn, _npc, item_instance, data, _from_name) do
    reply_to = Map.get(data, :reply_to)

    if matches_diao?(item_instance) do
      if is_pid(reply_to) do
        send(reply_to, %Event{
          from_pid: self(),
          topic: "give_character_object/result",
          data: %{
            ok: true,
            instance_id: item_instance.id,
            message: @line1 <> @line2
          }
        })
      end

      conn
    else
      if is_pid(reply_to) do
        send(reply_to, %Event{
          from_pid: self(),
          topic: "give_character_object/result",
          data: %{ok: false, reason: "钟灵不肯要。"}
        })
      end

      conn
    end
  end

  defp matches_diao?(%{item_id: item_id}) do
    case Kantele.World.Items.get(item_id) do
      {:ok, item} -> Map.get(item, :name) == @diao_name
      _ -> false
    end
  end
end
