defmodule Kantele.World.LiandanCaiyaoAccept do
  @moduledoc """
  炼丹房小童收草药 accept_object（对应 LPC `d/beijing/npc/liandan_tongzi.c`）。

  NPC 进程只把事件转交玩家进程；四道门、奖励与 `temp` 改写都在玩家侧
  `Kantele.Character.GiveEvent.liandan_caiyao/1` 完成（与 `HunterAccept` 同款）。
  """

  alias Kalevala.Event
  alias Kantele.Character.CommandView

  import Kalevala.Character.Conn, only: [put_character: 2, prompt: 4]

  def handle(conn, npc, item_instance, data, from_name) do
    send(Map.get(data, :reply_to), %Event{
      from_pid: self(),
      topic: "liandan/caiyao",
      data: %{
        item_id: item_instance.item_id,
        instance_id: item_instance.id,
        from_id: Map.get(data, :from_id),
        to_id: npc.id,
        from_name: from_name,
        room_id: Map.get(npc, :room_id)
      }
    })

    conn
    |> put_character(npc)
    |> prompt(CommandView, "prompt", %{})
  end
end
