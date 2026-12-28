defmodule Kantele.World.RoomActions.Xiakedao.Shidong10.Canwu do
  @moduledoc """
  侠客岛石室十（`d/xiakedao/shidong10.c`）的 `do_canwu`
  （`add_action("do_canwu", "canwu")`）。

  `canwu <太玄激劲|乘风破浪|白首太玄经|混天一气> from bi`：四项太玄绝学渐进领悟。
  门序照抄 LPC：参数形式 `%s from %s`、非忙/非战斗、绝学名合法、`where == "bi"`、
  不识字、`force >= 240`、`max_neili >= 6000`、`jing >= 100`、
  `taixuan-gong >= 200`、尚未习得该绝学（`can_perform/taixuan-gong/<key>`）。
  忙/战斗判断在 `witch`/`where` 之前，与 LPC 一致。

  通过后扣 `jing 95`、`start_busy(2 + random(4))`，按各自概率掷骰：

  | 绝学 mark | 概率 | 累计次数 | 进度 busy |
  | --- | --- | --- | --- |
  | `xuan`（太玄激劲） | 1/13 | 60 | 2 + random(4) |
  | `hun`（混天一气） | 1/4 | 30 | 2 + random(4) |
  | `po`（乘风破浪） | 1/12 | 70 | 2 + random(4) |
  | `jing`（白首太玄经） | 1/20 | 100 | 4 + random(4) |

  习得时置 `can_perform/taixuan-gong/<key>`、清计数并奖励三项技能各 +1 级。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{Combat, LearnGate, Stats, Vitals}
  alias Kantele.World.RoomActions.Helpers

  @configs %{
    "太玄激劲" => %{
      mark: "xuan",
      chance: 13,
      limit: 60,
      counter: "taixuan_perform/xuan/count",
      busy_extra: {2, 4}
    },
    "混天一气" => %{
      mark: "hun",
      chance: 4,
      limit: 30,
      counter: "taixuan_perform/hun/count",
      busy_extra: {2, 4}
    },
    "乘风破浪" => %{
      mark: "po",
      chance: 12,
      limit: 70,
      counter: "taixuan_perform/po/count",
      busy_extra: {2, 4}
    },
    "白首太玄经" => %{
      mark: "jing",
      chance: 20,
      limit: 100,
      counter: "taixuan_perform/bai/count",
      busy_extra: {4, 4}
    }
  }

  @what "什么？\n"
  @invalid "干什么？\n"
  @busy "你现在正忙着呢。\n"
  @fighting "你在战斗哦？！小心，来了！！！\n"
  @wrong_witch "你想参悟什么？\n"
  @wrong_where "这里没什么给你参悟的啊！\n"
  @literate "你对着石壁想了半天也没发现什么！\n"
  @low_force "你的内功修为不够，无法贯通石壁上的绝学！\n"
  @low_neili "你的内力修为不足，无法贯通石壁上的绝学！\n"
  @low_jing "你的精力无法集中，无法领悟石壁上的绝学！\n"
  @low_skill "你对太玄功所知实在有限，无法领悟石壁上的绝学！\n"
  @known "这项绝学你不是已经会了吗？\n"
  @enlightened "猛然间，你一声长啸，胸中豁然贯通，再无疑虑。\n"
  @progress "你对「%{witch}」这招有了新的认识，但是仍有许多不解之处。\n"
  @no_effect "你试图从石壁上研究有关「%{witch}」的内容，但却没什么效果！\n"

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
    combat = character.meta.combat || %Combat{}

    cond do
      Combat.busy?(combat) ->
        Helpers.render_to_player(conn, @busy)

      Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, @fighting)

      true ->
        cfg = @configs[witch]

        cond do
          is_nil(cfg) ->
            Helpers.render_to_player(conn, @wrong_witch)

          where != "bi" ->
            Helpers.render_to_player(conn, @wrong_where)

          true ->
            canwu_unlocked(conn, character, combat, witch, cfg)
        end
    end
  end

  defp canwu_unlocked(conn, character, combat, witch, cfg) do
    stats = character.meta.stats || Stats.new()
    vitals = character.meta.vitals || Vitals.new()
    env = character.meta.env || %{}
    marks = character.meta.marks || %{}
    learned_key = "can_perform/taixuan-gong/" <> cfg.mark

    cond do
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

      truthy?(Map.get(marks, learned_key)) ->
        Helpers.render_to_player(conn, @known)

      true ->
        attempt(conn, character, stats, vitals, combat, marks, witch, cfg, learned_key)
    end
  end

  defp attempt(conn, character, stats, vitals, combat, marks, witch, cfg, learned_key) do
    vitals2 = Vitals.damage(vitals, :jing, 95)
    combat2 = Combat.start_busy(combat, 2 + :rand.uniform(4) - 1)

    if :rand.uniform(cfg.chance) == 1 do
      count = (Map.get(marks, cfg.counter) || 0) + 1

      if count >= cfg.limit do
        marks = marks |> Map.delete(cfg.counter) |> Map.put(learned_key, 1)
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
        |> Helpers.render_to_player("你终于通晓了绝学「" <> witch <> "」。\n")
        |> put_character(character)
      else
        {base, range} = cfg.busy_extra
        combat3 = Combat.start_busy(combat2, base + :rand.uniform(range) - 1)
        marks = Map.put(marks, cfg.counter, count)

        character = %{
          character
          | meta: %{character.meta | marks: marks, vitals: vitals2, combat: combat3}
        }

        conn
        |> Helpers.render_to_player(String.replace(@progress, "%{witch}", witch))
        |> put_character(character)
      end
    else
      character = %{character | meta: %{character.meta | vitals: vitals2, combat: combat2}}

      conn
      |> Helpers.render_to_player(String.replace(@no_effect, "%{witch}", witch))
      |> put_character(character)
    end
  end

  defp boost_skills(stats) do
    Enum.reduce(["force", "taixuan-gong", "martial-cognize"], stats, fn skill, acc ->
      {acc2, _improved} = LearnGate.improve_skill(acc, skill)
      acc2
    end)
  end

  defp truthy?(v), do: not (is_nil(v) or v == false or v == 0 or v == "")
end
