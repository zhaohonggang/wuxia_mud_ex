defmodule Kantele.World.RoomActions.Wudu.Mishi.Think do
  @moduledoc """
  #65 `d/wudu/mishi.c::do_think`（密室石壁参悟千蛛万毒手）。

  LPC 门序（逐字）：

  1. `arg != "wall"` → `return 0`（放行全局 think）；
  2. `!can_learn/qianzhu-wandushou` → 「仔细端详了石壁半天，还是无法看懂上面的内容。」
  3. `character == "光明磊落"` → 「我为人光明磊落，岂能学习这种害人武功？」
  4. `character == "狡黠多变"` → 「哼，这种武功虽然厉害，但对自身损害极大，学来何用？」
  5. `jing < 50` → 「现在太累了，无法研读石壁的内容。」
  6. `c_skill > 119` → 「觉得石壁内容太肤浅了。」
  7. `(c_skill^3 / 10) > combat_exp` → 「的实战经验不足，无法领悟石壁内容。」
  8. 否则 `improve_skill("qianzhu-wandushou", random(30 * int))` + `receive_damage("jing", 15)`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Wudu.Common

  @room_id "wudu:mishi"
  @skill "qianzhu-wandushou"
  @flag "can_learn/qianzhu-wandushou"

  @impl true
  def run(conn, %{verb: "think", trailing: arg, room_id: @room_id}) do
    case String.trim(arg) do
      "wall" -> think_wall(conn)
      _ -> :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp think_wall(conn) do
    character = Common.current(conn)
    c_skill = Common.skill(character, @skill)
    c_exp = Common.combat_exp(character)
    alignment = Common.character_alignment(character)

    cond do
      not Common.env_flag?(character, @flag) ->
        Common.vision(conn, @room_id, "$N仔细端详了石壁半天，还是无法看懂上面的内容。\n")

      alignment == "光明磊落" ->
        Common.render(conn, "你心中暗想：我为人光明磊落，岂能学习这种害人武功？\n")

      alignment == "狡黠多变" ->
        Common.render(conn, "你心中暗想：哼，这种武功虽然厉害，但对自身损害极大，学来何用？\n")

      Common.jing(character) < 50 ->
        Common.vision(conn, @room_id, "$N现在太累了，无法研读石壁的内容。\n")

      c_skill > 119 ->
        Common.vision(conn, @room_id, "$N觉得石壁内容太肤浅了。\n")

      div(c_skill * c_skill * c_skill, 10) > c_exp ->
        Common.vision(conn, @room_id, "$N的实战经验不足，无法领悟石壁内容。\n")

      true ->
        points =
          if Common.int(character) > 0, do: :rand.uniform(30 * Common.int(character)) - 1, else: 0

        conn
        |> Common.vision(@room_id, "$N面对着石壁静思良久，对千蛛万毒手似有所悟。\n")
        |> Common.gain_skill(@skill, points)
        |> Common.damage_vital(:jing, 15)
    end
  end
end
