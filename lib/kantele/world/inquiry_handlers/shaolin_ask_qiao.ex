defmodule Kantele.World.InquiryHandlers.ShaolinAskQiao do
  @moduledoc """
  少林打铁僧 `d/shaolin/npc/datie-seng.c::ask_qiao()`（`kind = "shaolin_ask_qiao"`）。

      if (this_player()->query_temp("marks/问过老乔"))
          command("say 哎呀，我真记不清楚！\\n");
      else
          command("say 老乔就住在少室山山脚下，好象是在东头…还是西头？看我这记性！\\n");
          this_player()->set_temp("marks/问过老乔", 1);
      end

  `set_temp` 写在提问者进程（不落盘，与 LPC 会话 temp 一致）；
  `command("say ...")` 由 `Kantele.World.NpcActions.Helpers.say/4` 广播到房间。
  UCL 可覆写 `mark` / `first` / `repeat`，缺省为 LPC 原文。
  """

  alias Kantele.World.NpcActions.Helpers

  @default_mark "marks/问过老乔"
  @default_first "老乔就住在少室山山脚下，好象是在东头…还是西头？看我这记性！"
  @default_repeat "哎呀，我真记不清楚！"

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    if Map.get(data, :asker_id) == character.id do
      mark = Map.get(config, "mark") || @default_mark
      room_id = Map.get(data, :npc_room_id)
      npc_name = Map.get(data, :npc_name)

      if Helpers.temp(conn, mark) in [nil, 0, false] do
        conn
        |> Helpers.put_temp(mark, 1)
        |> Helpers.say(room_id, npc_name, Map.get(config, "first") || @default_first)
      else
        Helpers.say(conn, room_id, npc_name, Map.get(config, "repeat") || @default_repeat)
      end
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
