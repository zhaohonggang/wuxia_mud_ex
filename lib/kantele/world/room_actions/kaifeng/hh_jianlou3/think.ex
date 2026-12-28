defmodule Kantele.World.RoomActions.Kaifeng.HhJianlou3.Think do
  @moduledoc """
  d/kaifeng/hh_jianlou3.c: do_think() — 藏剑楼三层参悟墙上剑法，练基本剑法。

  LPC 逻辑（逐层门控）：
    1. arg != "wall" → "你要参悟什么？\n"
    2. busy → "你现在正忙着呢。\n"
    3. query_skill("sword", 1) < 50 → "过于高深，自己无法领会到任何东西。\n"
    4. query_skill("sword", 1) > 180 → "过于肤浅，自己无法领会到任何东西。\n"
    5. query("jing") < 100 → "精神不济，过于疲倦，还是休息一会吧。\n"
    6. receive_damage("jing", 80)
    7. 若 special_skill/clever：add = int * 2，否则 add = int
    8. can_improve_skill("sword") → improve_skill("sword", add)
    9. start_busy(random(2))；message_vision + write

  UCL：`kaifeng:hh_jianlou3` `actions = { think = "do_think" }`（已存在）。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @skill "sword"
  @min_skill 50
  @max_skill 180
  @min_jing 100
  @jing_cost 80

  @not_wall "你要参悟什么？\n"
  @busy "你现在正忙着呢。\n"
  @too_deep "你发现墙上所记载的剑法过于高深，自己无法领会到任何东西。\n"
  @too_shallow "你发现墙上所记载的剑法过于肤浅，自己无法领会到任何东西。\n"
  @too_tired "你现在精神不济，过于疲倦，还是休息一会吧。\n"
  @vision "\n$N聚精会神的参详墙上所记载的剑法，似有所悟。\n"
  @insight "你对「基本剑法」有了新的领悟。\n"

  @impl true
  def run(conn, %{verb: "think", trailing: arg, room_id: room_id}) do
    do_think(conn, room_id, String.trim(arg || ""), &:rand.uniform/1)
  end

  def run(conn, _params), do: conn

  defp do_think(conn, room_id, arg, roll) do
    cond do
      arg != "wall" ->
        Helpers.render_to_player(conn, @not_wall)

      true ->
        character = Helpers.current(conn)
        stats = character.meta.stats || Stats.new()
        vitals = character.meta.vitals || Vitals.new()
        combat = character.meta.combat || %Combat{}
        c_skill = Stats.skill(stats, @skill)

        cond do
          Combat.busy?(combat) ->
            Helpers.render_to_player(conn, @busy)

          c_skill < @min_skill ->
            Helpers.render_to_player(conn, @too_deep)

          c_skill > @max_skill ->
            Helpers.render_to_player(conn, @too_shallow)

          Map.get(vitals, :jing, 0) < @min_jing ->
            Helpers.render_to_player(conn, @too_tired)

          true ->
            jing_cost = @jing_cost
            int = Stats.int(stats) || 0
            add = if clever?(character), do: int * 2, else: int

            stats2 =
              if LearnGate.can_improve_skill?(stats, @skill) and add > 0 do
                Enum.reduce(1..add, stats, fn _, acc ->
                  {acc2, _improved} = SkillUpgrade.improve(acc, @skill)
                  acc2
                end)
              else
                stats
              end

            vitals2 = Vitals.damage(vitals, :jing, jing_cost)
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

  defp clever?(character) do
    attrs = Map.get(character, :attributes) || %{}
    env = Map.get(character.meta, :env, %{})
    specials = Map.get(attrs, "special_skills") || Map.get(attrs, :special_skills) || %{}

    Map.get(specials, "clever") in [true, 1] or
      Map.get(attrs, "special_skill/clever") in [true, 1] or
      "clever" in Enum.map(
        List.wrap(Map.get(env, :special_skills) || Map.get(env, "special_skills")),
        &to_string/1
      )
  end
end
