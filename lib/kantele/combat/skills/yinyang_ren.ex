defmodule Kantele.Combat.Skills.YinyangRen do
  @moduledoc """
  武学实装「yinyang-ren」（源 yinyang-ren.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/yinyang_ren/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `yinyang-ren.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 阴阳刃法之极意 ",
    "lvl" => 250,
    "skill_name" => "极意",
    "damage_type" => "刺伤"
  }

  @actions [
    %{
      "action" => "$N使一式「虚式分金」，手中$w由左至右横扫向向$n的$l",
      "force" => 126,
      "attack" => 0,
      "parry" => 3,
      "dodge" => 5,
      "damage" => 21,
      "lvl" => 0,
      "damage_type" => "割伤",
      "skill_name" => "虚式分金"
    },
    %{
      "action" => "$N踏上一步，「荆轲刺秦」，手中$w盘旋飞舞出一道金光劈向$n的$l",
      "force" => 149,
      "attack" => 0,
      "parry" => 13,
      "dodge" => 10,
      "damage" => 25,
      "lvl" => 30,
      "damage_type" => "割伤",
      "skill_name" => "荆轲刺秦"
    },
    %{
      "action" => "$N手中$w一抖，一招「九品莲台」，斜斜反腕撩出，攻向$n的$l",
      "force" => 167,
      "attack" => 0,
      "parry" => 12,
      "dodge" => 15,
      "damage" => 31,
      "lvl" => 50,
      "damage_type" => "割伤",
      "skill_name" => "九品莲台"
    },
    %{
      "action" => "$N手中$w连绕数个大圈，一式「刚柔并济」，一道光飞向$n的$l",
      "force" => 187,
      "attack" => 0,
      "parry" => 23,
      "dodge" => 19,
      "damage" => 45,
      "lvl" => 70,
      "damage_type" => "刺伤",
      "skill_name" => "刚柔并济"
    },
    %{
      "action" => "$N手中$w斜指苍天，一式「日月无华」，对准$n的$l斜斜击出",
      "force" => 197,
      "attack" => 0,
      "parry" => 31,
      "dodge" => 27,
      "damage" => 56,
      "lvl" => 90,
      "damage_type" => "刺伤",
      "skill_name" => "日月无华"
    },
    %{
      "action" => "$N一式「天罡汇聚」，$w飞斩盘旋，如疾电般射向$n的胸口",
      "force" => 218,
      "attack" => 0,
      "parry" => 49,
      "dodge" => 35,
      "damage" => 63,
      "lvl" => 110,
      "damage_type" => "刺伤",
      "skill_name" => "天罡汇聚"
    },
    %{
      "action" => "$N手中$w一沉，一式「行影相随」，无声无息地滑向$n的$l",
      "force" => 239,
      "attack" => 0,
      "parry" => 52,
      "dodge" => 45,
      "damage" => 72,
      "lvl" => 130,
      "damage_type" => "刺伤",
      "skill_name" => "行影相随"
    },
    %{
      "action" => "$N手中$w斜指苍天，剑芒吞吐，一式「岁月无声」，对准$n的$l斜斜击出",
      "force" => 287,
      "attack" => 0,
      "parry" => 55,
      "dodge" => 51,
      "damage" => 88,
      "lvl" => 150,
      "damage_type" => "刺伤",
      "skill_name" => "岁月无声"
    },
    %{
      "action" => "$N左指凌空虚点，右手$w逼出丈许雪亮光芒，一式「流水无情」刺向$n的咽喉",
      "force" => 342,
      "attack" => 0,
      "parry" => 63,
      "dodge" => 55,
      "damage" => 105,
      "lvl" => 170,
      "damage_type" => "刺伤",
      "skill_name" => "流水无情"
    },
    %{
      "action" => "$N合掌跌坐，一式「刀光剑影」，$w自怀中跃出，如疾电般射向$n的胸口",
      "force" => 381,
      "attack" => 0,
      "parry" => 76,
      "dodge" => 65,
      "damage" => 122,
      "lvl" => 190,
      "damage_type" => "刺伤",
      "skill_name" => "刀光剑影"
    }
  ]

  @impl true
  def id(), do: "yinyang-ren"

  @impl true
  def valid_enable(usage), do: usage in ["blade", "parry", "sword"]

  @impl true
  def practice_cost(), do: %{qi: 80, neili: 100}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) not in ["sword", "blade"] ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 100 ->
        {:error, "你的体力不够练阴阳刃法。\n"}

      character.meta.vitals.neili < 130 ->
        {:error, "你的内力不够练阴阳刃法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 yinyang-ren.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      not Skill.wielding?(character) or
          (Skill.wielded_skill_type(character) != "sword" and
             Skill.wielded_skill_type(character) != "blade") ->
        {:error, "你使用的武器不对。\n"}

      Stats.skill(stats, "force") < 150 ->
        {:error, "你的内功火候不够，不能学习阴阳刃法。\n"}

      not is_nil(max_neili) and max_neili < 1800 ->
        {:error, "你的内力修为不够，不能学习阴阳刃法。\n"}

      Stats.skill(stats, "sword") < 100 ->
        {:error, "你的基本剑法火候不够，不能学习阴阳刃法。\n"}

      Stats.skill(stats, "blade") < 100 ->
        {:error, "你的基本刀法火候不够，不能学习阴阳刃法。\n"}

      lvl <= 180 and Stats.skill(stats, "sword") < lvl ->
        {:error, "你的基本剑法水平有限，无法领会更高深的阴阳刃法。\n"}

      lvl <= 180 and Stats.skill(stats, "blade") < lvl ->
        {:error, "你的基本刀法水平有限，无法领会更高深的阴阳刃法。\n"}

      Stats.skill(stats, "sword") < lvl and Stats.skill(stats, "blade") < lvl ->
        {:error, "你的基本刀剑水平有限，无法领会更高深的阴阳刃法。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "末式「极意」的静态部分（动态数值需角色上下文，见 `query_action/3`）"
  def ultimate(), do: @ultimate

  # LPC `query_action(object me, object weapon)` 末式按 me 的武学等级实时生成数值
  @impl true
  def query_action(level, rng, attacker) do
    Skill.pick_action_with_ultimate(
      @actions,
      level,
      attacker,
      @ultimate,
      &ultimate_values/2,
      rng
    )
  end

  # LPC（attack 的除数取 sword、随机项取 blade）：
  #   force  = query_skill("force")/2   + random(query_skill("force"))
  #   attack = query_skill("sword")/4   + random(query_skill("blade")/2)
  #   dodge  = query_skill("dodge")/4   + random(query_skill("force")/3)
  #   parry  = query_skill("parry")/4   + random(query_skill("parry")/3)
  #   damage = query_skill("force")/3   + random(query_skill("sword")/3)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    sword = Skill.skill_of(attacker, "sword")
    blade = Skill.skill_of(attacker, "blade")
    dodge = Skill.skill_of(attacker, "dodge")
    parry = Skill.skill_of(attacker, "parry")
    r = &Skill.lpc_random(rng, &1)

    %{
      "force" => div(force, 2) + r.(force),
      "attack" => div(sword, 4) + r.(div(blade, 2)),
      "dodge" => div(dodge, 4) + r.(div(force, 3)),
      "parry" => div(parry, 4) + r.(div(parry, 3)),
      "damage" => div(force, 3) + r.(div(sword, 3))
    }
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
      "heng" => Kantele.Combat.Skills.Performs.YinyangRen.Heng,
      "hua" => Kantele.Combat.Skills.Performs.YinyangRen.Hua,
      "huan" => Kantele.Combat.Skills.Performs.YinyangRen.Huan
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
