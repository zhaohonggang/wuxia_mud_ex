defmodule Kantele.World.RoomActions.Beijing.FrontYard.Jida do
  @moduledoc """
  `d/beijing/front_yard.c` 的 `do_jida`（`add_action("do_jida", "jida")`）。

  击打沙袋（shadai），空手练 cuff / strike：

  - 参数非 `shadai` → 「你要击打什么？\n」
  - 忙乱 → 「你现在正忙着。\n」
  - 持兵器 → 「你操起手中兵器向沙袋砍去，「哧”的一声沙袋应声而破，里面的沙流了一地。\n」
  - cuff<30 或 strike<30 → 「你击打半天，手都打出茧了，可还是什么都没学到，可能是拳掌等级太低的缘故。\n」
  - cuff>=120 且 strike>=120 → 「你对着沙袋击打了一会儿，发现这里已经不能再提高什么了。\n」
  - qi<40 → 「你现在累得胳膊都抬不起来了，先休息一会儿吧。\n」
  - 否则：receive_damage("qi", 30) → improve cuff/strike（con*2，上限 120）→ start_busy(random(2)) → 房内广播 + 个人心得。

  与 `shaolin/shang_lianwuw/jida.ex` 同构（同目标 shadai、同双技能 cuff/strike、同门控阈值）。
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
  @weapon_msg "你操起手中兵器向沙袋砍去，「哧”的一声沙袋应声而破，里面的沙流了一地。\n"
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

        case Damage.receive_damage(character, :qi, @qi_cost) do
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
