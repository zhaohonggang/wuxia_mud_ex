defmodule Kantele.World.RoomActions.Zhongzhou.MiaojiaShufang do
  @moduledoc """
  `d/zhongzhou/miaojia_shufang.c` 的 `do_think`（`think tu`，参悟壁画掌法）
  与 `do_canwu`（`canwu wall|shu`，参悟案台书籍领悟「云中探爪」）。

  LPC 原文门序逐条对齐，ANSI 色码剥离；技能等级兼容连字符/下划线两种键。
  `can_perform/panlong-zhao/tan` 落在 `character.meta.marks`（与
  `Kantele.Combat.Skill.mark?/2` / `Kantele.Character.put_mark/3` 同构），
  `potential - learned_points` 用 `Stats.available_potential/1`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.LearnGate
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skill, as: CombatSkill
  alias Kantele.World.RoomActions.Helpers

  @tan_mark "can_perform/panlong-zhao/tan"

  # do_think 文案
  @think_what "你要干什么？\n"
  @busy "你现在正忙着呢。\n"
  @think_deep "你发现图中所记载的掌法过于高深，自己无法领会到任何东西。\n"
  @think_shallow "你发现图中所记载的掌法过于肤浅，自己无法领会到任何东西。\n"
  @think_tired "你现在精神不济，过于疲倦，还是休息一会吧。\n"
  @think_vision "\n$N聚精会神的参详图中所记载的掌法，似有所悟。\n"
  @think_insight "你对「基本掌法」和「白鹤冲天掌」有了新的领悟。\n"

  # do_canwu 文案
  @canwu_what "你要参悟什么？\n"
  @canwu_done "你随手翻阅案台上的书籍，发现上面已经没什么东西值得研究了。\n"
  @canwu_unrelated "你随手翻阅案台上的书籍，发现书中所记载的东西和你所习的武学没什么瓜葛，参悟不出什么。\n"
  @canwu_deep "你随手翻阅案台上的书籍，发现书中所记载的爪法甚是精妙，可却是太过深奥，自己一时无法领悟。\n"
  @canwu_busy "你现在正在参悟中。\n"
  @canwu_no_potential "你的潜能不够了，参悟不出什么。\n"
  @canwu_tired "你太疲倦了，休息一下吧。\n"
  @canwu_vision "$N仔细翻看案台上的诸多书籍，阅读其中每个细节。\n"
  @canwu_deeper "你对越空盘龙爪有了更深的理解，但尚需进一步的参悟。\n"
  @canwu_learned "过得良久，陡然间你双目一亮，终于领悟了书中记载越空盘\n龙爪「云中探爪」绝技的奥秘！\n你学会了「云中探爪」。\n"

  @impl true
  def run(conn, %{verb: "think", trailing: arg, room_id: room_id}) do
    do_think(conn, room_id, String.trim(arg), &:rand.uniform/1)
  end

  def run(conn, %{verb: "canwu", trailing: arg, room_id: room_id}) do
    do_canwu(conn, room_id, String.trim(arg), roll(conn))
  end

  def run(conn, _params), do: conn

  # ---- do_think("tu") ------------------------------------------------------

  defp do_think(conn, _room_id, arg, _roll) when arg != "tu",
    do: Helpers.render_to_player(conn, @think_what)

  defp do_think(conn, room_id, "tu", roll) do
    character = current(conn)
    stats = character.meta.stats || Stats.new()
    vitals = character.meta.vitals || Vitals.new()
    combat = character.meta.combat || %Combat{}
    strike = skill_level(stats, "strike")
    chongtian = skill_level(stats, "chongtian-zhang", "chongtian_zhang")

    cond do
      Combat.busy?(combat) ->
        Helpers.render_to_player(conn, @busy)

      strike < 30 or chongtian < 30 ->
        Helpers.render_to_player(conn, @think_deep)

      strike > 149 and chongtian > 149 ->
        Helpers.render_to_player(conn, @think_shallow)

      vitals.jing < 50 ->
        Helpers.render_to_player(conn, @think_tired)

      true ->
        add = div(Stats.int(stats) * 3, 2)
        stats2 = improve_both(stats, add)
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
        |> Helpers.broadcast_vision(room_id, @think_vision)
        |> Helpers.render_to_player(@think_insight)
        |> put_character(character)
    end
  end

  defp improve_both(stats, add) do
    Enum.reduce(["strike", "chongtian-zhang"], stats, fn skill, acc ->
      current_level = skill_level(acc, skill, String.replace(skill, "-", "_"))

      if current_level < 150 and LearnGate.can_improve_skill?(acc, skill) and add > 0 do
        Enum.reduce(1..add, acc, fn _, s ->
          {s2, _improved} = SkillUpgrade.improve(s, skill)
          s2
        end)
      else
        acc
      end
    end)
  end

  # ---- do_canwu("wall" | "shu") --------------------------------------------

  defp do_canwu(conn, _room_id, arg, _roll) when arg not in ["wall", "shu"],
    do: Helpers.render_to_player(conn, @canwu_what)

  defp do_canwu(conn, room_id, _arg, roll) do
    character = current(conn)
    stats = character.meta.stats || Stats.new()
    vitals = character.meta.vitals || Vitals.new()
    combat = character.meta.combat || %Combat{}
    panlong = skill_level(stats, "panlong-zhao", "panlong_zhao")

    cond do
      CombatSkill.mark?(character, @tan_mark) ->
        Helpers.render_to_player(conn, @canwu_done)

      panlong < 1 ->
        Helpers.render_to_player(conn, @canwu_unrelated)

      panlong < 130 ->
        Helpers.render_to_player(conn, @canwu_deep)

      Combat.busy?(combat) ->
        Helpers.render_to_player(conn, @canwu_busy)

      Stats.available_potential(stats) < 10 ->
        Helpers.render_to_player(conn, @canwu_no_potential)

      vitals.jing < 30 ->
        Helpers.render_to_player(conn, @canwu_tired)

      true ->
        stats2 = Stats.spend_potential(stats, 10)
        vitals2 = Vitals.damage(vitals, :jing, 25)
        combat2 = Combat.start_busy(combat, 2)

        {stats3, text, learned?} =
          if roll.(20) < 18 do
            {stats2, @canwu_deeper, false}
          else
            {learn_tan(stats2), @canwu_learned, true}
          end

        meta =
          if learned? do
            PlayerMeta.put_mark(character.meta, @tan_mark, 1)
          else
            character.meta
          end

        character = %{
          character
          | meta: %{meta | stats: stats3, vitals: vitals2, combat: combat2}
        }

        conn
        |> Helpers.broadcast_vision(room_id, @canwu_vision)
        |> Helpers.render_to_player(text)
        |> put_character(character)
    end
  end

  # LPC else 分支：3× improve_skill("claw", 1500000)、3× improve_skill("panlong-zhao",
  # 1500000)、improve_skill("martial-cognize", 1500000)、set("can_perform/panlong-zhao/tan", 1)。
  # ex 的 SkillUpgrade.improve 每次成功 +1 级，并各自过 can_improve_skill 守卫。
  defp learn_tan(stats) do
    stats =
      Enum.reduce(1..3, stats, fn _, acc ->
        if LearnGate.can_improve_skill?(acc, "claw") do
          {acc2, _} = SkillUpgrade.improve(acc, "claw")
          acc2
        else
          acc
        end
      end)

    stats =
      Enum.reduce(1..3, stats, fn _, acc ->
        if LearnGate.can_improve_skill?(acc, "panlong-zhao") do
          {acc2, _} = SkillUpgrade.improve(acc, "panlong-zhao")
          acc2
        else
          acc
        end
      end)

    if LearnGate.can_improve_skill?(stats, "martial-cognize") do
      {stats2, _} = SkillUpgrade.improve(stats, "martial-cognize")
      stats2
    else
      stats
    end
  end

  # 测试注入固定掷骰（:miaojia_shufang_roll），其余走 :rand.uniform/1。
  defp roll(conn) do
    case Map.get(conn.private || %{}, :miaojia_shufang_roll) do
      n when is_integer(n) -> fn _ -> n end
      _ -> &:rand.uniform/1
    end
  end

  defp skill_level(stats, hyphen),
    do: skill_level(stats, hyphen, String.replace(hyphen, "-", "_"))

  defp skill_level(stats, hyphen, underscore),
    do: max(Stats.skill(stats, hyphen), Stats.skill(stats, underscore))

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
