defmodule Kantele.World.RoomActions.Wudang.Guangchang.Float do
  @moduledoc """
  武当广场（`d/wudang/guangchang.c`）的 `do_float`（`add_action("float","do_flo
  at")` / `add_action("piao","do_float")`）。

  纵身跃起：需梯云纵>=120 且 轻功>=120，内力>=100。不达标则原地蹦哒或提示
  内力不足。对应 LPC：

      if (me->query_skill("tiyunzong", 1) < 120 || me->query_skill("dodge", 1) < 120)
          message_vision("$N跳了跳，原地蹦哒了一会儿。\\n", me);
      if (me->query("neili") < 100)
          tell_object(me, "你的内力不够，还是休息一下再说吧。\\n");
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  @self_room "wudang:guangchang"
  @tiyunzong_min 120
  @dodge_min 120
  @neili_min 100

  @msg_jump "$N跳了跳，原地蹦哒了一会儿。\n"
  @msg_low_neili "你的内力不够，还是休息一下再说吧。\n"

  @impl true
  def run(conn, %{trailing: _arg, room_id: room_id}) do
    character = conn.character
    stats = character.meta.stats
    vitals = character.meta.vitals

    cond do
      Stats.skill(stats, "tiyunzong") < @tiyunzong_min or
          Stats.skill(stats, "dodge") < @dodge_min ->
        Helpers.broadcast_vision(conn, room_id, @msg_jump)

      vitals.neili < @neili_min ->
        Helpers.render_to_player(conn, @msg_low_neili)

      true ->
        :ok
    end
  end
end
