defmodule Kantele.Combat.Skills.HunyuanZhang do
  @moduledoc """
  武学实装「hunyuan-zhang」（源 hunyuan-zhang.c，由 translate_skill.exs 生成）

  **已迁移**：静态招式 10 式、valid_enable（unarmed/parry/strike）、practice_cost（qi 40 / neili 53）、
  valid_learn（空手/force 30/max_neili 150）、query_skill_name、perform_list（wuji）。

  核对说明：
  - query_action/3 已实现 LPC NewRandom(i, 20, level/5)（hunyuan-zhang.c 使用 d=20）。
  - practice_check/1 已实现 LPC practice_skill 的 qi<50 / neili<60 门控及空手检查。
  - valid_combine("poyu-quan")：ex Skill behaviour 未建模此回调，记为核对说明。
  - perform_action_file：默认从 perform_list() 查，已对应 wuji 一个 perform。
  - LPC practice_skill 会 `me->improve_skill("force", ...)`，属于练习副作用，由练习命令层处理。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N一式「白云出岫」，双掌间升起一团淡淡的白雾，缓缓推向$n的$l",
      "force" => 60,
      "attack" => 0,
      "parry" => 10,
      "dodge" => 5,
      "damage" => 10,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "白云出岫"
    },
    %{
      "action" => "$N并指如剑，一式「白虹贯日」，疾向$n的$l戳去",
      "force" => 80,
      "attack" => 0,
      "parry" => 10,
      "dodge" => 10,
      "damage" => 20,
      "lvl" => 10,
      "damage_type" => "瘀伤",
      "skill_name" => "白虹贯日"
    },
    %{
      "action" => "$N使一式「云断秦岭」，左掌微拂，右掌乍伸乍合，猛地插往$n的$l",
      "force" => 100,
      "attack" => 0,
      "parry" => 15,
      "dodge" => 15,
      "damage" => 30,
      "lvl" => 20,
      "damage_type" => "瘀伤",
      "skill_name" => "云断秦岭"
    },
    %{
      "action" => "$N双掌隐隐泛出青气，一式「青松翠翠」，幻成漫天碧绿的松针，雨点般向$n击去",
      "force" => 120,
      "attack" => 0,
      "parry" => 15,
      "dodge" => 20,
      "damage" => 35,
      "lvl" => 30,
      "damage_type" => "瘀伤",
      "skill_name" => "青松翠翠"
    },
    %{
      "action" => "$N身形往上一纵，使出一式「天绅倒悬」，双掌并拢，笔直地向$n的$l插去",
      "force" => 140,
      "attack" => 0,
      "parry" => 20,
      "dodge" => 20,
      "damage" => 40,
      "lvl" => 50,
      "damage_type" => "瘀伤",
      "skill_name" => "天绅倒悬"
    },
    %{
      "action" => "$N身形一变，使一式「无边落木」，双掌带着萧刹的劲气，猛地击往$n的$l",
      "force" => 180,
      "attack" => 0,
      "parry" => 25,
      "dodge" => 20,
      "damage" => 45,
      "lvl" => 70,
      "damage_type" => "瘀伤",
      "skill_name" => "无边落木"
    },
    %{
      "action" => "$N使一式「高山流水」，左掌凝重，右掌轻盈，同时向$n的$l击去",
      "force" => 220,
      "attack" => 0,
      "parry" => 30,
      "dodge" => 20,
      "damage" => 50,
      "lvl" => 90,
      "damage_type" => "瘀伤",
      "skill_name" => "高山流水"
    },
    %{
      "action" => "$N突地一招「金玉满堂」，双掌挟着一阵风雷之势，猛地劈往$n的$l",
      "force" => 260,
      "attack" => 0,
      "parry" => 25,
      "dodge" => 20,
      "damage" => 55,
      "lvl" => 110,
      "damage_type" => "瘀伤",
      "skill_name" => "金玉满堂"
    },
    %{
      "action" => "$N一式「风伴流云」，双掌缦妙地一阵挥舞，不觉已击到$n的$l上",
      "force" => 320,
      "attack" => 0,
      "parry" => 35,
      "dodge" => 30,
      "damage" => 60,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "风伴流云"
    },
    %{
      "action" => "$N一式「烟雨飘渺」，身形凝立不动，双掌一高一低，看似简单，却令$n无法躲闪",
      "force" => 380,
      "attack" => 0,
      "parry" => 40,
      "dodge" => 35,
      "damage" => 65,
      "lvl" => 130,
      "damage_type" => "瘀伤",
      "skill_name" => "烟雨飘渺"
    }
  ]

  @impl true
  def id(), do: "hunyuan-zhang"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike", "unarmed"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 53}

  # LPC `practice_skill(object me)`（源 hunyuan-zhang.c）：
  #   qi<50 或 neili<60 拒绝练习；否则扣 qi40/neili53（扣除由练习命令层落地）
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练混元掌必须空手。\n"}

      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的内力不够练混元掌。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 hunyuan-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练混元掌必须空手。\n"}

      Stats.skill(stats, "force") < 30 ->
        {:error, "你的内功火候不够，无法学混元掌。\n"}

      not is_nil(max_neili) and max_neili < 150 ->
        {:error, "你的内力太弱，无法练混元掌。\n"}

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

  @impl true
  def perform_list() do
    %{
      "wuji" => Kantele.Combat.Skills.Performs.HunyuanZhang.Wuji
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
