defmodule Kantele.World.RoomActions.Wudang.Cangjingge.Jingxiu do
  @moduledoc """
  武当藏经阁（`d/wudang/cangjingge.c`）的 `do_jingxiu`（`add_action("jingxiu","do_jingxiu")`）。

  道士静修参悟，提升「太教」技能。对应 LPC `jingxiu()` / `do_jingxiu()`：

      if (me->is_busy()) return notify_fail("你正忙着呢！\\n");
      if (me->is_fighting()) return notify_fail("战斗中怎么静修？\\n");
      if (me->query("jing") < me->query("max_jing") * 7 / 10)
          return notify_fail("你精神不济，无法定心静修。\\n");
      if (me->query_skill("taoism", 1) < 250)
          return notify_fail("你的太教还不够深厚，难以通过静修参悟。\\n");
      if (! arg || ! sscanf(arg, "%d", cost)) cost = 100;
      if (cost >= me->query("potential") - me->query("learned_points"))
          return notify_fail("你的潜能不足以支撑此次静修。\\n");
      if (cost < 100) cost = 100;

      me->add_temp("potential_cost", -cost);
      me->receive_damage("jing", 40 + random(10));
      me->improve_skill("taoism", 5 + random(int));
      me->start_busy(1 + random(3));

  注：LPC `me->query("potential") - me->query("learned_points")` 映射为
  角色 meta 上的 potential/learned_points 字段（由 `Stats` / `Vitals` 读取）；
  本模块按既有 `Kantele.Character.JingxiuCommand` 的少林静修模式移植，
  改为武当门派 + 太教技能。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  import Kalevala.Character.Conn, only: [put_character: 2, prompt: 4]

  @self_room "wudang:cangjingge"

  @what_busy "你正忙着呢！\n"
  @what_fighting "战斗中怎么静修？\n"
  @what_low_jing "你精神不济，无法定心静修。\n"
  @what_low_taoism "你的太教还不够深厚，难以通过静修参悟。\n"
  @what_potential_insufficient "你的潜能不足以支撑此次静修。\n"
  @what_gain "你对太教心法有所心得。\n"

  @min_cost 100
  @default_cost 100

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    character = conn.character
    vitals = character.meta.vitals
    stats = character.meta.stats

    cond do
      not wudang?(character) ->
        Helpers.render_to_player(conn, "此处仅供武当门人静修。\n")

      Combat.fighting?(character.meta.combat) ->
        Helpers.render_to_player(conn, @what_fighting)

      Combat.busy?(character.meta.combat) ->
        Helpers.render_to_player(conn, @what_busy)

      vitals.jing < max_jing(character) * 7 / 10 ->
        Helpers.render_to_player(conn, @what_low_jing)

      Stats.skill(stats, "taoism") < 250 ->
        Helpers.render_to_player(conn, @what_low_taoism)

      true ->
        do_jingxiu(conn, character, vitals, stats, arg)
    end
  end

  defp wudang?(character) do
    family = character.meta.family
    is_map(family) and Map.get(family, :name) == "武当派"
  end

  defp max_jing(character) do
    Map.get(character.meta.vitals, :max_jing, 100)
  end

  defp do_jingxiu(conn, character, vitals, stats, arg) do
    cost = parse_cost(arg)

    potential_available = potential_available?(character)

    cond do
      cost < @min_cost ->
        Helpers.render_to_player(conn, "静修消耗潜能最少需 100 点。\n")

      potential_available < cost ->
        Helpers.render_to_player(conn, @what_potential_insufficient)

      true ->
        apply_jingxiu(conn, character, vitals, stats, cost)
    end
  end

  defp parse_cost(arg) do
    case arg do
      nil ->
        @default_cost

      "" ->
        @default_cost

      s ->
        case Integer.parse(String.trim(s)) do
          {cost, _} -> cost
          :error -> @default_cost
        end
    end
  end

  defp potential_available?(character) do
    stats = character.meta.stats
    potential = Map.get(stats, :potential, 0)
    learned_points = Map.get(stats, :learned_points, 0)
    potential - learned_points
  end

  defp apply_jingxiu(conn, character, vitals, stats, cost) do
    jing_cost = 40 + :rand.uniform(10)
    {:ok, character} = Damage.receive_damage(character, :jing, jing_cost)

    skill_gain = 5 + :rand.uniform(Map.get(stats, :int, 1))
    character = improve_skill(character, "taoism", skill_gain)

    character = deduct_potential(character, cost)

    busy_time = 1 + :rand.uniform(3)
    character = set_busy(character, busy_time)

    new_conn = put_character(conn, character)

    new_conn
    |> Helpers.render_to_player(@what_gain)
    |> prompt(CommandView, "prompt", %{})
  end

  defp improve_skill(character, skill_name, gain) do
    current_level = Stats.skill(character.meta.stats, skill_name)
    new_skills = Map.put(character.meta.stats.skills, skill_name, current_level + gain)
    new_stats = %{character.meta.stats | skills: new_skills}
    %{character | meta: %{character.meta | stats: new_stats}}
  end

  defp deduct_potential(character, cost) do
    stats = character.meta.stats
    new_potential = Map.get(stats, :potential, 0) - cost
    new_stats = %{stats | potential: new_potential}
    %{character | meta: %{character.meta | stats: new_stats}}
  end

  defp set_busy(character, rounds) do
    combat = character.meta.combat
    new_combat = %{combat | busy: max(combat.busy, rounds)}
    %{character | meta: %{character.meta | combat: new_combat}}
  end
end
