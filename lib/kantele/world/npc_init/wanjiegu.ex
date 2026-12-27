defmodule Kantele.World.NpcInit.Wanjiegu do
  @moduledoc """
  万劫谷 NPC 的 `init()`（`d/wanjiegu/npc/zhong.c`、`zhongling.c`）。

  1. `zhong.c::init()`：

         if( interactive(ob = this_player()) ) {
             message_vision("钟万仇对$N说道：想要救木婉清？你去死吧！\\n",ob);
             kill_ob(ob);
         }

     台词广播 + 由钟万仇自己向玩家发起双向 `combat/start`。
     经 `CallOut.schedule(..., 0, ...)` 投回 NPC 进程（与 LPC `init()` 内
     `kill_ob(ob)` 立即生效同相位）。

  2. `zhongling.c::init()`：

         if( interactive(ob = this_player()) ) {
             message_vision("钟灵对$N说道：快去救木姐姐，木姐姐被关在后面的石屋里！\\n",ob);
         }

     只有提示台词，不开战。
  """

  alias Kantele.World.NpcActions.{CallOut, NpcAttack}

  @zhong_ids ["wanjiegu:zhong", "钟万仇"]
  @zhongling_ids ["wanjiegu:zhongling", "钟灵"]

  @zhong_line "钟万仇对{name}说道：想要救木婉清？你去死吧！\n"
  @zhongling_line "钟灵对{name}说道：快去救木姐姐，木姐姐被关在后面的石屋里！\n"

  def init(npc, player, _conn) do
    cond do
      matches?(npc, @zhong_ids) ->
        CallOut.schedule(npc, __MODULE__, :kill_ob, 0, [player_ref(player)])
        {:vision, @zhong_line}

      matches?(npc, @zhongling_ids) ->
        {:vision, @zhongling_line}

      true ->
        :skip
    end
  end

  @doc "`call_out(\"kill_ob\", 0, ob)` 回调入口（由 NPC 进程执行）"
  def kill_ob(conn, _kind, nil), do: conn

  def kill_ob(conn, _kind, player_ref) do
    NpcAttack.kill_ob(conn.character, player_ref)
    conn
  end

  defp player_ref(%{pid: pid} = player) when is_pid(pid), do: NpcAttack.ref(player)
  defp player_ref(_), do: nil

  defp matches?(%{id: id}, ids) when is_binary(id), do: id in ids
  defp matches?(%{name: name}, ids) when is_binary(name), do: name in ids
  defp matches?(_, _), do: false
end
