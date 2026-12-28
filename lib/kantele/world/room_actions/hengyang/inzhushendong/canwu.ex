defmodule Kantele.World.RoomActions.Hengyang.Inzhushendong.Canwu do
  @moduledoc """
  诸神仙洞内（`d/hengyang/inzhushendong.c`）的 `do_canwu`
  （`add_action("do_canwu", ({"canwu","think"}))`）。

  `canwu/think <pic1|pic2|pic3> from bi`：渐进领悟衡山五神剑三式绝学。
  门控：`martial-cognize>=220`、`force>=180`、`max_neili>=3000`、
  `jing>=100`、`wushen-jian>=180`、尚未习得该式、非忙/非战斗。
  每次扣 jing 95、`start_busy(2 + random(4))`，按 1/2、1/4、1/5 概率计数 +1；
  累计分别达 10/16/20 时习得「回峰蜿蜒势」「千剑纵横势」「五神朝元势」
  （`can_perform/wushen-jian/<hui|qian|shen>`）并大幅提升三项技能。

  LPC 原文见 `d/hengyang/inzhushendong.c:104-247`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @configs %{
    "pic1" => %{
      perform: "hui",
      name: "回峰蜿蜒势",
      chance: 2,
      max_count: 10,
      insight: "你对「回峰蜿蜒势」这招有了新的认识，但是仍有许多不解之处。\n",
      busy_extra: {1, 2}
    },
    "pic2" => %{
      perform: "qian",
      name: "千剑纵横势",
      chance: 4,
      max_count: 16,
      insight: "你对「千剑纵横势」这招有了新的认识，但是仍有许多不解之处。\n",
      busy_extra: {2, 3}
    },
    "pic3" => %{
      perform: "shen",
      name: "五神朝元势",
      chance: 5,
      max_count: 20,
      insight: "你对「五神朝元势」这招有了新的认识，但是仍有许多不解之处。\n",
      busy_extra: {2, 3}
    }
  }

  @impl true
  def run(conn, %{trailing: arg}) do
    arg = String.trim(arg || "")

    case String.split(arg, " from ", parts: 2) do
      [pic, "bi"] when is_map_key(@configs, pic) -> canwu(conn, pic)
      _ -> Helpers.render_to_player(conn, "你要参悟什么？\n")
    end
  end

  def run(conn, _params), do: conn

  defp canwu(conn, pic) do
    c = Helpers.current(conn)
    stats = c.meta.stats || Stats.new()
    vitals = c.meta.vitals || Vitals.new()
    combat = c.meta.combat || %Combat{}
    cfg = @configs[pic]
    learned_key = "can_perform/wushen-jian/" <> cfg.perform
    counter_key = "wushen_perform/" <> cfg.perform <> "/count"
    marks = c.meta.marks || %{}

    cond do
      Combat.busy?(combat) ->
        Helpers.render_to_player(conn, "你现在正忙着呢。\n")

      Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, "你在战斗哦？！小心，来了！！！\n")

      (Stats.skill(stats, "martial-cognize") || 0) < 220 ->
        Helpers.render_to_player(conn, "你的武学修养不够，无法领悟石壁上的武功！\n")

      (Stats.skill(stats, "force") || 0) < 180 ->
        Helpers.render_to_player(conn, "你的内功修为不够，无法贯通石壁上的绝学！\n")

      (vitals.max_neili || 0) < 3000 ->
        Helpers.render_to_player(conn, "你的内力修为不足，无法贯通石壁上的绝学！\n")

      (vitals.jing || 0) < 100 ->
        Helpers.render_to_player(conn, "你的精力无法集中，无法领悟石壁上的绝学！\n")

      (Stats.skill(stats, "wushen-jian") || 0) < 180 ->
        Helpers.render_to_player(conn, "你对衡山五神剑所知实在有限，无法领悟石壁上的绝学！\n")

      truthy?(Map.get(marks, learned_key)) ->
        Helpers.render_to_player(conn, "这项绝学你不是已经会了吗？\n")

      true ->
        attempt(conn, c, cfg, learned_key, counter_key, marks, vitals, combat)
    end
  end

  # Elixir 运算符优先级：`a || 0 < 220` 解析为 `a || (0 < 220)`，须用括号；
  # 上面几处已显式加括号，以下 attempt 负责掷骰与结算。
  defp attempt(conn, c, cfg, learned_key, counter_key, marks, vitals, combat) do
    vitals2 = Vitals.damage(vitals, :jing, 95)
    combat2 = Combat.start_busy(combat, 2 + :rand.uniform(4) - 1)

    if :rand.uniform(cfg.chance) == 1 do
      count = (Map.get(marks, counter_key) || 0) + 1
      marks = Map.put(marks, counter_key, count)

      if count >= cfg.max_count do
        marks = marks |> Map.delete(counter_key) |> Map.put(learned_key, 1)

        c2 = %{
          c
          | meta: %{
              c.meta
              | marks: marks,
                vitals: vitals2,
                combat: combat2,
                stats: boost_skills(c.meta.stats || Stats.new())
            }
        }

        conn
        |> Helpers.render_to_player("猛然间，你一声长啸，胸中豁然贯通，再无疑虑。\n")
        |> Helpers.render_to_player("你终于通晓了绝学「" <> cfg.name <> "」。\n")
        |> put_character(c2)
      else
        c2 = %{c | meta: %{c.meta | marks: marks, vitals: vitals2, combat: combat2}}
        conn |> Helpers.render_to_player(cfg.insight) |> put_character(c2)
      end
    else
      c2 = %{c | meta: %{c.meta | vitals: vitals2, combat: combat2}}

      conn
      |> Helpers.render_to_player("你试图从石壁上研究有关「衡山五神剑」的内容，但却没什么效果！\n")
      |> put_character(c2)
    end
  end

  defp boost_skills(stats) do
    Enum.reduce(["sword", "wushen-jian", "martial-cognize"], stats, fn skill, acc ->
      {acc2, _improved} = Kantele.Character.LearnGate.improve_skill(acc, skill)
      acc2
    end)
  end

  defp truthy?(v), do: not (is_nil(v) or v == false or v == 0)
end
