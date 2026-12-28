defmodule Kantele.World.ItemActions.TulongBookDu do
  @moduledoc """
  屠龙区四册秘笈的 `do_du` 研读（`#63`）。

  对应 LPC：
  - `d/tulong/obj/miji.c`：`add_action("do_du", "du")` + `add_action("do_du", "study")`
    降龙十八掌秘笈（`dragon-strike`，80..249）
  - `d/tulong/obj/yishu.c`：`add_action("do_du", "du")` + `add_action("do_du", "study")`
    武穆遗书（`craft-cognize`，上限 299）
  - `d/tulong/tulong/obj/ling1.c`：`add_action("do_du", "yanjiu")` +
    `add_action("do_du", "research")` 圣火令（`shenghuo-ling`，上限 49，需梵文 199）
  - `d/tulong/obj/zhenjing.c`：`add_action("do_du", "yanjiu")` +
    `add_action("do_du", "research")` 九阴真经（`research|yanjiu <技能> from <九阴真经>`，
    四门技能，需梵文 199 + 实战经验 500000）

  四者共享「忙/战斗/识字/气精/实战经验/技能区间」门控骨架，但**具体文案、
  门序与阈值各不相同**，故按物品定义 id 分派，逐条对照 LPC 原文实现。

  ## 与 LPC 的差异

  - `improve_skill(skill, points)` 按项目统一约定
    （见 `Kantele.World.ItemActions.TiezhangZhangpuDu`）折算为等级 +1/次，
    受 `LearnGate.can_improve_skill?/2` 收敛。
  - `receive_damage("qi"/"jing", N)` 经 `Kantele.Feature.Damage.receive_damage/3`
    落地（气/精不会降到 0 以下触发死亡）。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.Records
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Feature.Damage
  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers

  @busy "你现在正忙着呢。\n"
  @fighting "你无法在战斗中专心下来研读新知！\n"
  @what "你要读什么？\n"
  @illiterate "你是个文盲，先学点文化(literate)吧。\n"
  @tired "你现在过于疲倦，无法专心下来研读新知。\n"
  @zhenjing_format "研究九阴真经的指令格式：\nresearch|yanjiu <技能> from <九阴真经>\n"
  @zhenjing_skills "你可以从九阴真经里研究到易筋锻骨（yijin-duangu），蛇行狸翻（shexing-lifan），\n催心掌（cuixin-zhang）以及九阴白骨爪（jiuyin-baiguzhao）。\n\n"
  @zhenjing_success %{
    "yijin-duangu" => "你仔细研读九阴真经，对真经里所记载的易筋锻骨颇有心得。\n",
    "shexing-lifan" => "你仔细研读九阴真经，对真经里所记载的蛇行狸翻轻功颇有心得。\n",
    "cuixin-zhang" => "你仔细研读九阴真经，对真经里所记载的催心掌颇有心得。\n",
    "jiuyin-baiguzhao" => "你仔细研读九阴真经，对真经里所记载的九阴白骨爪颇有心得。\n"
  }

  @impl true
  def run(conn, %{trailing: arg, item: item, room_id: room_id}) do
    case Map.get(item, :id) do
      id when id in ["tulong:miji", "tulong:items.miji"] ->
        run_simple(conn, item, arg, room_id, :miji)

      id when id in ["tulong:yishu", "tulong:items.yishu"] ->
        run_simple(conn, item, arg, room_id, :yishu)

      id when id in ["tulong:ling1", "tulong:items.ling1"] ->
        run_simple(conn, item, arg, room_id, :ling1)

      id when id in ["tulong:zhenjing", "tulong:items.zhenjing"] ->
        run_zhenjing(conn, item, arg, room_id)

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  # ---- miji / yishu / ling1 ----

  defp run_simple(conn, item, arg, room_id, kind) do
    if is_binary(arg) and String.trim(arg) in args_for(kind) do
      arg = String.trim(arg)
      char = Helpers.current(conn)
      stats = char.meta.stats || Stats.new()
      vitals = char.meta.vitals || Vitals.new()

      cond do
        Combat.busy?(char.meta.combat) ->
          Helpers.render_to_player(conn, @busy)

        Combat.fighting?(char.meta.combat) ->
          Helpers.render_to_player(conn, @fighting)

        not Item.matches?(item, arg) ->
          Helpers.render_to_player(conn, @what)

        Stats.skill(stats, "literate") < 1 ->
          Helpers.render_to_player(conn, @illiterate)

        true ->
          case kind do
            :ling1 ->
              # 圣火令的梵文门槛在 vision 广播之前（LPC ling1.c:57-60）
              if Stats.skill(stats, "sanscrit") < 199 do
                Helpers.render_to_player(conn, "你的梵文水平太低，无法看懂圣火令里所记载的内容。\n")
              else
                simple_after_literate(conn, char, stats, vitals, room_id, kind)
              end

            _ ->
              simple_after_literate(conn, char, stats, vitals, room_id, kind)
          end
      end
    else
      # LPC `if (!(arg == ...)) return 0;`
      :not_handled
    end
  end

  defp args_for(:miji), do: ["xianglong miji", "book", "miji"]
  defp args_for(:yishu), do: ["wumu yishu", "book", "yishu"]
  defp args_for(:ling1), do: ["shenghuo ling", "shenghuo", "ling"]

  defp simple_after_literate(conn, char, stats, vitals, room_id, kind) do
    conn = Helpers.broadcast_except(conn, room_id, "#{char.name}#{vision_suffix(kind)}")

    skill = skill_of(kind)
    level = Stats.skill(stats, skill)

    cond do
      (vitals.jing || 0) < 80 or (vitals.qi || 0) < 80 ->
        Helpers.render_to_player(conn, @tired)

      (stats.combat_exp || 0) < 100_000 or
          (stats.combat_exp || 0) < div(level * level * level, 10) ->
        Helpers.render_to_player(conn, exp_failure(kind))

      true ->
        cond do
          kind == :miji and level > 249 ->
            Helpers.render_to_player(
              conn,
              "你研读了一会儿，但是发现秘笈中的内容对你而言都太浅了，没有学到任何东西。\n"
            )

          kind == :miji and level < 80 ->
            Helpers.render_to_player(
              conn,
              "你研读了一会儿，但是发现秘笈中的内容深奥无比，没有学到任何东西。\n"
            )

          kind == :yishu and level > 299 ->
            Helpers.render_to_player(
              conn,
              "你发现对于武穆遗书上的兵法要诣已经了然于胸，完全掌握了。\n"
            )

          kind == :ling1 and level > 49 ->
            Helpers.render_to_player(
              conn,
              "你研读了一会儿，但是发现圣火令上所记载的对你而言都太浅了，没有学到任何东西。\n"
            )

          true ->
            finish_read(
              conn,
              char,
              skill,
              div(Stats.skill(stats, "literate"), 5) + 1,
              success_text(kind)
            )
        end
    end
  end

  defp vision_suffix(:miji), do: "正专心地研读降龙十八掌秘笈。\n"
  defp vision_suffix(:yishu), do: "正专心地研读武穆遗书。\n"
  defp vision_suffix(:ling1), do: "正专心地研读圣火令。\n"

  defp skill_of(:miji), do: "dragon-strike"
  defp skill_of(:yishu), do: "craft-cognize"
  defp skill_of(:ling1), do: "shenghuo-ling"

  defp exp_failure(:miji), do: "你的实战经验不足，无法看懂降龙十八掌秘笈中的内容。\n"
  defp exp_failure(:yishu), do: "你的实战经验不足，无法看懂武穆遗书中的内容。\n"
  defp exp_failure(:ling1), do: "你的实战经验不足，再怎么读也没用。\n"

  defp success_text(:miji), do: "你仔细研读降龙十八掌秘笈，颇有心得。\n"
  defp success_text(:yishu), do: "你仔细研读武穆遗书中兵法，颇有心得。\n"
  defp success_text(:ling1), do: "你研读圣火令，颇有心得。\n"

  # ---- zhenjing（九阴真经） ----

  defp run_zhenjing(conn, item, arg, room_id) do
    arg = if is_binary(arg), do: String.trim(arg), else: ""

    cond do
      arg == "" or arg in Map.keys(@zhenjing_success) or
          arg in ["jiuyin zhenjing", "zhenjing"] ->
        Helpers.render_to_player(conn, @zhenjing_format)

      true ->
        case parse_from(arg) do
          {skill, book} ->
            zhenjing_research(conn, item, skill, book, room_id)

          nil ->
            :not_handled
        end
    end
  end

  defp zhenjing_research(conn, item, skill, book, room_id) do
    char = Helpers.current(conn)
    stats = char.meta.stats || Stats.new()
    vitals = char.meta.vitals || Vitals.new()

    cond do
      Combat.busy?(char.meta.combat) ->
        Helpers.render_to_player(conn, @busy)

      Combat.fighting?(char.meta.combat) ->
        Helpers.render_to_player(conn, @fighting)

      Stats.skill(stats, "literate") < 1 ->
        Helpers.render_to_player(conn, @illiterate)

      not Item.matches?(item, book) ->
        Helpers.render_to_player(conn, "这里没有这本书。\n")

      skill not in Map.keys(@zhenjing_success) ->
        Helpers.render_to_player(conn, @zhenjing_skills)

      Stats.skill(stats, "sanscrit") < 199 ->
        Helpers.render_to_player(conn, "你的梵文水平太低，无法看懂真经里所记载的内容。\n")

      (stats.combat_exp || 0) < 500_000 ->
        Helpers.render_to_player(conn, "你的实战经验不足，再怎么读也没用。\n")

      (vitals.jing || 0) < 101 or (vitals.qi || 0) < 101 ->
        Helpers.render_to_player(conn, @tired)

      true ->
        level = Stats.skill(stats, skill)

        cond do
          (stats.combat_exp || 0) < div(level * level * level, 10) ->
            Helpers.render_to_player(conn, "你的实战经验不足，再怎么读也没用。\n")

          level > 199 ->
            Helpers.render_to_player(
              conn,
              "你研读了一会儿，但是发现上面所说的对你而言都太浅了，没有学到任何东西。\n"
            )

          true ->
            conn = Helpers.broadcast_except(conn, room_id, "#{char.name}正专心地研读九阴真经。\n")

            finish_read(
              conn,
              char,
              skill,
              div(stats.int || 0, 4) + 1,
              Map.fetch!(@zhenjing_success, skill),
              qi: 100,
              jing: 100
            )
        end
    end
  end

  defp parse_from(arg) do
    case Regex.run(~r/^\s*(\S+)\s+from\s+(.+?)\s*$/u, arg) do
      [_, skill, book] -> {skill, book}
      _ -> nil
    end
  end

  # ---- 共用结算：扣气/精 + 升技能 + 输出文案 ----

  defp finish_read(conn, char, skill, points, text, opts \\ []) do
    qi_cost = Keyword.get(opts, :qi, 50)
    jing_cost = Keyword.get(opts, :jing, 50)

    {:ok, char} = Damage.receive_damage(char, :qi, qi_cost)
    {:ok, char} = Damage.receive_damage(char, :jing, jing_cost)

    stats = char.meta.stats
    vitals = char.meta.vitals

    stats =
      if points > 0 and LearnGate.can_improve_skill?(stats, skill) do
        Enum.reduce(1..points, stats, fn _, acc ->
          {acc2, _improved} = SkillUpgrade.improve(acc, skill)
          acc2
        end)
      else
        stats
      end

    char = %{char | meta: %{char.meta | stats: stats, vitals: vitals}}
    Records.save(char)

    conn
    |> put_character(char)
    |> Helpers.render_to_player(text)
    |> then(fn conn ->
      {stats, notices} = Stats.take_notices(stats)
      char = %{Helpers.current(conn) | meta: %{Helpers.current(conn).meta | stats: stats}}

      case SkillUpgrade.notices_text(notices) do
        "" -> put_character(conn, char)
        notice -> put_character(conn, char) |> Helpers.render_to_player(notice)
      end
    end)
  end
end
