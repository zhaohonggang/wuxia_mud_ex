defmodule Kantele.World.JinhuaAccept do
  @moduledoc """
  白驼山金花 `accept_object`（`d/baituo/npc/jinhua.c`）。

  LPC 原文门序：

      if (!present(ob, who)) return notify_fail("你没有这件东西。\\n");
      if ((string)ob->query("id") != "xiuhua xie")
          return notify_fail(CYN "金花说道：你给我这个东西干嘛？\\n" NOR);
      if (query("gold_times") < 1)
          return notify_fail(CYN "金花说道：我已经有绣花鞋了。\\n" NOR);
      write(CYN "\\n金花双手捧着绣花鞋，泪如雨下道：娘，您还挂着女儿啊。\\n" NOR);
      message_sort(... "见笑了。我实在没什么东西报答你，不过我知道山贼头有个钱箱藏在床下。我这就搬出来给你。\\n", who);
      message_sort(HIY "\\n$N帮金花从床下搬出来一只钱箱，迫不及待地打开一看，里面竟然搁着一大堆白银。$N毫不客气地把白银装进衣服里。\\n\\n" NOR, who);
      obn = new("/clone/money/silver"); obn->set_amount(20); obn->move(who, 1);
      set("gold_times", 0);
      destruct(ob);
      return 1;

  `/clone/money/silver` `base_value = 100`，20 两 = 2000 铜钱。
  ex 侧金币直接落 `meta.coins`，绣花鞋实例由玩家进程经回执移除，
  `gold_times` 在金花自己的 `meta.env` 置 0。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.Records
  alias Kantele.World.RoomActions.Helpers

  @shoe_id "baituo:shoe"
  @wrong_item "金花说道：你给我这个东西干嘛？\n"
  @already_done "金花说道：我已经有绣花鞋了。\n"
  @cry_line "\n金花双手捧着绣花鞋，泪如雨下道：娘，您还挂着女儿啊。\n"
  @thanks_line "\n金花抹了把眼泪，不好意思道：这位{respect}见笑了。我实在没什么东西报答你，不过我知道山贼头有个钱箱藏在床下。我这就搬出来给你。\n"
  @chest_line "\n{name}帮金花从床下搬出来一只钱箱，迫不及待地打开一看，里面竟然搁着一大堆白银。{name}毫不客气地把白银装进衣服里。\n\n"
  @coins 2000

  def handle(conn, npc, item_instance, data, from_name) do
    room_id = Map.get(data, :npc_room_id) || Map.get(npc, :room_id)
    respect = Map.get(data, :respect) || "大侠"

    cond do
      item_instance.item_id != @shoe_id ->
        reject(conn, npc, room_id, data, @wrong_item)

      gold_times(npc) < 1 ->
        reject(conn, npc, room_id, data, @already_done)

      true ->
        accept(conn, npc, item_instance, data, room_id, from_name, respect)
    end
  end

  defp accept(conn, npc, item_instance, data, room_id, from_name, respect) do
    conn =
      conn
      |> Helpers.broadcast_vision(room_id, @cry_line)
      |> Helpers.broadcast_vision(
        room_id,
        String.replace(@thanks_line, "{respect}", respect)
      )
      |> Helpers.broadcast_vision(
        room_id,
        @chest_line
        |> String.replace("{name}", from_name)
        |> String.replace("$N", from_name)
      )

    updated_npc = set_gold_times(npc, 0)
    Records.save(updated_npc)
    conn = put_character(conn, updated_npc)

    if is_pid(Map.get(data, :reply_to)) do
      send(Map.get(data, :reply_to), %Event{
        from_pid: self(),
        topic: "give_character_object/result",
        data: %{
          ok: true,
          instance_id: item_instance.id,
          coins: @coins,
          message: "你帮金花从床下搬出钱箱，获得了二十两白银。\n"
        }
      })
    end

    conn
  end

  # LPC notify_fail 只回给给予者，不广播房间。
  defp reject(conn, npc, _room_id, data, text) do
    if is_pid(Map.get(data, :reply_to)) do
      send(Map.get(data, :reply_to), %Event{
        from_pid: self(),
        topic: "give_character_object/result",
        data: %{ok: false, reason: text}
      })
    end

    put_character(conn, npc)
  end

  defp gold_times(%{meta: %{env: env}}) when is_map(env) do
    Map.get(env, "gold_times", Map.get(env, :gold_times, 0)) || 0
  end

  defp gold_times(_), do: 0

  defp set_gold_times(%{meta: %{env: env}} = npc, value) when is_map(env) do
    env = Map.put(env, "gold_times", value)
    %{npc | meta: %{npc.meta | env: env}}
  end

  defp set_gold_times(npc, _value), do: npc
end
