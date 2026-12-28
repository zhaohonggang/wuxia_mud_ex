defmodule Kantele.World.RoomActions.Wudu.Huating3.Think do
  @moduledoc """
  #65 `d/wudu/huating3.c::do_think`（腾蛟亭参悟「月下舞剑图」）。

  `think tu`：剑法/金蜈钩法/精神门控 → 扣精 20、按悟性提升 `jinwu-goufa`、
  `start_busy(random(2))`。`special_skill/clever` 时加成从 `int * 3` 升为 `int * 4`。
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.LearnGate
  alias Kantele.World.RoomActions.Wudu.Common

  @room_id "wudu:huating3"
  @skill "jinwu-goufa"

  @impl true
  def run(conn, %{verb: "think", trailing: arg, room_id: @room_id}) do
    think(conn, String.trim(arg))
  end

  def run(_conn, _params), do: :not_handled

  defp think(conn, "tu") do
    character = Common.current(conn)

    cond do
      Common.busy_or_fighting?(character) ->
        Common.render(conn, "你现在正忙着呢。\n")

      Common.skill(character, "sword") < 30 ->
        Common.render(conn, "你的基本剑法火候不够，无法领悟图画上的剑法。\n")

      Common.skill(character, @skill) < 30 ->
        Common.render(conn, "你发现图中所记载的剑法过于深奥，自己一时难以领会。\n")

      Common.skill(character, @skill) > 150 ->
        Common.render(conn, "你发现图中所记载的剑法过于肤浅，自己无法领会到任何东西。\n")

      Common.jing(character) < 25 ->
        Common.render(conn, "你现在精神不济，过于疲倦，还是休息一会吧。\n")

      true ->
        add = Common.int(character) * if Common.clever?(character), do: 4, else: 3

        conn =
          conn
          |> Common.damage_vital(:jing, 20)
          |> then(fn c ->
            if LearnGate.can_improve_skill?(Common.stats(Common.current(c)), @skill) do
              Common.gain_skill(c, @skill, add)
            else
              c
            end
          end)
          |> Common.start_busy(:rand.uniform(2) - 1)
          |> Common.vision(@room_id, "\n$N聚精会神的参详图中所记载的剑法，似有所悟。\n")

        Common.render(conn, "你对「金蜈钩法」有了新的领悟。\n")
    end
  end

  defp think(conn, _arg), do: Common.render(conn, "你要参悟什么？\n")
end
