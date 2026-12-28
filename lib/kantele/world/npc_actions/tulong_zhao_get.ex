defmodule Kantele.World.NpcActions.TulongZhaoGet do
  @moduledoc """
  赵敏 `do_get`（`d/tulong/yitian/npc/zhao.c:87-110`，`tulong:was_lou4` 剑架）。

  LPC 原文：

      if (sscanf(arg, "%s from %s", what, where) != 2) return 0;
      if (where == "shelf")
      {
              message_vision(CYN "\n赵敏喝道：无耻贼子，休得无理！\n" NOR, obj);
              message_vision(CYN "\n赵敏轻声哼了声，道：要想得到倚天剑也可以，但是首先"
                                 "得比赢(bi)我的手下！\n" NOR, obj);
              return 1;
      }
      return 0;

  「拿倚天剑」必须先过阿大/阿二/阿三/何太冲四关（`bi`），故此处只播两句
  台词并拦截 `get`；其它 `from` 目标 `return 0` 放行全局 `get`。
  """

  use Kantele.World.NpcAction

  alias Kantele.World.RoomActions.Helpers

  @lines [
    "\n赵敏喝道：无耻贼子，休得无理！\n",
    "\n赵敏轻声哼了声，道：要想得到倚天剑也可以，但是首先得比赢(bi)我的手下！\n"
  ]

  @impl true
  def run(conn, %{verb: "get", trailing: trailing, room_id: room_id}) do
    case parse_from(trailing) do
      {_what, "shelf"} ->
        Enum.reduce(@lines, conn, fn line, acc ->
          Helpers.broadcast_vision(acc, room_id, line)
        end)

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp parse_from(trailing) when is_binary(trailing) do
    case Regex.run(~r/^\s*(.+?)\s+from\s+(\S+)\s*$/u, trailing) do
      [_, what, where] -> {String.trim(what), where}
      _ -> nil
    end
  end

  defp parse_from(_), do: nil
end
