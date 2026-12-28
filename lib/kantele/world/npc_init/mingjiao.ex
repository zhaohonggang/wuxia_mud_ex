defmodule Kantele.World.NpcInit.Mingjiao do
  @moduledoc """
  明教 NPC `init()` 分支：

  - 五散人（彭莹玉/说不得/张中/周颠）：`interactive(this_player()) &&
    this_player()->query_temp("fighting")` 时立即 `COMBAT_D->do_attack` 并
    `add_temp("beat_count", 1)`。
  - 苗人巫士（`npc/miaozuwushi.c`）：`interactive && !is_fighting()` 时
    `call_out("greeting", 1, ob)`，1 秒后若玩家仍在同房间则 `kill <id>`。
  """

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.World.NpcActions.{CallOut, NpcAttack}

  @fighting_names ["彭莹玉", "说不得", "张中", "周颠"]
  @fighting_aliases [
    "peng yingyu",
    "peng",
    "yingyu",
    "shuo bude",
    "shuo",
    "bude",
    "zhang zhong",
    "zhang",
    "zhong",
    "zhou dian",
    "zhou",
    "dian"
  ]
  @wushi_names ["巫士", "wushi"]

  def fighting_npc?(npc) do
    name = Map.get(npc, :name)

    aliases =
      List.wrap(Map.get(Map.get(npc, :meta, %{}), :aliases) || []) |> Enum.map(&to_string/1)

    name in @fighting_names or Enum.any?(aliases, &(&1 in @fighting_aliases))
  end

  def wushi?(npc) do
    name = Map.get(npc, :name)

    aliases =
      List.wrap(Map.get(Map.get(npc, :meta, %{}), :aliases) || []) |> Enum.map(&to_string/1)

    name in @wushi_names or Enum.any?(aliases, &(&1 in @wushi_names))
  end

  def init(npc, player, _conn) do
    cond do
      fighting_npc?(npc) and fighting_temp?(player) ->
        NpcAttack.strike(npc, NpcAttack.ref(player))
        notify_effects(player, [{:add_temp, "beat_count", 1}])
        :skip

      wushi?(npc) and not npc_fighting?(npc) ->
        CallOut.schedule(npc, __MODULE__, :miaozu_greeting, 1, [
          NpcAttack.ref(npc),
          NpcAttack.ref(player)
        ])

        :skip

      true ->
        :skip
    end
  end

  @doc "LPC `miaozuwushi.c::greeting`：1 秒后玩家仍在同房间则开杀。"
  def miaozu_greeting(conn, _npc_ref, player_ref) do
    npc = conn.character

    if npc.room_id == Map.get(player_ref, :room_id) do
      NpcAttack.kill_ob(npc, player_ref)
    end

    conn
  end

  defp npc_fighting?(npc) do
    case Map.get(Map.get(npc, :meta, %{}), :combat) do
      %Combat{} = combat -> Combat.fighting?(combat)
      %{enemies: enemies} when is_list(enemies) -> enemies != []
      _ -> false
    end
  end

  defp fighting_temp?(player) do
    temp = Map.get(Map.get(player, :meta, %{}), :temp, %{}) || %{}
    value = Map.get(temp, "fighting") || Map.get(temp, :fighting)
    value not in [nil, false, 0]
  end

  defp notify_effects(player, effects) do
    if pid = Map.get(player, :pid) do
      send(pid, %Event{
        from_pid: self(),
        topic: "npc/init/effects",
        data: %{effects: effects}
      })
    end
  end
end
