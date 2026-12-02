defmodule Kantele.World.WuduWeaponAccept do
  @moduledoc """
  何铁手 `accept_object`（`hetieshou.c:643-662`）：收回本门武器金蜈钩/软红蛛索。

  - 非本门武器 → “你给我这种东西干什么？”；
  - 玩家非教主嫡传（`family/master_id != NPC id`）→ 多谢交回；
  - 嫡传 → “很好，很好！”；
  - 命中即 `destruct(ob)`，物品不进入 NPC 背包。
  """

  alias Kalevala.Event
  alias Kantele.Character.CommandView

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

  # LPC `hetieshou.c:649-650` 只判两个 base_name：
  #   `base_name(ob) != JINWUGOU && base_name(ob) != ZHUSUO`
  # 即 `/clone/lonely/jinwugou` 与 `/clone/lonely/zhusuo`。
  #
  # `d/wudu/obj/jinfenggou.c` 也叫「金蜈钩」但**是另一件物品**（普通 SWORD，
  # init_sword(200)，没有 no_sell），LPC 里没有任何 NPC 收它 —— 早前把它一起
  # 收下是对 LPC 的放宽，此处收回。
  @weapon_ids ["clone_lib:jinwugou", "clone_lib:zhusuo"]

  def handle(conn, npc, item_instance, data, _from_name) do
    reply_to = Map.get(data, :reply_to)
    from_id = Map.get(data, :from_id)

    if item_instance.item_id in @weapon_ids do
      text =
        if Map.get(data, :from_master_id) != npc.id do
          "何铁手说道：多谢这位大侠将本门宝物交回。"
        else
          "何铁手说道：很好，很好！"
        end

      send(reply_to, %Event{
        topic: "give/result",
        data: %{
          ok: true,
          item_id: item_instance.item_id,
          instance_id: item_instance.id,
          to_id: npc.id,
          from_id: from_id
        }
      })

      conn
      |> put_character(npc)
      |> render(CommandView, "text", %{text: text <> "\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      reason = "何铁手说道：你给我这种东西干什么？"

      send(reply_to, %Event{
        topic: "give/result",
        data: %{
          ok: false,
          item_id: item_instance.item_id,
          instance_id: item_instance.id,
          to_id: npc.id,
          from_id: from_id,
          reason: reason
        }
      })

      conn
      |> put_character(npc)
      |> render(CommandView, "text", %{text: reason <> "\n"})
      |> prompt(CommandView, "prompt", %{})
    end
  end
end
