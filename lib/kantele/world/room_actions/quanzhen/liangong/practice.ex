defmodule Kantele.World.RoomActions.Quanzhen.Liangong.Practice do
  @moduledoc """
  全真练功房（`d/quanzhen/liangong.c`）的 `do_strike`（`da`）与 `do_finger`（`ci`）。

  LPC 两支同构：

      c_skill = me->query_skill("<skill>", 1);
      message_vision(..., me);
      qi_cost = 25;
      if (me->query("qi") > qi_cost) {
          if (me->can_improve_skill("<skill>") && c_skill < 100) {
              me->improve_skill("<skill>", 1 + random(me->query("str")));
              tell_object(me, "你对「基本掌法/基本指法」有了新的领悟。\\n");
          }
          me->receive_damage("qi", qi_cost);
      }
      return 1;

  `Stats.skill/2` 取基础技能等级，`Stats.str/1` 取膂力，
  `LearnGate.can_improve_skill?/2` 对应 `can_improve_skill`，
  `Vitals.damage/3` 对应 `receive_damage("qi", ...)`。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{LearnGate, Records, SkillUpgrade, Stats, Vitals}
  alias Kantele.World.RoomActions.Helpers

  @qi_cost 25
  @skill_cap 100

  @strike_vision "{npc}蹲了一个马步，挥起一掌猛击向牛皮纸册。\n"
  @strike_insight "你对「基本掌法」有了新的领悟。\n"
  @finger_vision "{npc}伸指狠狠地点向沙袋，觉得指尖微微有些痛。\n"
  @finger_insight "你对「基本指法」有了新的领悟。\n"

  @impl true
  def run(conn, %{verb: verb, room_id: room_id}) do
    {skill, vision, insight} =
      case verb do
        "da" -> {"strike", @strike_vision, @strike_insight}
        "ci" -> {"finger", @finger_vision, @finger_insight}
        _ -> {nil, nil, nil}
      end

    if is_nil(skill) do
      :not_handled
    else
      character = Helpers.current(conn)
      vitals = character.meta.vitals || %Vitals{}
      stats = character.meta.stats || %Stats{}
      qi = vitals.qi || 0

      if qi > @qi_cost do
        c_skill = Stats.skill(stats, skill)
        add = 1 + random(Stats.str(stats))

        {stats, learned?} =
          if LearnGate.can_improve_skill?(stats, skill) and c_skill < @skill_cap,
            do: improve(stats, skill, add),
            else: {stats, false}

        vitals = Vitals.damage(vitals, :qi, @qi_cost)
        character = %{character | meta: %{character.meta | stats: stats, vitals: vitals}}
        Records.save(character)

        conn =
          conn
          |> put_character(character)
          |> Helpers.broadcast_vision(room_id, vision)

        if learned?, do: Helpers.render_to_player(conn, insight), else: conn
      else
        Helpers.broadcast_vision(conn, room_id, vision)
      end
    end
  end

  defp improve(stats, skill, add) do
    stats =
      Enum.reduce(1..add, stats, fn _, acc ->
        {acc2, _improved} = SkillUpgrade.improve(acc, skill)
        acc2
      end)

    {stats, true}
  end

  defp random(n) when is_integer(n) and n > 0, do: :rand.uniform(n) - 1
  defp random(_), do: 0
end
