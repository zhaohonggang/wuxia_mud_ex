defmodule Kantele.World.RoomActions.Xiakedao.Shidong7.Canwu do
  @moduledoc """
  侠客岛石室七（`d/xiakedao/shidong7.c`）的 `do_canwu`
  （`add_action("do_canwu", "canwu")`）。

  `canwu weapon from bi`：渐进领悟「利用太玄功驾御兵器」
  （`can_learned/taixuan-gong/enable_weapon`）。门控：非忙/非战斗、参数形式
  `%s from %s`、`witch == "weapon"`、`where == "bi"`、不识字、`force >= 240`、
  `max_neili >= 6000`、`jing >= 100`、`taixuan-gong >= 200`、尚未习得。

  通过后扣 `jing 95`、`start_busy(3 + random(5))`，`random(6) == 1` 时进度
  `canwu_taixuan/count` +1，累计 >= 50 习得并奖励 force / taixuan-gong /
  martial-cognize 各一级（`LearnGate.improve_skill` 守卫版，对应 LPC
  `can_improve_skill` + `improve_skill(..., 1500000)`），否则播「有了更新的认识」；
  掷骰不中则 notify_fail「没什么效果」。

  进度计数与习得标记存 `meta.marks`（与 `hengyang:inzhushendong/canwu.ex`
  同口径，供 `Kantele.Combat.Skill.mark?/2` 读取）。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{Combat, LearnGate, Stats, Vitals}
  alias Kantele.World.RoomActions.Helpers

  @what "什么？\n"
  @invalid "干什么？\n"
  @busy "你现在正忙着呢。\n"
  @fighting "你在战斗哦？！小心，来了！！！\n"
  @wrong_witch "你想参悟什么？\n"
  @wrong_where "这里没什么给你参悟的啊！\n"
  @literate "你对着石壁想了半天也没发现什么！\n"
  @low_force "你的内功修为不够，无法领悟如何利用太玄功来驾御兵器！\n"
  @low_neili "你的内力修为不足，无法领悟如何利用太玄功来驾御兵器！\n"
  @low_jing "你的精力无法集中，无法领悟如何利用太玄功来驾御兵器！\n"
  @low_skill "你对太玄功所知实在有限，无法领悟如何利用太玄功来驾御兵器！\n"
  @known "石壁上的绝技你早已融会贯通，不必再参悟了。\n"
  @enlightened "猛然间，你一声长啸，胸中豁然贯通，再无疑虑。\n"
  @learned "你终于通晓了如何利用太玄功来驾御兵器。\n"
  @progress "你对如何利用太玄功来驾御兵器有了更新的认识，但其中仍然有许多不解之处。\n"
  @no_effect "你仔细研究石壁上所刻画的内容，但却没什么效果！\n"

  @count_key "canwu_taixuan/count"
  @learned_key "can_learned/taixuan-gong/enable_weapon"
  @count_limit 50

  @impl true
  def run(conn, %{trailing: arg}) do
    arg = String.trim(arg || "")

    cond do
      arg == "" ->
        Helpers.render_to_player(conn, @what)

      true ->
        # LPC sscanf(msg, "%s from %s", witch, where) != 2
        case Regex.run(~r/^(\S+)\s+from\s+(\S+)$/, arg) do
          [_full, witch, where] -> canwu(conn, witch, where)
          nil -> Helpers.render_to_player(conn, @invalid)
        end
    end
  end

  defp canwu(conn, witch, where) do
    character = Helpers.current(conn)
    stats = character.meta.stats || Stats.new()
    vitals = character.meta.vitals || Vitals.new()
    combat = character.meta.combat || %Combat{}
    env = character.meta.env || %{}
    marks = character.meta.marks || %{}

    cond do
      Combat.busy?(combat) ->
        Helpers.render_to_player(conn, @busy)

      Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, @fighting)

      witch != "weapon" ->
        Helpers.render_to_player(conn, @wrong_witch)

      where != "bi" ->
        Helpers.render_to_player(conn, @wrong_where)

      Stats.skill(stats, "literate") > 0 or truthy?(Map.get(env, "learned_literate")) ->
        Helpers.render_to_player(conn, @literate)

      Stats.skill(stats, "force") < 240 ->
        Helpers.render_to_player(conn, @low_force)

      (vitals.max_neili || 0) < 6000 ->
        Helpers.render_to_player(conn, @low_neili)

      (vitals.jing || 0) < 100 ->
        Helpers.render_to_player(conn, @low_jing)

      Stats.skill(stats, "taixuan-gong") < 200 ->
        Helpers.render_to_player(conn, @low_skill)

      truthy?(Map.get(marks, @learned_key)) ->
        Helpers.render_to_player(conn, @known)

      true ->
        attempt(conn, character, stats, vitals, combat, marks)
    end
  end

  defp attempt(conn, character, stats, vitals, combat, marks) do
    vitals2 = Vitals.damage(vitals, :jing, 95)
    combat2 = Combat.start_busy(combat, 3 + :rand.uniform(5) - 1)

    if :rand.uniform(6) == 1 do
      count = (Map.get(marks, @count_key) || 0) + 1

      if count >= @count_limit do
        marks = marks |> Map.delete(@count_key) |> Map.put(@learned_key, 1)
        stats2 = boost_skills(stats)

        character = %{
          character
          | meta: %{
              character.meta
              | marks: marks,
                stats: stats2,
                vitals: vitals2,
                combat: combat2
            }
        }

        conn
        |> Helpers.render_to_player(@enlightened)
        |> Helpers.render_to_player(@learned)
        |> put_character(character)
      else
        marks = Map.put(marks, @count_key, count)

        character = %{
          character
          | meta: %{character.meta | marks: marks, vitals: vitals2, combat: combat2}
        }

        conn
        |> Helpers.render_to_player(@progress)
        |> put_character(character)
      end
    else
      character = %{character | meta: %{character.meta | vitals: vitals2, combat: combat2}}

      conn
      |> Helpers.render_to_player(@no_effect)
      |> put_character(character)
    end
  end

  # LPC `can_improve_skill` + `improve_skill(..., 1500000)` 三项：
  # ex 以等级表达成长，达标各 +1 级。
  defp boost_skills(stats) do
    Enum.reduce(["force", "taixuan-gong", "martial-cognize"], stats, fn skill, acc ->
      {acc2, _improved} = LearnGate.improve_skill(acc, skill)
      acc2
    end)
  end

  defp truthy?(v), do: not (is_nil(v) or v == false or v == 0 or v == "")
end
