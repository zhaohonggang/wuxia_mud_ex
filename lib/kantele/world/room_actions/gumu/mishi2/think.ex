defmodule Kantele.World.RoomActions.Gumu.Mishi2.Think do
  @moduledoc """
  古墓密室 `d/gumu/mishi2.c` 的 `do_think`（`add_action("do_think", "think")`）。

  LPC 门序（`d/gumu/mishi2.c:38-85`）：

      if (! living(me) || arg != "wall")        -> "你要参悟什么？\\n"
      if (me->is_busy() || me->is_fighting())  -> "你现在正忙着呢。\\n"
      if (query_skill("force", 1) < 30)        -> "你的内功修为不够，无法领悟墙上的心法。\\n"
      if (! query("can_learn/yunv-xinjing/wall")) -> "你研究了半天，却发现墙壁上的心法甚难领悟。\\n"
      if (query_skill("yunv-xinjing", 1) < 180) -> "...过于深奥..."
      if (query_skill("yunv-xinjing", 1) > 240) -> "...过于肤浅..."
      if (query("jing") < 35)                  -> "你现在精神不济，过于疲倦，还是休息一会吧。\\n"
      me->receive_damage("jing", 30);
      add = query("special_skill/clever") ? query_int() * 5 : query_int() * 3;
      if (can_improve_skill("yunv-xinjing")) improve_skill("yunv-xinjing", add);
      me->start_busy(random(2));
      message_vision(... "$N聚精会神的参详墙上所记载的心法，似有所悟。\\n", me);
      write("你对「玉女心经」有了新的领悟。\\n");

  `can_learn/yunv-xinjing/wall` 由林朝英问询授予，落 `PlayerMeta.mark/2`；
  `special_skill/clever` 与 `gaibang/mishi/think.ex` 同源。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @wall_mark "can_learn/yunv-xinjing/wall"
  @skill "yunv-xinjing"

  @wrong "你要参悟什么？\n"
  @busy "你现在正忙着呢。\n"
  @low_force "你的内功修为不够，无法领悟墙上的心法。\n"
  @no_mark "你研究了半天，却发现墙壁上的心法甚难领悟。\n"
  @too_deep "你发现墙上所记载的心法过于深奥，自己一时难以领悟。\n"
  @too_shallow "你发现墙上所记载的心法过于肤浅，自己无法领会到任何东西。\n"
  @too_tired "你现在精神不济，过于疲倦，还是休息一会吧。\n"
  @vision "\n$N聚精会神的参详墙上所记载的心法，似有所悟。\n"
  @insight "你对「玉女心经」有了新的领悟。\n"

  @impl true
  def run(conn, %{verb: "think", trailing: arg, room_id: room_id}) do
    do_think(conn, room_id, String.trim(arg), &:rand.uniform/1)
  end

  def run(conn, _params), do: conn

  defp do_think(conn, room_id, arg, roll) do
    if arg != "wall" do
      Helpers.render_to_player(conn, @wrong)
    else
      character = current(conn)
      stats = character.meta.stats || Stats.new()
      vitals = character.meta.vitals || Vitals.new()
      combat = character.meta.combat || %Combat{}
      c_skill = Stats.skill(stats, @skill)

      cond do
        Combat.busy?(combat) or Combat.fighting?(combat) ->
          Helpers.render_to_player(conn, @busy)

        Stats.skill(stats, "force") < 30 ->
          Helpers.render_to_player(conn, @low_force)

        not truthy_mark?(PlayerMeta.mark(character.meta, @wall_mark)) ->
          Helpers.render_to_player(conn, @no_mark)

        c_skill < 180 ->
          Helpers.render_to_player(conn, @too_deep)

        c_skill > 240 ->
          Helpers.render_to_player(conn, @too_shallow)

        vitals.jing < 35 ->
          Helpers.render_to_player(conn, @too_tired)

        true ->
          add = Stats.int(stats) * if(clever?(character), do: 5, else: 3)

          stats2 =
            if LearnGate.can_improve_skill?(stats, @skill) and add > 0 do
              Enum.reduce(1..add, stats, fn _, acc ->
                {acc2, _improved} = SkillUpgrade.improve(acc, @skill)
                acc2
              end)
            else
              stats
            end

          vitals2 = Vitals.damage(vitals, :jing, 30)
          combat2 = Combat.start_busy(combat, roll.(2) - 1)

          character = %{
            character
            | meta: %{
                character.meta
                | stats: stats2,
                  vitals: vitals2,
                  combat: combat2
              }
          }

          conn
          |> Helpers.broadcast_vision(room_id, @vision)
          |> Helpers.render_to_player(@insight)
          |> put_character(character)
      end
    end
  end

  defp truthy_mark?(value), do: value not in [nil, false, 0, ""]

  # LPC `query("special_skill/clever")`：与 gaibang/mishi/think.ex 同源。
  defp clever?(character) do
    attrs = Map.get(character, :attributes) || %{}
    env = get_in(character, [Access.key(:meta), Access.key(:env)]) || %{}

    specials = Map.get(attrs, "special_skills") || Map.get(attrs, :special_skills) || %{}

    Map.get(specials, "clever") in [true, 1] or
      Map.get(attrs, "special_skill/clever") in [true, 1] or
      "clever" in Enum.map(
        List.wrap(Map.get(env, :special_skills) || Map.get(env, "special_skills")),
        &to_string/1
      )
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
