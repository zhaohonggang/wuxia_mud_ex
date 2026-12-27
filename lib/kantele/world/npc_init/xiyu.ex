defmodule Kantele.World.NpcInit.Xiyu do
  @moduledoc """
  西域 NPC 的 `init()`（`d/xiyu/npc/bing.c`、`caihua.c`）。

  1. `bing.c::init()`：

         if (interactive(ob = this_player()) && (int)ob->query_condition("killer")) {
             remove_call_out("kill_ob");
             call_out("kill_ob", 1, ob);
         }

     带 `killer` 通缉条件的玩家进屋 1 拍后由官兵开战（无台词）。

  2. `caihua.c::init()` → `greeting(object me)`：

         if (myfam && myfam["family_name"] == "星宿派")
             command("say 我昨天从山下捉了个小妞来，水灵极了，就关在逍遥洞里。");
         me->set_temp("marks/花",0);

     问候台词已由 `Kantele.World.NpcGreeting.XiyuCaihua` 实现；本模块补齐
     每条进屋都执行的 `marks/花 = 0` 重置（原实现注明从略，因 #54 需要
     `marks/花` 作为 `xiyu:xxh6` 进洞门禁，必须完整落地）。
  """

  alias Kalevala.Event
  alias Kantele.World.NpcActions.{CallOut, NpcAttack}

  import Kalevala.Character.Conn

  @bing_ids ["xiyu:bing", "官兵", "guan bing", "guan", "bing"]
  @caihua_ids ["xiyu:caihua", "采花子", "caihua zi", "caihua", "zi"]

  def init(npc, player, conn) do
    cond do
      matches?(npc, @bing_ids) ->
        if killer?(conn, player) do
          CallOut.schedule(npc, __MODULE__, :kill_ob, 1, [player_ref(player)])
        end

        :skip

      matches?(npc, @caihua_ids) ->
        reset_flower_mark(player)
        :skip

      true ->
        :skip
    end
  end

  @doc "`call_out(\"kill_ob\", 1, ob)` 回调（官兵进程内）。"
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

  defp reset_flower_mark(%{pid: pid}) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:set_temp, "marks/花", 0}]}
    })
  end

  defp reset_flower_mark(_), do: :ok

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true

  defp matches?(%{id: id}, ids) when is_binary(id), do: id in ids
  defp matches?(%{name: name}, ids) when is_binary(name), do: name in ids
  defp matches?(_, _), do: false
end
