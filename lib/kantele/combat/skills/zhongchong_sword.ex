defmodule Kantele.Combat.Skills.ZhongchongSword do
  @moduledoc """
  武学实装「zhongchong-sword」（源 zhongchong-sword.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：hit_ob, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/zhongchong_sword/
  """

  use Kantele.Combat.Skill

  # LPC zhongchong-sword.c: string main_skill() { return "six-finger"; }
  @impl true
  def main_skill, do: "six-finger"


  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N右手中指一竖，“中冲剑”向前刺出。真气鼓荡，嗤然声响，",
      "force" => 490,
      "attack" => 0,
      "parry" => 0,
      "dodge" => -15,
      "damage" => 110,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "中冲剑"
    }
  ]

  @impl true
  def id(), do: "zhongchong-sword"

  # LPC hit_ob：damage_bonus>=100 且 random(bonus/4) > 对手 str 时追加创伤
  @impl true
  def hit_ob(_attacker, victim, damage_bonus, _factor, rng) do
    if damage_bonus >= 100 and
         rng.(max(div(damage_bonus, 4), 1)) - 1 > Map.get(victim, :str, 0) do
      {div(damage_bonus - 100, 2), "你听到「嗤啦」一声轻响，脸上竟溅到一些血滴！\n"}
    else
      {0, nil}
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["finger", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 80}

  @impl true
  def practice_check(character) do
    cond do
      Stats.skill(character.meta.stats, "six-finger") > 0 ->
        {:error, "你已经学齐六脉神剑了。\n"}

      character.meta.vitals.qi < 100 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 200 ->
        {:error, "你的内力不够练中冲剑。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 zhongchong-sword.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练中冲剑必须空手。\n"}

      not is_nil(max_neili) and max_neili < 2250 ->
        {:error, "你的内力太弱，无法学中冲剑。\n"}

      Stats.skill(stats, "finger") < lvl ->
        {:error, "你的基本指法水平有限，无法无法领会更高深的中冲剑。\n"}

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
  @doc "当前等级对应的最高招式名（query_skill_name）"
  def query_skill_name(level) do
    @actions
    |> Enum.reverse()
    |> Enum.find(fn action -> level >= Map.get(action, "lvl", 0) end)
    |> case do
      nil -> nil
      action -> Map.get(action, "skill_name")
    end
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
