defmodule Kantele.Combat.Skills.Longxiang do
  @moduledoc """
  武学实装「longxiang」（源 longxiang.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：difficult_level, exert_function_file, practice_skill, skill_improved, valid_force
  - perform/exert 路由骨架见 tmp/perf_out/longxiang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "longxiang"

  @impl true
  def valid_enable(usage), do: usage in ["force"]

  # LPC `valid_learn(object me)`（源 longxiang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    gender = gender_of(character)

    cond do
      Stats.skill(stats, "force") < 70 ->
        {:error, "你的基本内功火候还不够。\n"}

      (gender == "无性") and (lvl > 49) ->
        {:error, "你无根无性，阴阳不调，难以领会高深的龙象般若功。\n"}

      Stats.str(stats) < 30 ->
        {:error, "你先天膂力不足，无法学习刚猛的龙象般若功。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_neili_improve(object me)`（源 longxiang.c）：`lvl*lvl*15*18/100/200`，逐步整除。
  @impl true
  def query_neili_improve(stats, _character) do
    lvl = Stats.skill(stats, "longxiang")

    div(div(lvl * lvl * 15 * 18, 100), 200)
  end

  # LPC `difficult_level()`：有小无相功 → 3000；有九阳神功 → 1000；否则 500。
  @impl true
  def difficult_level(stats) do
    cond do
      Stats.skill(stats, "xiaowuxiang") > 0 -> 3000
      Stats.skill(stats, "jiuyang-shengong") > 0 -> 1000
      true -> 500
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def exert_list() do
    %{
      "powerup" => Kantele.Combat.Skills.Performs.Longxiang.Powerup,
      "shield" => Kantele.Combat.Skills.Performs.Longxiang.Shield
    }
  end

  # LPC `me->query("gender")`
  defp gender_of(%{meta: %{env: %{gender: gender}}}), do: gender
  defp gender_of(_character), do: "男性"

  # LPC `skill_improved`：每级都提示，30 的倍数为「炼成第 N 层」，其余为「第 N 层又增进一层」（HIY/HIR）。
  @impl true
  def skill_improved(stats, _context) do
    lvl = Stats.skill(stats, "longxiang")
    layer = div(lvl, 30) + 1
    {stats, longxiang_notices(lvl, layer)}
  end

  defp longxiang_notices(lvl, layer) when rem(lvl, 30) == 0 do
    ["\e[1;33m你修炼成了第#{Kantele.Util.ChineseNumber.to_chinese(layer)}层龙象般若功！\e[0m\n"]
  end

  defp longxiang_notices(_lvl, layer) do
    ["\e[1;31m你的第#{Kantele.Util.ChineseNumber.to_chinese(layer)}层龙象般若功又增进了一层。\e[0m\n"]
  end
end
