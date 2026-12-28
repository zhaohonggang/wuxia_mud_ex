defmodule Kantele.World.RoomActions.Hengyang.TianquanHole.Xue do
  @moduledoc """
  天泉洞（`d/hengyang/tianquan-hole.c`）的 `do_xue`（`add_action("do_xue","xue")`）。

  `xue bi` / `xue 石壁`：融合紫盖/芙蓉/衡山三家剑法悟出「无神剑」。
  门控：`zigai-jianfa>=100`、`furong-jianfa>=120`、`hengshan-jianfa>=120`、
  `literate>=300`、`max_neili>=5000`、`sword>wushen-jian`、`wushen-jian<120`、
  `jing>10`、`neili>25`、`qi>30`。成功提升 `wushen-jian`
  `(sword + literate) / 2`，扣 qi 25 / jing 10 / neili 25。

  LPC 原文见 `d/hengyang/tianquan-hole.c:98-182`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @skill "wushen-jian"
  @cost_qi 25
  @cost_neili 25
  @cost_jing 10
  @texts %{
    busy: "你现在正忙着呢。\n",
    unknown: "石壁上的剑法像是几种剑法融合在一起的，你看来看去，不知所措。\n",
    not_mastered: "石壁上的剑法你似乎学过一点，但是还是不能融会贯通。\n",
    literate: "也许是你的悟性太差，虽然学过上面的剑法，但还是将其不能融会贯通。\n",
    neili: "你的内力修为太差，无法练习石壁上的剑法。\n",
    base: "你的基础太差了，石壁上的剑法只能学到这个程度。\n",
    jing: "你的精力无法集中。\n",
    neili_low: "你的内力不足，无法继续练习。\n",
    qi: "你的体力不足，无法继续练习。\n",
    done: "石壁上的剑法你已全部领悟，以后就靠自己勤加练习了。\n",
    success: "你以手作剑，将石壁上的剑法练习了一遍，觉得渐有所悟。\n"
  }

  @impl true
  def run(conn, %{trailing: arg}) do
    if String.trim(arg || "") not in ["bi", "石壁"] do
      :not_handled
    else
      do_xue(conn)
    end
  end

  def run(_conn, _params), do: :not_handled

  defp do_xue(conn) do
    c = Helpers.current(conn)
    stats = c.meta.stats || Stats.new()
    vitals = c.meta.vitals || Vitals.new()
    combat = c.meta.combat || %Combat{}

    zigai = Stats.skill(stats, "zigai-jianfa") || 0
    furong = Stats.skill(stats, "furong-jianfa") || 0
    hengshan = Stats.skill(stats, "hengshan-jianfa") || 0
    wushen = Stats.skill(stats, @skill) || 0
    sword = Stats.skill(stats, "sword") || 0
    literate = Stats.skill(stats, "literate") || 0

    cond do
      Combat.busy?(combat) or Combat.fighting?(combat) ->
        deny(conn, :busy)

      zigai == 0 or furong == 0 or hengshan == 0 ->
        deny(conn, :unknown)

      zigai < 100 or furong < 120 or hengshan < 120 ->
        deny(conn, :not_mastered)

      literate < 300 ->
        deny(conn, :literate)

      (vitals.max_neili || 0) < 5000 ->
        deny(conn, :neili)

      sword <= wushen ->
        deny(conn, :base)

      (vitals.jing || 0) <= @cost_jing ->
        deny(conn, :jing)

      (vitals.neili || 0) <= @cost_neili ->
        deny(conn, :neili_low)

      (vitals.qi || 0) <= @cost_qi + 5 ->
        deny(conn, :qi)

      wushen >= 120 ->
        deny(conn, :done)

      true ->
        lvl_add = div(sword + literate, 2)

        stats2 =
          if LearnGate.can_improve_skill?(stats, @skill) and lvl_add > 0 do
            Enum.reduce(1..lvl_add, stats, fn _, acc ->
              {acc2, _improved} = SkillUpgrade.improve(acc, @skill)
              acc2
            end)
          else
            stats
          end

        vitals2 =
          vitals
          |> Vitals.damage(:qi, @cost_qi)
          |> Vitals.damage(:jing, @cost_jing)
          |> Map.update(:neili, 0, &max((&1 || 0) - @cost_neili, 0))

        c = %{c | meta: %{c.meta | stats: stats2, vitals: vitals2}}

        conn
        |> Helpers.render_to_player(@texts.success)
        |> put_character(c)
    end
  end

  defp deny(conn, key), do: Helpers.render_to_player(conn, Map.fetch!(@texts, key))
end
