defmodule Kantele.World.InquiryHandlers.BaituoZhangma do
  @moduledoc """
  白驼山张妈「金花」问询（`d/baituo/npc/zhangma.c::inquiry_hua`）。

  LPC 原文：

      message_vision(CYN "张妈说道：这位" + RANK_D->query_respect(me) +
                     CYN "，金花是我的亲闺女，去年上山割草就一去不回，也"
                     "不知是死是活。\\n" NOR, me);
      if (query_temp("shoe") == 0) {
          message_vision(CYN "张妈又道：今日我已经托人去寻找了，也不"
                         "知道怎么样了。\\n" NOR, me);
          return "唉…也不知道现在她到底怎么样了。";
      }
      message_vision(... "我这里有她落在草丛里的一只绣花鞋，"
                     "你要是找到她，就把鞋交给她，她会明白的。"
                     "张妈从怀里摸出一只绣花鞋交给你。\\n" NOR, me);
      obn = new("/d/baituo/obj/shoe"); obn->move(me, 1);
      set_temp("shoe", 0);
      return "请你无论如何要交到她手里。";

  UCL `inquiries["金花"] = { kind = "zhangma_hua" count = "shoe" }`，
  `inquiry_state["shoe"] = 1`；发放后经 `npc/inquiry_consume` 归零。
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4]

  alias Kantele.Character.CommandView
  alias Kantele.World.Items
  alias Kantele.World.NpcActions.Helpers

  @shoe_item "baituo:shoe"
  @intro "张妈说道：这位{respect}，金花是我的亲闺女，去年上山割草就一去不回，也不知是死是活。\n"
  @no_shoe "张妈又道：今日我已经托人去寻找了，也不知道怎么样了。\n"
  @no_shoe_reply "唉…也不知道现在她到底怎么样了。"
  @give_shoe "张妈又说道：我这里有她落在草丛里的一只绣花鞋，你要是找到她，就把鞋交给她，她会明白的。张妈从怀里摸出一只绣花鞋交给你。\n"
  @give_shoe_reply "请你无论如何要交到她手里。"

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    if Map.get(data, :asker_id) == character.id do
      room_id = Map.get(data, :npc_room_id)
      respect = Map.get(data, :respect) || "大侠"
      remaining = Map.get(data, :remaining, 0)
      count_key = Map.get(config, "count") || "shoe"

      conn =
        if is_binary(room_id) do
          Helpers.broadcast(conn, room_id, String.replace(@intro, "{respect}", respect))
        else
          conn
        end

      if is_integer(remaining) and remaining <= 0 do
        conn
        |> maybe_broadcast(room_id, @no_shoe)
        |> reply(@no_shoe_reply)
      else
        case Items.get(@shoe_item) do
          {:ok, _item} ->
            conn
            |> maybe_broadcast(room_id, @give_shoe)
            |> Helpers.give_item(@shoe_item)
            |> consume(data, count_key)
            |> reply(@give_shoe_reply)

          _ ->
            reply(conn, @no_shoe_reply)
        end
      end
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  defp maybe_broadcast(conn, room_id, text) when is_binary(room_id),
    do: Helpers.broadcast(conn, room_id, text)

  defp maybe_broadcast(conn, _room_id, _text), do: conn

  defp consume(conn, %{npc_pid: pid}, count_key) when is_pid(pid) and is_binary(count_key) do
    send(pid, %Kalevala.Event{
      from_pid: self(),
      topic: "npc/inquiry_consume",
      data: %{count_key: count_key}
    })

    conn
  end

  defp consume(conn, _data, _count_key), do: conn

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
