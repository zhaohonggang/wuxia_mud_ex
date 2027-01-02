defmodule Kantele.World.NpcInit.Baituo do
  @moduledoc """
  白驼山 NPC 的 `init()` 自动开战分支（LPC `d/baituo/npc/*.c`）。

  1. `shanzei2.c::init()`：任何 interactive 玩家进屋 → `call_out("kill_ob", 1, ob)`。
  2. `lingshe.c::init()`：`::init()`（SnakeInit 通用蛇毒/雄黄门）**且**
     `family/family_name != "欧阳世家" && !present("xiong huang", environment(ob))`
     → `call_out("kill_ob", 1, ob)`（注意雄黄查的是**房间**，不是玩家背包）。
  3. `snake.c::init()`：`::init()` **且**
     `family/family_name != "欧阳世家" && random(kar + per) < 30`
     → `call_out("kill_ob", 1, ob)`。

  全部经 `CallOut.schedule` 投回 NPC 进程，由 `kill_ob/3` 发双向
  `combat/start`，与 LPC `call_out("kill_ob", 1, ob)` 同相位。
  """

  alias Kantele.Character.Family
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActions.{CallOut, NpcAttack}
  alias Kantele.World.Room
  alias Kantele.World.SnakeInit

  @shanzei2_id "baituo:shanzei2"
  @lingshe_id "baituo:lingshe"
  @snake_id "baituo:snake"

  def init(npc, player, _conn) do
    cond do
      npc_id(npc) == @shanzei2_id ->
        schedule(npc, :shanzei2, player)
        :skip

      npc_id(npc) == @lingshe_id ->
        # ::init() 通用蛇类门
        SnakeInit.schedule(npc, NpcAttack.ref(player))
        # lingshe.c 自有分支：非欧阳世家 + 房间无雄黄
        if not ouyang_family?(player) and not xiong_huang_in_room?(player) do
          schedule(npc, :lingshe, player)
        end

        :skip

      npc_id(npc) == @snake_id ->
        SnakeInit.schedule(npc, NpcAttack.ref(player))
        # snake.c 自有分支：非欧阳世家 + random(kar+per) < 30
        if not ouyang_family?(player) and :rand.uniform(max(kar_plus_per(player), 1)) - 1 < 30 do
          schedule(npc, :snake, player)
        end

        :skip

      true ->
        :skip
    end
  end

  @doc "`call_out(\"kill_ob\", 1, ob)` 回调入口（由 NPC 进程执行）"
  def kill_ob(conn, _kind, player_ref) do
    NpcAttack.kill_ob(conn.character, player_ref)
    conn
  end

  defp schedule(npc, kind, player) do
    CallOut.schedule(npc, __MODULE__, :kill_ob, 1, [kind, NpcAttack.ref(player)])
  end

  defp npc_id(%{id: id}), do: id
  defp npc_id(_), do: nil

  defp ouyang_family?(%{meta: %{family: family}}) when is_map(family),
    do: Family.name(family) == "欧阳世家"

  defp ouyang_family?(%{meta: %{born_family: "欧阳世家"}}), do: true
  defp ouyang_family?(_), do: false

  # LPC `present("xiong huang", environment(ob))`：查房间内物品/角色。
  defp xiong_huang_in_room?(%{room_id: room_id}) when is_binary(room_id) do
    case Room.snapshot(room_id) do
      %{items: items, private: %{characters: chars}} ->
        Enum.any?(List.wrap(items) ++ List.wrap(chars), fn entry ->
          item_id = to_string(Map.get(entry, :item_id) || "")
          name = to_string(Map.get(entry, :name) || "")
          String.contains?(item_id, "xionghuang") or String.contains?(name, "雄黄")
        end)

      _ ->
        false
    end
  end

  defp xiong_huang_in_room?(_), do: false

  defp kar_plus_per(%{meta: %{stats: %Stats{} = stats}}) do
    (stats.kar || 0) + (stats.per || 0)
  end

  defp kar_plus_per(%{meta: %{stats: stats}}) when is_map(stats) do
    (Map.get(stats, :kar) || 0) + (Map.get(stats, :per) || 0)
  end

  defp kar_plus_per(_), do: 0
end
