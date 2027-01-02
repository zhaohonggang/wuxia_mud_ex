defmodule Kantele.World.RoomActions.Shaolin.ShangLianwuw.Jida do
  @moduledoc """
  商家堡西练武场（`d/shaolin/shang_lianwuw.c`）的 `do_jida`（`jida shadai`）。

  与 `ShangLianwue.Practice` 同构，但持兵器时 LPC 会直接「哧的一声沙袋应声而破」
  且**不扣气、不提升技能、不 busy**；空手则提升 `cuff` / `strike`（双 30 门、
  双 120 上限、气 40、扣气 30、`con * 2`）。
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support

  @skill_cap 120
  @qi_gate 40
  @qi_cost 30

  @wrong "你要击打什么？\n"
  @busy "你现在正忙着。\n"
  @weapon_msg "你操起手中兵器向沙袋砍去，“哧”的一声沙袋应声而破，里面的沙流了一地。\n"
  @low "你击打半天，手都打出茧了，可还是什么都没学到，可能是拳掌等级太低的缘故。\n"
  @high "你对着沙袋击打了一会儿，发现这里已经不能再提高什么了。\n"
  @tired "你现在累得胳膊都抬不起来了，先休息一会儿吧。\n"
  @vision "\n$N站稳马步，一掌一拳对着沙袋打了起来。\n"
  @insight "你在击打过程中领悟了不少「基本拳法」及「基本掌法」的窍门。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    character = Support.current(conn)
    cuff = Support.skill(character, "cuff")
    strike = Support.skill(character, "strike")
    qi = Map.get(character.meta.vitals, :qi, 0) || 0

    cond do
      String.trim(arg) != "shadai" ->
        Helpers.render_to_player(conn, @wrong)

      Combat.busy?(character.meta.combat || %Combat{}) ->
        Helpers.render_to_player(conn, @busy)

      not is_nil(Break.wielded_weapon(character)) ->
        Helpers.broadcast_vision(conn, room_id, @weapon_msg)

      cuff < 30 or strike < 30 ->
        Helpers.render_to_player(conn, @low)

      cuff >= @skill_cap and strike >= @skill_cap ->
        Helpers.render_to_player(conn, @high)

      qi < @qi_gate ->
        Helpers.render_to_player(conn, @tired)

      true ->
        gain = Support.attr(character, :con) * 2
        stats = character.meta.stats
        stats = if cuff < @skill_cap, do: Support.improve(stats, "cuff", gain), else: stats
        stats = if strike < @skill_cap, do: Support.improve(stats, "strike", gain), else: stats

        case Damage.receive_damage(character, "qi", @qi_cost) do
          {:ok, character} ->
            combat = Combat.start_busy(character.meta.combat || %Combat{}, Support.random(2))
            character = %{character | meta: %{character.meta | stats: stats, combat: combat}}

            conn
            |> Support.save(character)
            |> Helpers.broadcast_vision(room_id, @vision)
            |> Helpers.render_to_player(@insight)

          _ ->
            conn
        end
    end
  end
end
