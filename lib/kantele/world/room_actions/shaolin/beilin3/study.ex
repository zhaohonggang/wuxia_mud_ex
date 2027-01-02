defmodule Kantele.World.RoomActions.Shaolin.Beilin3.Study do
  @moduledoc """
  `d/shaolin/beilin3.c` 的 `do_study`（`study` / `du` 动词，研读石桌图形）。

  LPC 原文要点：

  - `arg != "table"` → `notify_fail("你要读什么？\n")`
  - `literate < 1` → `notify_fail("你是个文盲，先学点文化(literate)吧。\n")`
  - `receive_damage("jing", 10 + random(40))`，若 `jing < 0` → `unconcious()` 并结束
  - `add = int * (special_skill/clever ? 2 : 1)`，`random(5)` 五选一提升
    `finger` / `claw` / `strike` / `cuff` / `hand`（各自上限 100），并置
    `temp["stone_learned"] = 1`；若五项都已 >=100 或未掷中未满项，追加「太过浅显」。

  ex 的 `Vitals.damage/3` 把 jing 钳在 0，故「`jing < 0`」用
  `damage > 原先 jing` 判定，与原版触发条件等价。
  """

  use Kantele.World.RoomAction

  alias Kantele.Feature.Damage
  alias Kantele.Util.TreeMap
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support

  @skills [
    {"finger", "指法"},
    {"claw", "爪法"},
    {"strike", "掌法"},
    {"cuff", "拳法"},
    {"hand", "手法"}
  ]

  @intro "你专心的研读石桌上的古怪图形。\n"
  @too_easy "你对着石桌琢磨了一回儿，发现上面所说的已经太过浅显了。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    cond do
      String.trim(arg) != "table" ->
        Helpers.render_to_player(conn, "你要读什么？\n")

      Support.skill(Support.current(conn), "literate") < 1 ->
        Helpers.render_to_player(conn, "你是个文盲，先学点文化(literate)吧。\n")

      true ->
        study(conn)
    end
  end

  defp study(conn) do
    character = Support.current(conn)
    cost = 10 + Support.random(40)
    before_jing = Map.get(character.meta.vitals, :jing, 0) || 0

    if cost > before_jing do
      conn
      |> Support.save(%{
        character
        | meta: %{character.meta | vitals: %{character.meta.vitals | jing: 0}}
      })
      |> Support.unconcious()
    else
      clever? = TreeMap.query(Map.get(character.meta, :env) || %{}, ["special_skill", "clever"])

      add = Support.attr(character, :int) * if(clever?, do: 2, else: 1)
      {skill, label} = Enum.at(@skills, Support.random(5))
      learned? = Support.skill(character, skill) < 100
      learned_line = "你对着石桌琢磨了一回儿，似乎对#{label}有点心得。\n"

      {stats, temp, msg} =
        cond do
          learned? and add > 0 ->
            stats = Support.improve(character.meta.stats, skill, 1 + Support.random(add))
            temp = Map.put(character.meta.temp || %{}, "stone_learned", 1)
            {stats, temp, @intro <> learned_line}

          Support.temp_set?(character, "stone_learned") ->
            {character.meta.stats, character.meta.temp || %{}, @intro}

          true ->
            {character.meta.stats, character.meta.temp || %{}, @intro <> @too_easy}
        end

      character =
        %{character | meta: %{character.meta | stats: stats, temp: temp}}
        |> then(&Damage.receive_damage(&1, "jing", cost))
        |> case do
          {:ok, c} -> c
          _ -> character
        end

      conn
      |> Support.save(character)
      |> Helpers.render_to_player(msg)
    end
  end
end
