defmodule Kantele.World.RoomActions.Lingxiao.Water.Dive do
  @moduledoc """
  `d/lingxiao/water.c` 的 `do_dive`（`actions = { dive = "do_dive" }`）。

  LPC 原文：

      int do_dive(string arg)
      {
          object me = this_player();

          if ((arg != "quan") || ! arg)
              return notify_fail("你要往哪里潜？\n");

          message_vision(HIY "$N" HIY "只觉压力越来越大，立即强运内力，奋力支持，继续向下潜去……\n\n" NOR +
                         HIC "只听水中哗啦一声，就平静下来了。\n" NOR, me);

          if ((int)me->query_skill("force") < 100)
              message_vision(HIR "$N" HIY "刚下水不久，发现愈往下潜，水压愈大，再也忍受不住，猛地窜了上来。\n" NOR, me);

          return 1;
      }

  - arg != "quan" → notify_fail「你要往哪里潜？」
  - 否则 → 广播压力增大、继续潜下的文案
  - force < 100 → 额外广播寒气逼人、被迫浮出水面的文案
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  @target "quan"
  @dive_msg "{npc}只觉压力越来越大，立即强运内力，奋力支持，继续向下潜去……\n\n" <>
              "只听水中哗啦一声，就平静下来了。\n"
  @surface_msg "{npc}刚下水不久，发现愈往下潜，水压愈大，再也忍受不住，猛地窜了上来。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg)

    cond do
      arg != @target ->
        Helpers.render_to_player(conn, "你要往哪里潜？\n")

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, @dive_msg)
        |> maybe_surface(room_id)
    end
  end

  defp maybe_surface(conn, room_id) do
    char = current(conn)
    force = Stats.skill(char.meta.stats, "force")

    if force < 100 do
      Helpers.broadcast_vision(conn, room_id, @surface_msg)
    else
      conn
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
