defmodule Kantele.World.NpcActions.VillageWangBihua do
  @moduledoc """
  d/village/npc/wang.c: do_bihua()（NPC 私有动词，`add_actions = ["bihua"]`）。

  LPC 逻辑：
    1. 纯命令 `bihua`，无参数
    2. marks/王2 未置 → 玩家未接受王小二比划挑战，提示并拦截
    3. marks/王2 已置 → 与王小二开战（NpcAttack.kill_ob），清 marks/王2

  王小二位于 village:temple2 房间，NpcActionDispatcher 会把本房间的
  `bihua` 动词路由至此 handler。
  """

  use Kantele.World.NpcAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.NpcActions.NpcAttack

  import Kalevala.Character.Conn, only: [put_character: 2]

  @no_challenge "你跟王小二素不相识，何出此言？\n"
  @start_fight "王小二冷哼一声，拔剑向你攻来！\n"

  @impl true
  def run(conn, %{verb: _verb, trailing: _trailing, room_id: room_id, npc: npc}) do
    character = current_char(conn)

    cond do
      not Helpers.flag?(character, "marks/王2") ->
        Helpers.render_to_player(conn, @no_challenge)
        conn

      is_nil(npc) ->
        Helpers.render_to_player(conn, "王小二不在这里。\n")
        conn

      true ->
        do_bihua(conn, room_id, character, npc)
    end
  end

  defp do_bihua(conn, room_id, character, npc) do
    # 广播开战文案
    conn1 = Helpers.broadcast_vision(conn, room_id, @start_fight)

    # 互相开战（LPC kill_ob 双向）
    NpcAttack.kill_ob(npc, character)

    # 清 marks/王2
    clear_mark(conn1, character)
  end

  defp clear_mark(conn, character) do
    temp = character.meta.temp || %{}
    new_temp = Map.delete(temp, "marks/王2")
    meta = %{character.meta | temp: new_temp}
    character = %{character | meta: meta}

    Kantele.Character.Records.save(character)
    put_character(conn, character)
  end

  defp current_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current_char(%{character: c}), do: c
end
