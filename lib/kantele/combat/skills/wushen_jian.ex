defmodule Kantele.Combat.Skills.WushenJian do
  @moduledoc """
  武学实装「wushen-jian」（源 wushen-jian.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：difficult_level, hit_ob, perform_action_file, practice_skill, skill_improved, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/wushen_jian/
  """

  use Kantele.Combat.Skill

  # LPC wushen-jian.c: string main_skill() { return "wushen-jian"; }
  @impl true
  def main_skill, do: "wushen-jian"

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `wushen-jian.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 衡山五神剑之极意 ",
    "lvl" => 200,
    "skill_name" => "极意",
    "damage_type" => "刺伤"
  }

  @actions [
    %{
      "action" => "$N反转手中$w，剑光夺目，将「",
      "force" => 430,
      "attack" => 147,
      "parry" => 128,
      "dodge" => 96,
      "damage" => 190,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N手中剑花突现，顿时剑光暴长，已将「",
      "force" => 420,
      "attack" => 154,
      "parry" => 120,
      "dodge" => 118,
      "damage" => 210,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N将$w一挥，长啸一声腾空而起，一式「",
      "force" => 420,
      "attack" => 156,
      "parry" => 120,
      "dodge" => 100,
      "damage" => 223,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N轻啸一声，右手$w虚刺$n左眼，突然右腕翻转，将「",
      "force" => 430,
      "attack" => 160,
      "parry" => 140,
      "dodge" => 120,
      "damage" => 248,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N手中$w剑路忽快忽慢，若隐若现，一剑「",
      "force" => 480,
      "attack" => 180,
      "parry" => 160,
      "dodge" => 140,
      "damage" => 260,
      "lvl" => 0,
      "damage_type" => "刺伤"
    }
  ]

  @impl true
  def id(), do: "wushen-jian"

  # LPC wushen-jian.c mapping sub_skills：技能升级时整表失效，需重新演练合成。
  @sub_skills ~w(zigai-jian furong-jian shilin-jian zhurong-jian tianzhu-jian)

  @impl true
  def skill_improved(stats) do
    Enum.reduce(@sub_skills, stats, fn name, acc -> Stats.delete_skill(acc, name) end)
  end

  @impl true
  def valid_enable(usage), do: usage in ["parry", "sword"]

  @impl true
  def practice_cost(), do: %{qi: 60, neili: 0}

  @impl true
  def practice_check(character) do
    neili_cost = div(Stats.skill(character.meta.stats, "wushen-jian"), 2) + 60

    cond do
      character.meta.vitals.qi < 100 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < neili_cost ->
        {:error, "你的内力不够练衡山五神剑。\n"}

      true ->
        :ok
    end
  end

  # LPC `int difficult_level()` → 700（研修速度分母 100 + 本值）。
  @impl true
  def difficult_level(_stats), do: 700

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

  @doc """
  命中回调（LPC `hit_ob`）—— 只建模 case 1

  门槛：`damage >= 135` / `neili >= 500` / 映射 sword 为本技能 /
  `random(2) == 1`。随后 `switch(random(4))`：

  - **case 1（本实现）**：`damage / 5 > 对方 con` 时自耗内力 100、
    追加创伤 `(damage - 54) / 2`，文案二分；
  - case 2：需要**攻击方自身** `start_busy(1)`，`hit_ob` 契约只能给防守方
    上 busy，未建模；
  - case 3：需要连打 5 次 `COMBAT_D->do_attack`，属多段攻击桥接
    （Task #1647），未建模；
  - case 0：LPC 直接 `return 0`。
  """
  @impl true
  def hit_ob(attacker, victim, damage_bonus, _factor, rng) do
    neili = Map.get(attacker, :neili, 0)
    mapped = Map.get(attacker.mapped, "sword")
    con = Map.get(victim, :con, 0)

    cond do
      damage_bonus < 135 ->
        {0, nil}

      neili < 500 ->
        {0, nil}

      mapped != "wushen-jian" ->
        {0, nil}

      Skill.lpc_random(rng, 2) != 1 ->
        {0, nil}

      true ->
        case Skill.lpc_random(rng, 4) do
          1 ->
            if div(damage_bonus, 5) > con do
              msg =
                if Skill.lpc_random(rng, 2) == 1 do
                  "$N一剑攻出，刹那间剑气横飞，$n身上顿时鲜血狂涌。\n"
                else
                  "$N剑锋一转，一剑平平刺向$n要害，看似普通的一招其中却蕴藏着极大的杀着。\n"
                end

              {div(damage_bonus - 54, 2), msg, [], %{attacker_neili: 100}}
            else
              {0, nil}
            end

          _ ->
            {0, nil}
        end
    end
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @doc "当前等级对应的最高招式名（query_skill_name）"
  def query_skill_name(level),
    do: Kantele.Combat.Skill.skill_name_from(actions() ++ [@ultimate], level)

  @doc """
  学习门槛（对照 `wushen-jian.c` valid_learn，LPC 以 `return 1` 收尾，全显式门）
  """
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你必须先找一柄剑才能够练习。\n"}

      Stats.query_int(stats) < 30 ->
        {:error, "你的先天悟性不足，没有办法练衡山五神剑。\n"}

      Stats.query_dex(stats) < 28 ->
        {:error, "你的先天身法孱弱，没有办法练衡山五神剑。\n"}

      Stats.skill(stats, "martial-cognize") < 180 ->
        {:error, "你觉得衡山五神剑极其深奥，依照自己的武学修养难以理解。\n"}

      not is_integer(max_neili) or max_neili < 4000 ->
        {:error, "你的内力修为不够，没有办法练衡山五神剑。\n"}

      Stats.skill(stats, "sword") < 200 ->
        {:error, "你的基本剑法太差，没有办法练衡山五神剑。\n"}

      Stats.skill(stats, "sword") < Stats.skill(stats, id()) ->
        {:error, "你的基本剑法火候有限，无法领会更高深的衡山五神剑。\n"}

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
      "hui" => Kantele.Combat.Skills.Performs.WushenJian.Hui,
      "qian" => Kantele.Combat.Skills.Performs.WushenJian.Qian,
      "shen" => Kantele.Combat.Skills.Performs.WushenJian.Shen
    }
  end
end
