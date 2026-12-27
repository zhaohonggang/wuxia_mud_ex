defmodule Kantele.World.RoomActions.Heimuya.Up1.Float do
  @moduledoc """
  黑木崖日月坪（`d/heimuya/up1.c`）的 `do_float`（`add_action("float","do_float")` /
  `add_action("piao","do_float")`）。

  纵身跃上悬崖：需绝尘神法>=160 且 轻功>=160，内力>=100。不达标则原地
  叹了口气或提示内力不足。达标则移至 heimuya:shanya3。对应 LPC：

      if (me->query_skill("juechen-shenfa", 1) < 160 || me->query_skill("dodge", 1) < 160)
          message_vision("$N遥望山崖，沉思良久，叹了口气。\\n", me);
      if (me->query("neili") < 100)
          tell_object(me, "你的内力不够，还是休息一下再说吧。\\n");
      me->move(__DIR__"shanya3");
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  @self_room "heimuya:up1"
  @target_room "heimuya:shanya3"
  @juechen_shenfa_min 160
  @dodge_min 160
  @neili_min 100

  @msg_sigh "$N遥望山崖，沉思良久，叹了口气。\n"
  @msg_low_neili "你的内力不够，还是休息一下再说吧。\n"

  @impl true
  def run(conn, %{trailing: _arg, room_id: room_id}) do
    character = conn.character
    stats = character.meta.stats
    vitals = character.meta.vitals

    cond do
      Stats.skill(stats, "juechen-shenfa") < @juechen_shenfa_min or
          Stats.skill(stats, "dodge") < @dodge_min ->
        conn = Helpers.broadcast_vision(conn, room_id, @msg_sigh)
        conn

      vitals.neili < @neili_min ->
        conn = Helpers.render_to_player(conn, @msg_low_neili)
        conn

      true ->
        Helpers.move_to(conn, @target_room)
    end
  end
end
