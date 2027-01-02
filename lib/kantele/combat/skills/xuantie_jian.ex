defmodule Kantele.Combat.Skills.XuantieJian do
  @moduledoc """
  武学实装「xuantie-jian」（源 xuantie-jian.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：difficult_level, hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/xuantie_jian/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N手中的$w荡出，就如大江东去，威力势不可挡",
      "force" => 250,
      "attack" => 170,
      "parry" => 70,
      "dodge" => 30,
      "damage" => 230,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N踏上一步，手中$w舞出一道剑光劈向$n的$l",
      "force" => 310,
      "attack" => 280,
      "parry" => 79,
      "dodge" => 33,
      "damage" => 224,
      "lvl" => 40,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N手中$w一抖，一剑刺出，攻向$n的$l，没有半点花巧",
      "force" => 330,
      "attack" => 290,
      "parry" => 85,
      "dodge" => 41,
      "damage" => 235,
      "lvl" => 80,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N手中$w微微颤动，忽然刺出，一道剑光射向$n的$l",
      "force" => 360,
      "attack" => 295,
      "parry" => 92,
      "dodge" => 45,
      "damage" => 239,
      "lvl" => 120,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N横过$w，蓦然横扫$n，气势如虹，荡气回肠",
      "force" => 340,
      "attack" => 297,
      "parry" => 99,
      "dodge" => 47,
      "damage" => 248,
      "lvl" => 160,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N手中的$w连削带刺，夹带着一阵旋风掠过$n全身",
      "force" => 380,
      "attack" => 300,
      "parry" => 100,
      "dodge" => 50,
      "damage" => 300,
      "lvl" => 200,
      "damage_type" => "刺伤"
    }
  ]

  @impl true
  def id(), do: "xuantie-jian"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "sword"]

  @impl true
  def practice_cost(), do: %{qi: 65, neili: 70}

  # LPC 另有「房间 can_practice_xiantie-jian」与「武器 id 必须是 xuantie jian」两道门，
  # practice_check/1 仅持 character 快照、拿不到房间与武器对象 id，故仅建模剑类 + qi/neili。
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 80 ->
        {:error, "你的体力不够练玄铁剑法。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够练玄铁剑法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 xuantie-jian.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)
    personality = personality_of(character)

    cond do
      Stats.int(stats) < 34 ->
        {:error, "你的先天悟性太差，无法领会玄铁剑法。\n"}

      Stats.str(stats) < 34 ->
        {:error, "你的先天膂力孱弱，无法学习玄铁剑法。\n"}

      personality == "心狠手辣" ->
        {:error, "你一心想杀尽敌人，没能理解玄铁剑法的的真正含义。\n"}

      personality == "阴险奸诈" ->
        {:error, "你一心想怎么学好剑法去害人，结果没能理解玄铁剑法。\n"}

      Stats.skill(stats, "force") < 380 ->
        {:error, "你的内功火候不到，无法学习玄铁剑法。\n"}

      Stats.skill(stats, "martial-cognize") < 220 ->
        {:error, "你武学修养不足，无法领悟玄铁剑法！\n"}

      not is_nil(max_neili) and max_neili < 5000 ->
        {:error, "你的内力太差，无法学习玄铁剑法。\n"}

      Stats.skill(stats, "force") < lvl ->
        {:error, "你的基本内功水平有限，无法领会更高深的玄铁剑法。\n"}

      Stats.skill(stats, "sword") < lvl ->
        {:error, "你的基本剑法水平有限，无法领会更高深的玄铁剑法。\n"}

      true ->
        :ok
    end
  end

  # LPC `int difficult_level()` → 500（研修速度分母 100 + 本值）。
  @impl true
  def difficult_level(_stats), do: 500

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc """
  命中回调（LPC `hit_ob`）
  
  首道门（`damage < 120` / `skill < 160` / `random(2) != 0` / `neili < 500` /
  映射 sword 非本技能）任一成立时，LPC 是 `return damage_bonus / 4` ——
  combatd 里即 `damage += damage_bonus / 4`，故以 `plain_damage` 等价表达。
  
  首道门全过、且 `skill / 2 + random(skill) > 对方 parry` 时，自耗内力 120、
  追加创伤 `damage * 4 / 5`；若 parry 比较未过则 LPC 隐式 `return 0`（不加伤）。
  """
  @impl true
  def hit_ob(attacker, victim, damage_bonus, _factor, rng) do
    skill = Map.get(attacker.skills, "xuantie-jian", 0)
    neili = Map.get(attacker, :neili, 0)
    mapped = Map.get(attacker.mapped, "sword")
    victim_parry = Map.get(victim.skills, "parry", 0)
    quarter = %{plain_damage: div(damage_bonus, 4)}

    cond do
      damage_bonus < 120 ->
        {0, nil, [], quarter}

      skill < 160 ->
        {0, nil, [], quarter}

      Skill.lpc_random(rng, 2) != 0 ->
        {0, nil, [], quarter}

      neili < 500 ->
        {0, nil, [], quarter}

      mapped != "xuantie-jian" ->
        {0, nil, [], quarter}

      div(skill, 2) + Skill.lpc_random(rng, skill) > victim_parry ->
        {div(damage_bonus * 4, 5), "$N手中$w犹如神助，从天而下，威不可挡地劈向$n，气势恢弘之极。\n", [],
         %{attacker_neili: 120}}

      true ->
        {0, nil}
    end
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def perform_list() do
    %{
      "dong" => Kantele.Combat.Skills.Performs.XuantieJian.Dong,
      "juan" => Kantele.Combat.Skills.Performs.XuantieJian.Juan,
      "xunlei" => Kantele.Combat.Skills.Performs.XuantieJian.Xunlei
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil

  # LPC `me->query("character")`：天性。本端口未建模 register 流程 → 恒 nil，
  # 与 LPC 未设定时 `query()` 返回 0 等价（`nil == "X"` 假、`nil != "X"` 真）。
  defp personality_of(%{meta: meta}) when is_map(meta), do: Map.get(meta, :character)
  defp personality_of(_character), do: nil
end
