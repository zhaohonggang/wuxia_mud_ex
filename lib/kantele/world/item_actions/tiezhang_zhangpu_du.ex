defmodule Kantele.World.ItemActions.TiezhangZhangpuDu do
  @moduledoc """
  铁掌帮铁掌掌谱（`tiezhang:zhangpu`）的 `do_du`（`add_action("do_du", "du")` +
  `add_action("do_du", "study")`）。

  LPC 原文（`d/tiezhang/obj/zhangpu.c`）：先 `if (!id(arg)) return 0;`，随后按序门控：

      where->query("pigging")            → 「你还是专心拱猪吧！」
      me->is_busy()                      → 「你现在正忙着呢。」
      me->is_fighting()                  → 「你无法在战斗中专心下来研读新知！」
      !query_skill("literate", 1)        → 「你是个文盲，先学点文化(literate)吧。」
      query("jing") < 30                 → 「你现在过于疲倦，无法专心下来研读新知。」
      tie-zhang > 120                    → 「……太浅显了，没有学到任何东西。」
      tie-zhang < 50                     → 「……太深奥了，没有学到任何东西。」
      neili_lost：>100→30 / >60→20 / else 10
      neili < neili_lost                 → 「你内力不够，无法钻研这么高深的武功。」
      combat_exp < level^3 / 10          → 「你的实战经验不足，再怎么读也没用。」
      random(3) 旁观文案（排除行动者）
      receive_damage("jing", 25)
      neili -= neili_lost
      improve_skill("tie-zhang", int + 10)
      write("你研读《铁掌掌谱》，颇有心得。\\n")

  ## 移植要点

  - `pigging` 房间标志走 `Kantele.World.room_flags/1`。
  - `receive_damage` / 扣 neili 走 `Kantele.Feature.Damage.receive_damage/3` 与
    `Vitals` 更新。
  - `improve_skill(skill, points)` 按项目约定（同 `gaibang/mishi/think.ex`、
    `gumu/taiyi2/swim.ex`）循环 `points` 次 `SkillUpgrade.improve/2`，每次 +1 级，
    受 `LearnGate.can_improve_skill?/2` 收敛。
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

  @skill "tie-zhang"

  @pigging "你还是专心拱猪吧！\n"
  @busy "你现在正忙着呢。\n"
  @fighting "你无法在战斗中专心下来研读新知！\n"
  @illiterate "你是个文盲，先学点文化(literate)吧。\n"
  @low_jing "你现在过于疲倦，无法专心下来研读新知。\n"
  @too_shallow "你研读了一会儿，但是发现上面所说的对你而言都太浅显了，没有学到任何东西。\n"
  @too_deep "你研读了一会儿，但是发现上面所述的对你而言都太深奥了，没有学到任何东西。\n"
  @low_neili "你内力不够，无法钻研这么高深的武功。\n"
  @low_exp "你的实战经验不足，再怎么读也没用。\n"
  @improve_text "你研读《铁掌掌谱》，颇有心得。\n"

  @vision_lines [
    "{name}翻出一本书在读。\n",
    "{name}一边读书，浑身骨骼一边发出咯咯的脆响。\n",
    "{name}的脸色时红时青，阴晴不定。\n"
  ]

  @impl true
  def run(conn, %{trailing: arg, item: item, room_id: room_id}) do
    if is_binary(arg) and String.trim(arg) != "" and Item.matches?(item, arg) do
      study(conn, room_id)
    else
      :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp study(conn, room_id) do
    char = Helpers.current(conn)
    stats = char.meta.stats || Stats.new()
    vitals = char.meta.vitals || Vitals.new()

    cond do
      "pigging" in Kantele.World.room_flags(room_id) ->
        Helpers.render_to_player(conn, @pigging)

      Combat.busy?(char.meta.combat) ->
        Helpers.render_to_player(conn, @busy)

      Combat.fighting?(char.meta.combat) ->
        Helpers.render_to_player(conn, @fighting)

      Stats.skill(stats, "literate") < 1 ->
        Helpers.render_to_player(conn, @illiterate)

      (vitals.jing || 0) < 30 ->
        Helpers.render_to_player(conn, @low_jing)

      Stats.skill(stats, @skill) > 120 ->
        Helpers.render_to_player(conn, @too_shallow)

      Stats.skill(stats, @skill) < 50 ->
        Helpers.render_to_player(conn, @too_deep)

      true ->
        do_study(conn, char, stats, vitals, room_id)
    end
  end

  defp do_study(conn, char, stats, vitals, room_id) do
    level = Stats.skill(stats, @skill)

    neili_lost =
      cond do
        level > 100 -> 30
        level > 60 -> 20
        true -> 10
      end

    cond do
      (vitals.neili || 0) < neili_lost ->
        Helpers.render_to_player(conn, @low_neili)

      (stats.combat_exp || 0) < div(level * level * level, 10) ->
        Helpers.render_to_player(conn, @low_exp)

      true ->
        do_improve(conn, char, stats, vitals, level, neili_lost, room_id)
    end
  end

  defp do_improve(conn, char, stats, vitals, level, neili_lost, room_id) do
    roll = :rand.uniform(3) - 1
    vision = Enum.at(@vision_lines, roll) |> String.replace("{name}", to_string(char.name))

    conn =
      Helpers.broadcast_vision(conn, room_id, vision, exclude_actor: true)

    {:ok, char} = Damage.receive_damage(char, :jing, 25)

    # 重新取 damage 后的 stats/vitals（receive_damage 可能改 meta）
    stats = char.meta.stats || stats
    vitals = char.meta.vitals || vitals

    vitals = %{vitals | neili: max((vitals.neili || 0) - neili_lost, 0)}

    points = (stats.int || 0) + 10

    stats =
      if points > 0 and LearnGate.can_improve_skill?(stats, @skill) do
        Enum.reduce(1..points, stats, fn _, acc ->
          {acc2, _improved} = SkillUpgrade.improve(acc, @skill)
          acc2
        end)
      else
        stats
      end

    char = %{char | meta: %{char.meta | stats: stats, vitals: vitals}}
    Records.save(char)

    conn
    |> put_character(char)
    |> Helpers.render_to_player(@improve_text)
    |> then(fn conn ->
      # LPC `improve_skill` 的 `skill_improved` 私有文案由 SkillUpgrade 侧载到
      # stats.skill_notices；有则一并输出（与命令层 take_notices 约定一致）。
      {stats, notices} = Stats.take_notices(stats)
      char = %{Helpers.current(conn) | meta: %{Helpers.current(conn).meta | stats: stats}}
      conn = put_character(conn, char)

      case SkillUpgrade.notices_text(notices) do
        "" -> conn
        text -> Helpers.render_to_player(conn, text)
      end
    end)
  end
end
