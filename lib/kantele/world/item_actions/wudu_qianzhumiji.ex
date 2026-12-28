defmodule Kantele.World.ItemActions.WuduQianzhumiji do
  @moduledoc """
  #65 `d/wudu/obj/qianzhumiji.c`（千蛛万毒手秘笈）的 `do_du` / `do_yanjiu`。

  - `du miji|qianzhu miji|book` → 提示可研究；
  - `research|yanjiu <suck|zhugu|wan> from <千蛛万毒手秘笈>` → 识字/忙/战斗/
    气精/潜能门控 → 扣气精各 30、潜能 1、`start_busy(2)`，1 秒后由
    `trap/effect` 的 `{:wudu_perform, "qianzhu-wandushou", skill}` 伪效果结算
    5 项 thresholds + `random(N) <= 5` 成功判定，成功后授予 `can_perform` 标记。

  `improve_skill(..., 5000000)` 按项目统一约定（LearnGate + SkillUpgrade 逐点）
  折算为技能提升，见 `TulongBookDu`。
  """

  use Kantele.World.ItemAction

  alias Kalevala.Event
  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Wudu.Common

  @format "研究千蛛万毒手秘笈指令格式：\nresearch|yanjiu <绝技> from <千蛛万毒手秘笈>\n"
  @skills "你可以从千蛛万毒手秘笈里研究到吸毒练功法门（suck）、蛛蛊决（zhugu）以及万蛊噬天绝技（wan）。\n\n"

  @configs %{
    "suck" => %{
      chapter: "吸毒练功",
      why: "练毒的窍门",
      thresholds: {100, 100, 100, 150, 1000},
      chance: 100,
      learned: "你已经学会了千蛛万毒手练毒的窍门。\n",
      success: "你学会了如何运用千蛛万毒手吸毒练功。\n",
      insight: "\n你仔细研读千蛛万毒手秘笈，终于领悟了吸毒练功的窍门所在。\n",
      fail: "你对吸毒练功似有所悟，但还是不够深刻，看来还需继续研读才行。\n"
    },
    "zhugu" => %{
      chapter: "蛛蛊决",
      why: "蛛蛊决",
      thresholds: {130, 130, 130, 200, 1500},
      chance: 150,
      learned: "你已经学会了「蛛蛊决」这一招。\n",
      success: "你学会了「蛛蛊决」这一招。\n",
      insight: "\n你仔细研读千蛛万毒手秘笈，终于领悟了蛛蛊决的窍门所在。\n",
      fail: "你对蛛蛊决似有所悟，但还是不够深刻，看来还需继续研读才行。\n"
    },
    "wan" => %{
      chapter: "万蛊噬天",
      why: "万蛊噬天",
      thresholds: {220, 220, 200, 300, 3500},
      chance: 200,
      learned: "你已经学会了「万蛊噬天」这一招。\n",
      success: "你学会了「万蛊噬天」这一招。\n",
      insight: "\n你仔细研读千蛛万毒手秘笈，终于领悟了万蛊噬天的窍门所在。\n",
      fail: "你对万蛊噬天似有所悟，但还是不够深刻，看来还需继续研读才行。\n"
    }
  }

  @impl true
  def run(conn, %{verb: "du", trailing: arg, item: item}) do
    arg = if is_binary(arg), do: String.trim(arg), else: ""

    cond do
      arg == "" ->
        :not_handled

      arg in ["miji", "qianzhu miji", "book"] and Item.matches?(item, arg) ->
        Helpers.render_to_player(conn, "\n秘笈里记载了不少千蛛万毒手的绝招窍门，你可以试着研究研究。\n")

      true ->
        :not_handled
    end
  end

  def run(conn, %{verb: verb, trailing: arg, item: item, room_id: room_id})
      when verb in ["yanjiu", "research"] do
    arg = if is_binary(arg), do: String.trim(arg), else: ""

    cond do
      arg == "" ->
        Helpers.render_to_player(conn, @format)

      arg in ["suck", "wan", "zhugu", "miji", "book", "qianzhu miji"] ->
        Helpers.render_to_player(conn, @format)

      true ->
        case Regex.run(~r/^\s*(\S+)\s+from\s+(.+?)\s*$/u, arg) do
          [_, skill, book] -> research(conn, skill, book, item, room_id)
          _ -> :not_handled
        end
    end
  end

  def run(_conn, _params), do: :not_handled

  defp research(conn, skill, book, item, room_id) do
    character = Helpers.current(conn)

    cond do
      Common.busy?(character) ->
        Helpers.render_to_player(conn, "你现在正忙着呢。\n")

      Common.fighting?(character) ->
        Helpers.render_to_player(conn, "你无法在战斗中专心下来研读新知！\n")

      Common.skill(character, "literate") < 1 ->
        Helpers.render_to_player(conn, "你是个文盲，先学点文化(literate)吧。\n")

      not Item.matches?(item, book) ->
        Helpers.render_to_player(conn, "这里没有这本书。\n")

      not Map.has_key?(@configs, skill) ->
        Helpers.render_to_player(conn, @skills)

      Common.jing(character) < 50 or Common.qi(character) < 50 ->
        Helpers.render_to_player(conn, "你现在过于疲倦，无法专心研读。\n")

      true ->
        cfg = @configs[skill]

        cond do
          Common.can_perform?(character, "qianzhu-wandushou", skill) ->
            Helpers.render_to_player(conn, cfg.learned)

          Common.potential(character) < 1 ->
            Helpers.render_to_player(conn, "你研读了一会儿，觉得有点迷糊，看来是自己的潜能不够了。\n")

          true ->
            conn
            |> Helpers.broadcast_except(room_id, "#{character.name}正专心地研读千蛛万毒手秘笈。\n")
            |> Helpers.render_to_player("\n你仔细的研读千蛛万毒手秘笈#{cfg.chapter}这一章节。\n")
            |> Common.damage_vital(:qi, 30)
            |> Common.damage_vital(:jing, 30)
            |> deduct_potential()
            |> Common.start_busy(2)
            |> schedule_perform(character.pid, skill)
        end
    end
  end

  defp deduct_potential(conn) do
    stats = Common.stats(Helpers.current(conn))
    Common.put_stats(conn, %{stats | potential: max(0, (stats.potential || 0) - 1)})
  end

  defp schedule_perform(conn, pid, skill) do
    if is_pid(pid) do
      :timer.apply_after(1000, __MODULE__, :fire_perform, [pid, skill])
    end

    conn
  end

  @doc "`:timer.apply_after/4` 回调：向角色进程投递研读成功判定伪效果。"
  def fire_perform(pid, skill) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:wudu_perform, "qianzhu-wandushou", skill}]}
    })
  end

  def fire_perform(_pid, _skill), do: :ok

  @doc "角色进程内结算（由 `TrapEvent` 调用）。"
  def finish_perform(conn, "qianzhu-wandushou", skill) do
    cfg = @configs[skill]

    if is_nil(cfg) do
      conn
    else
      character = Common.current(conn)
      {qz, hand, poison, force, max_neili} = cfg.thresholds

      cond do
        Common.skill(character, "qianzhu-wandushou") < qz ->
          threshold_fail(conn, "千蛛万毒手", cfg.why)

        Common.skill(character, "hand") < hand ->
          threshold_fail(conn, "基本手法", cfg.why)

        Common.skill(character, "poison") < poison ->
          threshold_fail(conn, "基本毒技", cfg.why)

        Common.skill(character, "force") < force ->
          force_fail(conn, cfg.why)

        Common.max_neili(character) < max_neili ->
          force_fail(conn, cfg.why)

        :rand.uniform(cfg.chance) > 5 ->
          Helpers.render_to_player(conn, cfg.fail)

        true ->
          conn
          |> Common.gain_skill("qianzhu-wandushou", 1)
          |> Common.gain_skill("poison", 1)
          |> Common.grant_perform("qianzhu-wandushou", skill)
          |> Common.render(cfg.success)
          |> Common.render(cfg.insight)
      end
    end
  end

  def finish_perform(conn, _skill, _perform), do: conn

  defp threshold_fail(conn, what, why) do
    Helpers.render_to_player(conn, "你研读了半天，发现自己对#{what}领悟不够，无法学会#{why}。\n")
  end

  defp force_fail(conn, why) do
    Helpers.render_to_player(conn, "你研读了半天，发现自己的内功火候太浅，无法学会#{why}。\n")
  end
end
