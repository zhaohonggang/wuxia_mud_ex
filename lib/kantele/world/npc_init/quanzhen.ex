defmodule Kantele.World.NpcInit.Quanzhen do
  @moduledoc """
  全真官兵 / 武将的 `init()`（`#57`：`d/quanzhen/npc/bing.c`、`wujiang.c`）。

  两处 LPC 原文完全一致：

      if (interactive(ob = this_player()) && (int)ob->query_condition("killer")) {
              remove_call_out("kill_ob");
              call_out("kill_ob", 1, ob);
      }

  带 `killer` 通缉条件的玩家进屋 1 拍后由官兵/武将发起开战（无台词）。
  """

  import Kalevala.Character.Conn

  alias Kantele.World.NpcActions.{CallOut, NpcAttack}

  @killer_ids [
    "quanzhen:bing",
    "quanzhen:wujiang",
    "官兵",
    "guan bing",
    "guan",
    "bing",
    "武将",
    "wu jiang",
    "wu",
    "jiang"
  ]

  def init(npc, player, conn) do
    if matches?(npc, @killer_ids) and killer?(conn, player) do
      CallOut.schedule(npc, __MODULE__, :kill_ob, 1, [player_ref(player)])
    end

    :skip
  end

  @doc "`call_out(\"kill_ob\", 1, ob)` 回调（NPC 进程内）。"
  def kill_ob(conn, _kind, nil), do: conn

  def kill_ob(conn, _kind, player_ref) do
    NpcAttack.kill_ob(conn.character, player_ref)
    conn
  end

  defp player_ref(%{pid: pid} = player) when is_pid(pid), do: NpcAttack.ref(player)
  defp player_ref(_), do: nil

  defp killer?(conn, player) do
    conds = get_session(conn, "conditions") || Map.get(player, :conditions) || %{}
    is_map(conds) and truthy?(Map.get(conds, "killer"))
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true

  defp matches?(%{id: id}, ids) when is_binary(id), do: id in ids
  defp matches?(%{name: name}, ids) when is_binary(name), do: name in ids
  defp matches?(_, _), do: false
end
