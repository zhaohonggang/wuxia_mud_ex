defmodule Kantele.World.RoomActions.Gumu.Zhengting.Sleep do
  @moduledoc """
  古墓正厅 `d/gumu/zhengting.c` 的 `do_sleep`（`add_action("do_sleep", "sleep")`）——
  寒玉床调息。

  LPC 门序（`d/gumu/zhengting.c:41-95`）：

      lvl_force = query_skill("force");
      if (is_busy())       -> tell_object(me, "你觉得现在内息未定……不敢继续调息。\\n");
      if (lvl_force > 100) {
          if (max_neili < 200)                 -> "你现在的内力修为太低无法抵御寒玉床的寒气……"
          if (max_neili > 2000 && family != "古墓派") -> "以你现在的内力修为再躺寒玉床已经没什么用了。"
          else if (max_neili > 4000)           -> 同上
          message_vision("\\n$N躺上了寒玉床，开始潜运内功……\\n", me);
          if (random(20) > 10 && max_neili < query_neili_limit()) {
              message_vision(... 精神健旺 ...);
              add("max_neili", 1);
              start_busy(1 + random(3));
              receive_damage("qi", lvl_force / 3 + random(lvl_force / 3));
          } else {
              message_vision(... 好象没什么长进 ...);
              start_busy(1);
              receive_damage("qi", 10 + random(10));
          }
      } else {
          message_vision("\\n$N躺上寒玉床，只觉得冰冷刺骨，‘啊’的一声狼狈不堪地跳了起来。\\n", me);
      }

  `query_neili_limit()` → `Kantele.Character.NeiliLimit.current/2`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.NeiliLimit
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @busy "你觉得现在内息未定，经脉隐隐还能感到真气冲荡，不敢继续调息。\n"
  @low_neili "你现在的内力修为太低无法抵御寒玉床的寒气，去练练再来吧。\n"
  @no_use "以你现在的内力修为再躺寒玉床已经没什么用了。\n"
  @lie_down "\n$N躺上了寒玉床，开始潜运内功，使内息遍行大小周天。\n"
  @gain "\n$N 调息完毕，只觉得精神健旺，内息充沛欲奔腾而出。\n"
  @no_gain "\n$N调息完毕，站起身来，提了提内力，好象没什么长进。\n"
  @cold "\n$N躺上寒玉床，只觉得冰冷刺骨，‘啊’的一声狼狈不堪地跳了起来。\n"

  @impl true
  def run(conn, %{room_id: room_id}) do
    do_sleep(conn, room_id, &:rand.uniform/1)
  end

  defp do_sleep(conn, room_id, roll) do
    character = current(conn)
    stats = character.meta.stats || Stats.new()
    vitals = character.meta.vitals || Vitals.new()
    combat = character.meta.combat || %Combat{}
    lvl_force = Stats.skill(stats, "force")
    max_neili = vitals.max_neili || 0

    cond do
      Combat.busy?(combat) ->
        Helpers.render_to_player(conn, @busy)

      lvl_force <= 100 ->
        Helpers.broadcast_vision(conn, room_id, @cold)

      max_neili < 200 ->
        Helpers.render_to_player(conn, @low_neili)

      (max_neili > 2000 and family_name(character) != "古墓派") or max_neili > 4000 ->
        Helpers.render_to_player(conn, @no_use)

      true ->
        conn = Helpers.broadcast_vision(conn, room_id, @lie_down)
        limit = NeiliLimit.current(stats, character)

        # LPC `random(20) > 10` 即 0..19 中取 11..19；`:rand.uniform(20)` 为 1..20。
        if roll.(20) - 1 > 10 and max_neili < limit do
          qi_cost = div(lvl_force, 3) + roll.(max(div(lvl_force, 3), 1)) - 1
          gain_vitals = %{vitals | max_neili: max_neili + 1}
          combat2 = Combat.start_busy(combat, 1 + roll.(3) - 1)

          character = %{
            character
            | meta: %{character.meta | vitals: gain_vitals, combat: combat2}
          }

          {:ok, character} = Damage.receive_damage(character, :qi, qi_cost)

          conn
          |> Helpers.broadcast_vision(room_id, @gain)
          |> put_character(character)
        else
          qi_cost = 10 + roll.(10) - 1
          combat2 = Combat.start_busy(combat, 1)
          character = %{character | meta: %{character.meta | combat: combat2}}
          {:ok, character} = Damage.receive_damage(character, :qi, qi_cost)

          conn
          |> Helpers.broadcast_vision(room_id, @no_gain)
          |> put_character(character)
        end
    end
  end

  defp family_name(character) do
    case Map.get(character.meta || %{}, :family) do
      family when is_map(family) -> Map.get(family, :name)
      family when is_binary(family) -> family
      _ -> nil
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
