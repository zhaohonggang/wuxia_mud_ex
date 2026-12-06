defmodule Kantele.Combat.Skills.FuhuQuan do
  @moduledoc """
  武学实装「fuhu-quan」（源 fuhu-quan.c，由 translate_skill.exs 生成）

  **已迁移**：静态招式 8 式、valid_enable（cuff/parry）、practice_cost（qi 25 / neili 5）、
  valid_learn（空手/max_neili 1000/hunyuan-yiqi 100/cuff 等级）、query_skill_name。

  核对说明：
  - query_action/3 已实现 LPC NewRandom(i, 20, level/5)（fuhu-quan.c 使用 d=20）。
  - practice_check/1 已实现 LPC practice_skill 的 jingli<30 / neili<20 门控及空手检查。
    注意：LPC 检查的是 `me->query("jingli")`（精力），而非 qi。
  - valid_combine：LPC 源码中 `valid_combine` 被注释掉（/* ... */），条件为 str>32 时
    combo=="qinlong-shou"，ex 不建模，记为核对说明。
  - perform_action_file：默认从 perform_list() 查，当前无 perform 注册。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N并举双拳，使出一招「灌顶」，当头砸向$n的$l  ",
      "force" => 80,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "灌顶"
    },
    %{
      "action" => "$N使出一招「解苦」，身形一低，左手护顶，右手一拳击向$n的裆部  ",
      "force" => 60,
      "attack" => 0,
      "parry" => 0,
      "dodge" => -5,
      "damage" => 0,
      "lvl" => 10,
      "damage_type" => "瘀伤",
      "skill_name" => "解苦"
    },
    %{
      "action" => "$N使出一招「颦眉」，左拳虚击$n的前胸，一错身，右拳横扫$n的太阳穴  ",
      "force" => 80,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 10,
      "damage" => 0,
      "lvl" => 20,
      "damage_type" => "瘀伤",
      "skill_name" => "颦眉"
    },
    %{
      "action" => "$N神形怪异，使一招「嗔恚」，双拳上下击向$n的$l  ",
      "force" => 100,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 40,
      "damage_type" => "瘀伤",
      "skill_name" => "嗔恚"
    },
    %{
      "action" => "$N使出一招「静寂」，双拳交错，缓缓击出，劲气直指$n的$l  ",
      "force" => 120,
      "attack" => 0,
      "parry" => 0,
      "dodge" => -5,
      "damage" => 0,
      "lvl" => 50,
      "damage_type" => "瘀伤",
      "skill_name" => "静寂"
    },
    %{
      "action" => "$N微微一笑，使出一式「妙音」，双拳前后击出，直取$n的左胸  ",
      "force" => 150,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 10,
      "damage" => 0,
      "lvl" => 60,
      "damage_type" => "瘀伤",
      "skill_name" => "妙音"
    },
    %{
      "action" => "$N使出一招「明心」，全身疾转，双拳横扫$n的$l  ",
      "force" => 270,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 20,
      "damage" => 0,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "明心"
    },
    %{
      "action" => "$N飞身一跃，使出一招「制胜」，一拳猛击$n咽喉  ",
      "force" => 260,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 5,
      "damage" => 0,
      "lvl" => 100,
      "damage_type" => "瘀伤",
      "skill_name" => "制胜"
    }
  ]

  @impl true
  def id(), do: "fuhu-quan"

  @impl true
  def valid_enable(usage), do: usage in ["cuff", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 25, neili: 5}

  # LPC `practice_skill(object me)`（源 fuhu-quan.c）：
  #   jingli<30 或 neili<20 拒绝练习；否则扣 qi25/neili5（扣除由练习命令层落地）
  #   注意：LPC 检查的是 `me->query("jingli")`（精力），而非 qi。
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练罗汉伏虎拳必须空手。\n"}

      character.meta.vitals.jingli < 30 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 20 ->
        {:error, "你的内力不够练罗汉伏虎拳。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 fuhu-quan.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练罗汉伏虎拳必须空手。\n"}

      not is_nil(max_neili) and max_neili < 1000 ->
        {:error, "你的内力不够练罗汉伏虎拳。\n"}

      Stats.skill(stats, "hunyuan-yiqi") < 100 ->
        {:error, "你的心意气混元功还不够，还不能练罗汉伏虎拳。\n"}

      Stats.skill(stats, "cuff") < lvl ->
        {:error, "你的基本拳法火候，还不能练罗汉伏虎拳。\n"}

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
    #              return action[NewRandom(i, 20, level / 5)];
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
