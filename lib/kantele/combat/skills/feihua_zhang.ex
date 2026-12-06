defmodule Kantele.Combat.Skills.FeihuaZhang do
  @moduledoc """
  武学实装「feihua-zhang」（源 feihua-zhang.c，由 translate_skill.exs 生成）

  **已迁移**：静态招式 3 式、valid_enable（strike/parry）、practice_cost（qi 55 / neili 45）、
  valid_learn（空手/force 30/max_neili 100/strike 20/strike 等级）、query_skill_name、
  perform_list（fei）。

  核对说明：
  - query_action/3 已实现 LPC NewRandom(i, 5, level/5)（feihua-zhang.c 使用 d=5）。
  - practice_check/1 已实现 LPC practice_skill 的 qi<80 / neili<80 门控及空手检查。
  - valid_combine("piaofeng-quan")：ex Skill behaviour 未建模此回调，记为核对说明。
  - perform_action_file：默认从 perform_list() 查，已对应 fei 一个 perform。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N使一招「飞雪式」，一掌直出，袭向$n$l",
      "force" => 60,
      "attack" => 15,
      "parry" => 20,
      "dodge" => 20,
      "damage" => 20,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "飞雪式"
    },
    %{
      "action" => "$N左右双掌齐出，一招「落花式」，掌风呼呼，将$n笼罩",
      "force" => 85,
      "attack" => 17,
      "parry" => 25,
      "dodge" => 25,
      "damage" => 43,
      "lvl" => 20,
      "damage_type" => "瘀伤",
      "skill_name" => "落花式"
    },
    %{
      "action" => "$N两手虎口相对，往内一圈，一招「千变万化」往$n的$l拍出",
      "force" => 155,
      "attack" => 21,
      "parry" => 33,
      "dodge" => 31,
      "damage" => 68,
      "lvl" => 40,
      "damage_type" => "瘀伤",
      "skill_name" => "千变万化"
    }
  ]

  @impl true
  def id(), do: "feihua-zhang"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  @impl true
  def practice_cost(), do: %{qi: 55, neili: 45}

  # LPC `practice_skill(object me)`（源 feihua-zhang.c）：
  #   qi<80 或 neili<80 拒绝练习；否则扣 qi55/neili45（扣除由练习命令层落地）
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练飞花掌法必须空手。\n"}

      character.meta.vitals.qi < 80 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够练飞花掌法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 feihua-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练飞花掌法必须空手。\n"}

      Stats.skill(stats, "force") < 30 ->
        {:error, "你的内功火候不够，无法学飞花掌法。\n"}

      not is_nil(max_neili) and max_neili < 100 ->
        {:error, "你的内力太弱，无法练飞花掌法。\n"}

      Stats.skill(stats, "strike") < 20 ->
        {:error, "你的基本掌法火候太浅。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法水平有限，无法领会更高深的飞花掌法。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    query_action(level, rng, nil)
  end

  @impl true
  def query_action(level, rng, _attacker) do
    # LPC: for (i = sizeof(action); i > 0; i--)
    #          if(level > action[i - 1]["lvl"])
    #              return action[NewRandom(i, 5, level / 5)];
    # feihua-zhang.c 使用 d=5。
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

  @impl true
  def perform_list() do
    %{
      "fei" => Kantele.Combat.Skills.Performs.FeihuaZhang.Fei
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
