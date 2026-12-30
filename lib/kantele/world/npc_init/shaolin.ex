defmodule Kantele.World.NpcInit.Shaolin do
  @moduledoc """
  少林 `d/shaolin/npc/da-shou.c` 的 `init()` + `beat_faint()` 移植。

      void init() {
          ::init();
          if (interactive(ob = this_player()) && !is_fighting())
          {
              remove_call_out("beat_faint");
              call_out("beat_faint", 1, ob);
          }
      }
      void beat_faint(object ob) {
          if (!ob || environment(ob) != environment()) return;
          ob->unconcious();
          ob->move("/d/shaolin/jianyu");
      }

  NPC 进程 `init()` 经 `CallOut.schedule/5` 在 1 拍（1s）后回调本模块
  `beat_faint/2`；回调核对玩家仍在同房间后，向玩家进程投递 `npc/init/effects`
  事件 `[{:unconcious}, {:force_move, "shaolin:jianyu"}]`（NPC 不能直接改
  玩家内存）。`remove_call_out` 用 NPC 侧同一 `(module, function)` 去重近似：
  每个玩家进屋只排一次，同玩家重复进屋不叠加。
  """

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.World.NpcActions.{CallOut, NpcAttack}

  @da_shou "shaolin:da_shou"
  @jianyu "shaolin:jianyu"

  def init(npc, player, _conn) do
    cond do
      Map.get(npc, :id) != @da_shou ->
        :skip

      not interactive?(player) ->
        :skip

      fighting?(npc) ->
        :skip

      true ->
        CallOut.schedule(npc, __MODULE__, :beat_faint, 1, [NpcAttack.ref(player)])
        :skip
    end
  end

  @doc "`call_out(\"beat_faint\", 1, ob)` 的 1s 延时回调（NPC 进程）。"
  def beat_faint(conn, player) do
    npc = current(conn)

    if is_map(player) and Map.get(player, :room_id) == npc.room_id do
      notify_effects(player, [{:unconcious}, {:force_move, @jianyu}])
    end

    conn
  end

  defp interactive?(%{id: id, pid: pid}) when is_binary(id) and is_pid(pid),
    do: String.starts_with?(id, "player:")

  defp interactive?(_), do: false

  defp fighting?(%{meta: %{combat: %Combat{} = combat}}), do: Combat.fighting?(combat)
  defp fighting?(_), do: false

  defp notify_effects(%{pid: pid}, effects) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "npc/init/effects",
      data: %{effects: effects}
    })

    :ok
  end

  defp notify_effects(_, _), do: :ok

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
