defmodule Kantele.World.RoomActions.Heimuya.Shanya3.Float do
  @moduledoc """
  黑木崖山崖（`d/heimuya/shanya3.c`）的 `do_float`（`add_action("float","do_float")` /
  `add_action("piao","do_float")`）。

  纵身跃上悬崖：需绝尘神法>=120 且 轻功>=120，内力>=100。不达标则原地
  叹了口气或提示内力不足。达标则移至 heimuya:up1。对应 LPC：

      if (me->query_skill("juechen-shenfa", 1) < 120 || me->query_skill("dodge", 1) < 120)
          message_vision("$N朝山崖下望去，沉思良久，叹了口气。\\n", me);
      if (me->query("neili") < 100)
          tell_object(me, "你的内力不够，还是休息一下再说吧。\\n");
      me->move(__DIR__"up1");
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  @self_room "heimuya:shanya3"
  @target_room "heimuya:up1"
  @juechen_shenfa_min 120
  @dodge_min 120
  @neili_min 100

  @msg_sigh "$N朝山崖下望去，沉思良久，叹了口气。\n"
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
