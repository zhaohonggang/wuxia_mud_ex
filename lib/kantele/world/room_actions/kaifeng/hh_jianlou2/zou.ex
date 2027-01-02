defmodule Kantele.World.RoomActions.Kaifeng.HhJianlou2.Zou do
  @moduledoc """
  d/kaifeng/hh_jianlou2.c: do_zou() — 藏剑楼二层沿八卦走(zou)练连环迷踪腿。

  LPC 逻辑（逐层门控）：
    1. arg != "bagua" → "你要怎么走？\n"
    2. busy → "你现在正忙着呢。\n"
    3. query_skill("lianhuan-mizongtui", 1) < 10 → "似乎没什么效果。\n"
    4. query_skill("lianhuan-mizongtui", 1) > 180 → "已经不能再通过走八卦来提高了。\n"
    5. query_skill("unarmed", 1) < query_skill("lianhuan-mizongtui", 1) → "基本拳脚水平有限……\n"
    6. query("qi") < 30 → "气血翻腾，过于疲倦……\n"
    7. 受损 qi 20；若可提升，improve_skill("lianhuan-mizongtui", dex * 10)
    8. start_busy(random(2))；message_vision + write

  UCL：`kaifeng:hh_jianlou2` `actions = { zou = "do_zou" }`（已存在）。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @skill "lianhuan-mizongtui"
  @unarmed "unarmed"
  @min_skill 10
  @max_skill 180
  @min_qi 30
  @qi_cost 20

  @not_bagua "你要怎么走？\n"
  @busy "你现在正忙着呢。\n"
  @too_low "你沿着八卦图走了数圈，但发现似乎没什么效果。\n"
  @too_high "你沿着八卦图走了数圈，发现自己的连环迷踪腿已经不能再通过走八卦来提高了。\n"
  @unarmed_limit "你的基本拳脚水平有限，无法领会更高深的连环迷踪腿。\n"
  @too_tired "你现在气血翻腾，过于疲倦，还是休息一会吧。\n"
  @vision "\n$N行云流水般的沿着八卦图快速走了一圈。\n"
  @insight "你对「连环迷踪腿」有了新的理解。\n"

  @impl true
  def run(conn, %{verb: "zou", trailing: arg, room_id: room_id}) do
    do_zou(conn, room_id, String.trim(arg || ""), &:rand.uniform/1)
  end

  def run(conn, _params), do: conn

  defp do_zou(conn, room_id, arg, roll) do
    cond do
      arg != "bagua" ->
        Helpers.render_to_player(conn, @not_bagua)

      true ->
        character = Helpers.current(conn)
        stats = character.meta.stats || Stats.new()
        vitals = character.meta.vitals || Vitals.new()
        combat = character.meta.combat || %Combat{}
        lianhuan = Stats.skill(stats, @skill)
        unarmed = Stats.skill(stats, @unarmed)

        cond do
          Combat.busy?(combat) ->
            Helpers.render_to_player(conn, @busy)

          lianhuan < @min_skill ->
            Helpers.render_to_player(conn, @too_low)

          lianhuan > @max_skill ->
            Helpers.render_to_player(conn, @too_high)

          unarmed < lianhuan ->
            Helpers.render_to_player(conn, @unarmed_limit)

          Map.get(vitals, :qi, 0) < @min_qi ->
            Helpers.render_to_player(conn, @too_tired)

          true ->
            improve =
              if LearnGate.can_improve_skill?(stats, @skill),
                do: (Stats.dex(stats) || 0) * 10,
                else: 0

            stats2 =
              if improve > 0 do
                Enum.reduce(1..improve, stats, fn _, acc ->
                  {acc2, _improved} = SkillUpgrade.improve(acc, @skill)
                  acc2
                end)
              else
                stats
              end

            vitals2 = Vitals.damage(vitals, :qi, @qi_cost)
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
end
