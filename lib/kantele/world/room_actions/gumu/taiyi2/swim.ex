defmodule Kantele.World.RoomActions.Gumu.Taiyi2.Swim do
  @moduledoc """
  古墓太乙池 `d/gumu/taiyi2.c` 的 `do_swim`（`add_action("do_swim", "swim")`）。

  LPC 原文：

      c_skill = me->query_skill("jinyan-gong", 1);
      if (me->query("qi") < 40) return notify_fail("你现在体力不支，没有力气游泳。\\n");
      me->receive_damage("qi", 20 + random(20));
      message_vision("$N在太乙池中划了划水，用力游了起来。\\n", me);
      if (c_skill < 1) return 1;
      if (me->can_improve_skill("jinyan-gong") && c_skill < 51)
              me->improve_skill("jinyan-gong", 1 + me->query_skill("jinyan-gong", 1) / 15);
      return 1;

  与 `gaibang/mishi/think.ex` 一致：LPC `improve_skill(skill, points)` 的
  `points`（1..4）按等价次数调用 `SkillUpgrade.improve/2`（每次 +1 级），
  且受 `LearnGate.can_improve_skill?/2` 收敛。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.LearnGate
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @skill "jinyan-gong"
  @too_weak "你现在体力不支，没有力气游泳。\n"
  @vision "$N在太乙池中划了划水，用力游了起来。\n"

  @impl true
  def run(conn, %{room_id: room_id}) do
    do_swim(conn, room_id, &:rand.uniform/1)
  end

  defp do_swim(conn, room_id, roll) do
    character = current(conn)
    stats = character.meta.stats || Stats.new()
    vitals = character.meta.vitals || Vitals.new()
    c_skill = Stats.skill(stats, @skill)

    if (vitals.qi || 0) < 40 do
      Helpers.render_to_player(conn, @too_weak)
    else
      qi_cost = 20 + roll.(20) - 1
      {:ok, character} = Damage.receive_damage(character, :qi, qi_cost)

      stats2 =
        if c_skill >= 1 and c_skill < 51 and LearnGate.can_improve_skill?(stats, @skill) do
          points = 1 + div(c_skill, 15)

          Enum.reduce(1..points, stats, fn _, acc ->
            {acc2, _improved} = SkillUpgrade.improve(acc, @skill)
            acc2
          end)
        else
          stats
        end

      conn
      |> Helpers.broadcast_vision(room_id, @vision)
      |> put_character(%{character | meta: %{character.meta | stats: stats2}})
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
