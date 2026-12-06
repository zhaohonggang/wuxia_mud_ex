defmodule Kantele.Combat.Skills.XiyuTiezheng do
  @moduledoc """
  武学实装「xiyu-tiezheng」（源 xiyu-tiezheng.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/xiyu_tiezheng/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions []

  @impl true
  def id(), do: "xiyu-tiezheng"

  @impl true
  def valid_enable(usage), do: usage in ["guzheng-jifa"]

  @impl true
  def practice_cost(), do: %{qi: 20, neili: 0}

  # LPC 另有「手持筝(handing)」「jing>=80」两道门；与 guangling_san 等乐器类技能保持一致，
  # 本仓 practice_check 仅建模 qi 门。
  # LPC 另有一道门：`me->query_temp("handing")` 必须是 `valid_as_zheng()` 的筝，
  # practice_check/1 仅持 character 快照、拿不到手持物件对象，故只建模 jing/qi。
  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.jing < 80 ->
        {:error, "你的精神不够好，没法练习了。\n"}

      character.meta.vitals.qi < 30 ->
        {:error, "你现在实在是太疲惫了。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 xiyu-tiezheng.c）
  @impl true
  def valid_learn(stats, _character) do
    lvl = Stats.skill(stats, id())

    cond do
      Stats.skill(stats, "guzheng-jifa") < 100 ->
        {:error, "你的古筝技法水平不够，还是先练好再说吧！\n"}

      Stats.skill(stats, "guzheng-jifa") < lvl ->
        {:error, "你的古筝技法水平有限，无法领会更精妙的西域铁筝音。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
