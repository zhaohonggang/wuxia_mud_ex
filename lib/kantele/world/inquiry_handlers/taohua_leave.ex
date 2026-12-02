defmodule Kantele.World.InquiryHandlers.TaohuaLeave do
  @moduledoc """
  黄药师「离岛」——LPC `kungfu/class/taohua/huang.c:839-858` 的 `ask_leave/0`。

  LPC 原文（逐行对应）：

      mixed ask_leave()
      {
              object me;
              me = this_player();
              if (me->query("family/family_name") == "桃花岛")
              {
                      message_vision(CYN "$N" CYN "对$n" CYN "怒道：你既然入桃花岛"
                                     "门下，桃花阵就伤你不得，要离岛自己走到海边去"
                                     "！\\n" NOR, this_object(), me);
                      return 1;
              }

              command("hmm");
              message_vision(HIW "\\n$N" HIW "冷哼一声，挥手招来两个哑仆，将$n" HIW
                             "送了出去。\\n\\n" NOR, this_object(), me);
              me->move("/d/taohua/haitan");
              message_vision(HIW "\\n$N" HIW "跟随哑仆来到了海边。\\n\\n" NOR, me);
              return 1;
      }

  要点：

    * **桃花岛弟子** → 怒斥「你既然入桃花岛门下，桃花阵就伤你不得，要离岛自己走到海边去！」
      （房间广播，不传送）；
    * 其余玩家 → 冷哼一声 + 招哑仆送客的广播，玩家被传送到 `taohua:haitan`，
      到达后再广播「<玩家>跟随哑仆来到了海边。」。

  UCL 配置（`inquiries` 的 map 值）：

      value = {
        kind = "taohua_leave"
        target_room = "taohua:haitan"
        vision_name = "黄药师"
        family = "桃花岛"
      }
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Teleport
  alias Kantele.World.NpcActions.Helpers

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      Map.get(data, :asker_id) != character.id ->
        conn

      true ->
        run_for(conn, character, config, data)
    end
  end

  def run(conn, _config, _data), do: conn

  defp run_for(conn, character, config, data) do
    family = Map.get(config, "family") || "桃花岛"

    if Helpers.family_name(character) == family do
      # LPC: message_vision(CYN "$N对$n怒道：...", this_object(), me) —— 房间广播，不传送
      broadcast_room(
        conn,
        data,
        "#{npc_name(config, data)}对#{character.name || "你"}怒道：" <>
          "你既然入#{family}门下，桃花阵就伤你不得，要离岛自己走到海边去！\n"
      )
    else
      do_leave(conn, character, config, data)
    end
  end

  defp do_leave(conn, character, config, data) do
    target_room = Map.get(config, "target_room")
    npc = npc_name(config, data)
    player = character.name || "你"

    if is_binary(target_room) do
      conn
      # LPC `command("hmm")`：emote 表中无 hmm 定义（`data/emoted.o` 与源码均查无），
      # LPC 实为 no-op，故这里不广播，避免编造「哼了一声」。
      # LPC message_vision(HIW "\n$N冷哼一声，挥手招来两个哑仆，将$n送了出去。\n\n", this_object(), me)
      |> broadcast_room(data, "\n#{npc}冷哼一声，挥手招来两个哑仆，将#{player}送了出去。\n\n")
      # LPC me->move("/d/taohua/haitan")
      |> Teleport.teleport(target_room)
      # LPC message_vision(HIW "\n$N跟随哑仆来到了海边。\n\n", me) —— 此时 $N 是玩家
      |> broadcast_to_room(target_room, "\n#{player}跟随哑仆来到了海边。\n\n")
    else
      conn
    end
  end

  # ---- 广播 ----

  defp broadcast_room(conn, data, text) do
    case Map.get(data, :npc_room_id) do
      room_id when is_binary(room_id) -> Helpers.broadcast(conn, room_id, ensure_newline(text))
      _ -> reply(conn, text)
    end
  end

  defp broadcast_to_room(conn, room_id, text) when is_binary(room_id) and is_binary(text) do
    Helpers.broadcast(conn, room_id, ensure_newline(text))
  end

  defp broadcast_to_room(conn, _room_id, _text), do: conn

  defp npc_name(config, data),
    do: Map.get(config, "vision_name") || Map.get(data, :npc_name) || "黄药师"

  defp reply(conn, text) when is_binary(text) do
    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp reply(conn, _text), do: conn

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp ensure_newline(text) do
    if String.ends_with?(text, "\n"), do: text, else: text <> "\n"
  end
end
