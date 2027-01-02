defmodule Kantele.World.RoomActions.Beijing.FrontYard2.Practice do
  @moduledoc """
  `d/beijing/front_yard2.c` 的 `do_jida`（`jida muzhuang`）与 `do_tiao`（`tiao shakeng`）。

  两支结构相同：目标/忙/兵器（仅 jida）/技能双下限 30 / 双上限 120 / 气 40
  五道门控 → 扣气 30 → 双技能各 `improve_skill(..., con * 2)`（上限 120）
  → `start_busy(random(2))` → 房内广播 + 个人心得。

  与 `shaolin/shang_lianwue/practice.ex` 同构（同门控、同消耗、同提升方式），
  仅目标词、技能名、文案不同。

  动词   | 目标    | 技能              | 个人心得
  -------|---------|-------------------|----------------------------------------
  `jida` | `muzhuang` | bagua-zhang / bagua-quan | 你在击打过程中领悟了不少「八卦拳法」及「八卦掌法」的窍门。
  `tiao` | `shakeng` | dodge / bagua-bu   | 你对「八卦步法」及「基本轻功」有了新的理解。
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

  @impl true
  def run(conn, %{verb: verb, trailing: arg, room_id: room_id}) do
    case config(verb) do
      nil -> :not_handled
      cfg -> execute(conn, cfg, String.trim(arg), room_id)
    end
  end

  defp config("jida"),
    do: %{
      target: "muzhuang",
      skills: ["bagua-quan", "bagua-zhang"],
      wrong: "你要击打什么？\n",
      busy: "你现在正忙着呢。\n",
      low: "你击打了半天，似乎没什么效果，可能是八卦拳掌等级太低的缘故。\n",
      high: "你对着木桩击打了一会儿，发现这里已经不能再提高什么了。\n",
      tired: "你现在累得胳膊都抬不起来了，还是先休息一会儿吧！\n",
      vision: "\n$N站稳马步，一掌一拳对着木桩打了起来。\n",
      insight: "你在击打过程中领悟了不少「八卦拳法」及「八卦掌法」的窍门。\n",
      weapon_msg: "你操起手中兵器向木桩砍去，砍了半天发现毫无成效。\n",
      check_weapon?: true
    }

  defp config("tiao"),
    do: %{
      target: "shakeng",
      skills: ["dodge", "bagua-bu"],
      wrong: "你要击打什么？\n",
      busy: "你现在正忙着呢。\n",
      low: "你憋足气朝着沙坑跳去，结果一跤重重地摔在了坑中。\n",
      high: "你在沙坑周围跳了一会儿，发现在这里练习已经没什么用了。\n",
      tired: "你现在累得脚都抬不起来了，还是先休息一会儿吧！\n",
      vision: "\n$N深吸一口气，“飕”的一声跳过了沙坑，接着翻身一纵又跳了回来。\n",
      insight: "你对「八卦步法」及「基本轻功」有了新的理解。\n",
      check_weapon?: false
    }

  defp config(_), do: nil

  defp execute(conn, cfg, arg, room_id) do
    character = Support.current(conn)
    [s1, s2] = cfg.skills
    l1 = Support.skill(character, s1)
    l2 = Support.skill(character, s2)
    qi = Map.get(character.meta.vitals, :qi, 0) || 0

    cond do
      arg != cfg.target ->
        Helpers.render_to_player(conn, cfg.wrong)

      Combat.busy?(character.meta.combat || %Combat{}) ->
        Helpers.render_to_player(conn, cfg.busy)

      cfg.check_weapon? and not is_nil(Break.wielded_weapon(character)) ->
        Helpers.render_to_player(conn, cfg.weapon_msg)

      l1 < 30 or l2 < 30 ->
        Helpers.render_to_player(conn, cfg.low)

      l1 >= @skill_cap and l2 >= @skill_cap ->
        Helpers.render_to_player(conn, cfg.high)

      qi < @qi_gate ->
        Helpers.render_to_player(conn, cfg.tired)

      true ->
        gain = Support.attr(character, :con) * 2
        stats = character.meta.stats
        stats = if l1 < @skill_cap, do: Support.improve(stats, s1, gain), else: stats
        stats = if l2 < @skill_cap, do: Support.improve(stats, s2, gain), else: stats

        case Damage.receive_damage(character, :qi, @qi_cost) do
          {:ok, character} ->
            combat = Combat.start_busy(character.meta.combat || %Combat{}, Support.random(2))
            character = %{character | meta: %{character.meta | stats: stats, combat: combat}}

            conn
            |> Support.save(character)
            |> Helpers.broadcast_vision(room_id, cfg.vision)
            |> Helpers.render_to_player(cfg.insight)

          _ ->
            conn
        end
    end
  end
end
