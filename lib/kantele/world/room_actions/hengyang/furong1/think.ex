defmodule Kantele.World.RoomActions.Hengyang.Furong1.Think do
  @moduledoc """
  芙蓉洞（`d/hengyang/furong1.c`）的 `do_think`（`add_action("do_think", "think")`）。

  `think wall`：需房间 `marks/拉` 已置（蜘蛛网已拉开）、基本剑法≥30、
  芙蓉剑法在 20..120 之间、jing≥25；成功扣 jing 20、提升「芙蓉剑法」
  （`int * 5` 若有 clever，否则 `int * 3`）、`start_busy(random(2))`。

  LPC 原文见 `d/hengyang/furong1.c:68-116`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @marks_key "marks/拉"
  @skill "furong-jian"
  @vision "\n$N聚精会神的参详墙上所记载的剑法，似有所悟。\n"
  @insight "你对「芙蓉剑法」有了新的领悟。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    cond do
      arg != "wall" ->
        Helpers.render_to_player(conn, "你要参悟什么？\n")

      not Room.get_state_by_id(room_id, @marks_key) ->
        Helpers.render_to_player(conn, "什么？\n")

      true ->
        do_think(conn, room_id)
    end
  end

  def run(conn, _params), do: conn

  defp do_think(conn, room_id) do
    character = Helpers.current(conn)
    stats = character.meta.stats || Stats.new()
    vitals = character.meta.vitals || Vitals.new()
    combat = character.meta.combat || %Combat{}
    sword = Stats.skill(stats, "sword") || 0
    furong = Stats.skill(stats, @skill) || 0

    cond do
      Combat.busy?(combat) or Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, "你现在正忙着呢。\n")

      sword < 30 ->
        Helpers.render_to_player(conn, "你的基本剑法火候不够，无法领悟石壁上的剑法。\n")

      furong < 20 ->
        Helpers.render_to_player(conn, "你发现墙上所记载的剑法过于深奥，自己一时难以领会。\n")

      furong > 120 ->
        Helpers.render_to_player(conn, "你发现墙上所记载的剑法过于肤浅，自己无法领会到任何东西。\n")

      vitals.jing < 25 ->
        Helpers.render_to_player(conn, "你现在精神不济，过于疲倦，还是休息一会吧。\n")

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

        vitals2 = Vitals.damage(vitals, :jing, 20)
        combat2 = Combat.start_busy(combat, :rand.uniform(2) - 1)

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

  defp clever?(character) do
    attrs = Map.get(character, :attributes) || %{}
    env = Map.get(Map.get(character, :meta, %{}), :env, %{}) || %{}
    specials = Map.get(attrs, "special_skills") || Map.get(attrs, :special_skills) || %{}

    Map.get(specials, "clever") in [true, 1] or
      Map.get(attrs, "special_skill/clever") in [true, 1] or
      "clever" in Enum.map(
        List.wrap(Map.get(env, :special_skills) || Map.get(env, "special_skills")),
        &to_string/1
      )
  end
end
