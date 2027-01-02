defmodule Kantele.Combat.Skills.PoyangJian do
  @moduledoc """
  武学实装「poyang-jian」（源 poyang-jian.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：perform_action_file, practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/poyang_jian/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `poyang-jian.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 破阳冷光剑之极意 ",
    "lvl" => 250,
    "skill_name" => "极意",
    "damage_type" => "刺伤"
  }

  @actions [
    %{
      "action" => "$N使一式「力破天下」，手中$w由左至右横扫向向$n的$l",
      "force" => 126,
      "attack" => 0,
      "parry" => 3,
      "dodge" => 5,
      "damage" => 21,
      "lvl" => 0,
      "damage_type" => "割伤",
      "skill_name" => "力破天下"
    },
    %{
      "action" => "$N踏上一步，「寒魄式」，手中$w盘旋飞舞出一道金光劈向$n的$l",
      "force" => 149,
      "attack" => 0,
      "parry" => 13,
      "dodge" => 10,
      "damage" => 25,
      "lvl" => 30,
      "damage_type" => "割伤",
      "skill_name" => "寒魄式"
    },
    %{
      "action" => "$N手中$w一抖，一招「天降式」，斜斜反腕撩出，攻向$n的$l",
      "force" => 167,
      "attack" => 0,
      "parry" => 12,
      "dodge" => 15,
      "damage" => 31,
      "lvl" => 50,
      "damage_type" => "割伤",
      "skill_name" => "天降式"
    },
    %{
      "action" => "$N手中$w连绕数个大圈，一式「龙舞九天」，一道光飞向$n的$l",
      "force" => 187,
      "attack" => 0,
      "parry" => 23,
      "dodge" => 19,
      "damage" => 45,
      "lvl" => 70,
      "damage_type" => "刺伤",
      "skill_name" => "龙舞九天"
    },
    %{
      "action" => "$N手中$w斜指苍天，一式「天罡式」，对准$n的$l斜斜击出",
      "force" => 197,
      "attack" => 0,
      "parry" => 31,
      "dodge" => 27,
      "damage" => 56,
      "lvl" => 90,
      "damage_type" => "刺伤",
      "skill_name" => "天罡式"
    },
    %{
      "action" => "$N一式「冷兵出鞘」，$w飞斩盘旋，如疾电般射向$n的胸口",
      "force" => 218,
      "attack" => 0,
      "parry" => 49,
      "dodge" => 35,
      "damage" => 63,
      "lvl" => 110,
      "damage_type" => "刺伤",
      "skill_name" => "冷兵出鞘"
    },
    %{
      "action" => "$N手中$w一沉，一式「破光式」，无声无息地滑向$n的$l",
      "force" => 239,
      "attack" => 0,
      "parry" => 52,
      "dodge" => 45,
      "damage" => 72,
      "lvl" => 130,
      "damage_type" => "刺伤",
      "skill_name" => "破光式"
    },
    %{
      "action" => "$N手中$w斜指苍天，剑芒吞吐，一式「天孤冷月式」，对准$n的$l斜斜击出",
      "force" => 257,
      "attack" => 0,
      "parry" => 55,
      "dodge" => 51,
      "damage" => 88,
      "lvl" => 150,
      "damage_type" => "刺伤",
      "skill_name" => "天孤冷月式"
    },
    %{
      "action" => "$N左指凌空虚点，右手$w逼出丈许雪亮光芒，一式「剑气纵横」刺向$n的咽喉",
      "force" => 282,
      "attack" => 0,
      "parry" => 63,
      "dodge" => 55,
      "damage" => 105,
      "lvl" => 170,
      "damage_type" => "刺伤",
      "skill_name" => "剑气纵横"
    },
    %{
      "action" => "$N合掌跌坐，一式「破阳无极」，$w自怀中跃出，如疾电般射向$n的胸口",
      "force" => 335,
      "attack" => 0,
      "parry" => 76,
      "dodge" => 55,
      "damage" => 122,
      "lvl" => 190,
      "damage_type" => "刺伤",
      "skill_name" => "破阳无极"
    }
  ]

  @impl true
  def id(), do: "poyang-jian"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "sword"]

  @impl true
  def practice_cost(), do: %{qi: 80, neili: 100}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你使用的武器不对。\n"}

      character.meta.vitals.qi < 100 ->
        {:error, "你的体力不够练破阳冷光剑。\n"}

      character.meta.vitals.neili < 130 ->
        {:error, "你的内力不够练破阳冷光剑。\n"}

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

  # LPC：
  #   force  = query_skill("force",1)/2  + random(query_skill("force",1))
  #   attack = query_skill("sword",1)/4    + random(query_skill("sword",1)/2)
  #   dodge  = query_skill("dodge",1)/6  + random(query_skill("force",1)/3)
  #   parry  = query_skill("parry",1)/6  + random(query_skill("parry",1)/3)
  #   damage = query_skill("force",1)/4  + random(query_skill("sword",1)/2)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "sword")
    dodge = Skill.skill_of(attacker, "dodge")
    parry = Skill.skill_of(attacker, "parry")
    r = &Skill.lpc_random(rng, &1)

    %{
      "force" => div(force, 2) + r.(force),
      "attack" => div(atk, 4) + r.(div(atk, 2)),
      "dodge" => div(dodge, 6) + r.(div(force, 3)),
      "parry" => div(parry, 6) + r.(div(parry, 3)),
      "damage" => div(force, 4) + r.(div(atk, 2))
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

  @doc """
  学习门槛（对照 `poyang-jian.c` valid_learn，LPC 以 `return 1` 收尾，全显式门）
  """
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你使用的武器不对。\n"}

      Stats.effective(stats, "force") < 150 ->
        {:error, "你的内功火候不够，不能学习破阳冷光剑。\n"}

      not is_integer(max_neili) or max_neili < 1800 ->
        {:error, "你的内力修为不够，不能学习破阳冷光剑。\n"}

      Stats.skill(stats, "sword") < 100 ->
        {:error, "你的基本剑法火候不够，不能学习破阳冷光剑。\n"}

      Stats.skill(stats, "sword") < Stats.skill(stats, id()) ->
        {:error, "你的基本剑法水平有限，无法领会更高深的破阳冷光剑。\n"}

      true ->
        :ok
    end
  end

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @impl true
  def perform_list() do
    %{
      "long" => Kantele.Combat.Skills.Performs.PoyangJian.Long,
      "xian" => Kantele.Combat.Skills.Performs.PoyangJian.Xian
    }
  end
end
