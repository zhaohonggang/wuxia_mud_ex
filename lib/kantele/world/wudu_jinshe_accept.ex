defmodule Kantele.World.WuduJinsheAccept do
  @moduledoc """
  齐云敖 `accept_object`（`qiyunao.c:158-189`）：龙涎香 → 金蛇毒液。

  - 非龙涎香 → 摇头拒绝；
  - `jinshe_count < 1` → sigh + “手头实在拿不出东西来”，仍收下龙涎香；
  - 否则发 `wudu:jinsheduye`、`jinshe_count - 1`、say 感谢。
  """

  alias Kalevala.Event
  alias Kantele.Character.CommandView
  alias Kantele.Character.Records

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

  def handle(conn, npc, item_instance, data, from_name) do
    reply_to = Map.get(data, :reply_to)
    from_id = Map.get(data, :from_id)

    if item_instance.item_id == "wudu:xiang" do
      count = Map.get(npc.meta.inquiry_state || %{}, "jinshe_count", 1) || 0

      {npc, texts} =
        if count < 1 do
          {npc, ["齐云敖叹了口气。", "齐云敖说道：本来我该谢你点什么的，可手头实在拿不出东西来。"]}
        else
          npc = %{
            npc
            | meta: %{
                npc.meta
                | inquiry_state: Map.put(npc.meta.inquiry_state || %{}, "jinshe_count", count - 1)
              }
          }

          send(reply_to, %Event{
            topic: "npc/give",
            data: %{npc_name: npc.name, item_id: "wudu:jinsheduye", asker_id: from_id}
          })

          {npc,
           [
             "齐云敖见是龙涎香，大喜道：这…这…就是龙涎香吗？真是太好了。",
             "齐云敖说道：本长老不能白收你的东西，这是一瓶金蛇毒液，送给你吧。",
             "齐云敖拿出金蛇毒液(jinshe duye)给你。"
           ]}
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

      Records.save(npc)

      conn
      |> put_character(npc)
      |> render(CommandView, "text", %{text: Enum.join(texts, "\n") <> "\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      reason = "齐云敖摇头道：这些破烂东西给我有什么用？"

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
