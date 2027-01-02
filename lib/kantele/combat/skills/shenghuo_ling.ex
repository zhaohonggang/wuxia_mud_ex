defmodule Kantele.Combat.Skills.ShenghuoLing do
  @moduledoc """
  武学实装「shenghuo-ling」（源 shenghuo-ling.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/shenghuo_ling/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `shenghuo-ling.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 圣火令法之极意 ",
    "lvl" => 250,
    "skill_name" => "极意",
    "damage_type" => "割伤"
  }

  @actions [
    %{
      "action" => "$N踏上一步，忽地在地上一坐，已抱住了$n小腿。十指扣向$n小腿上的中都和",
      "force" => 180,
      "attack" => 70,
      "parry" => 70,
      "dodge" => 30,
      "damage" => 30,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "突然之间，$N身形晃动，同时欺近，手中$w往$n身上划去。脚下不知如何移动，",
      "force" => 240,
      "attack" => 80,
      "parry" => 81,
      "dodge" => 39,
      "damage" => 38,
      "lvl" => 40,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N欺身直进，左手持$w向$n天灵盖上拍落。便在这一瞬之间，$n滚身向左，已",
      "force" => 260,
      "attack" => 90,
      "parry" => 95,
      "dodge" => 49,
      "damage" => 82,
      "lvl" => 80,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N忽地放手，手中那柄$w尾端向上弹起，直奔$n手腕。",
      "force" => 280,
      "attack" => 95,
      "parry" => 102,
      "dodge" => 55,
      "damage" => 93,
      "lvl" => 120,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N忽然低头，一个头锤向$n撞来，$n不动声色，向旁又是一让，突觉胸口一阵",
      "force" => 320,
      "attack" => 97,
      "parry" => 139,
      "dodge" => 67,
      "damage" => 112,
      "lvl" => 160,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N忽然低头，一个头锤向$n撞来，$n不动声色，向旁又是一让，突觉胸口一麻，",
      "force" => 360,
      "attack" => 100,
      "parry" => 150,
      "dodge" => 75,
      "damage" => 130,
      "lvl" => 180,
      "damage_type" => "割伤"
    }
  ]

  @impl true
  def id(), do: "shenghuo-ling"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "sword"]

  @impl true
  def practice_cost(), do: %{qi: 50, neili: 70}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "sword" ->
        {:error, "你使用的武器不对。\n"}

      Stats.skill(character.meta.stats, "shenghuo-ling") < 180 ->
        {:error, "你还没有掌握圣火令法中所有的奥妙，无法通过锻炼获得提升。\n"}

      character.meta.vitals.qi < 80 ->
        {:error, "你的体力不够练圣火令法。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够练圣火令法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 shenghuo-ling.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Stats.int(stats) < 32 ->
        {:error, "你先天悟性不足，无法领会圣火令法。\n"}

      Stats.skill(stats, "force") < 200 ->
        {:error, "你的内功火候不到，无法学习圣火令法。\n"}

      Stats.skill(stats, "sword") < 200 ->
        {:error, "你的基本剑法火候不到，无法学习圣火令法。\n"}

      not is_nil(max_neili) and max_neili < 2400 ->
        {:error, "你的内功修为不足，无法学习圣火令法。\n"}

      Stats.query_str(stats) < 35 ->
        {:error, "你现在膂力太差，无法学习圣火令法。\n"}

      Stats.query_int(stats) < 40 ->
        {:error, "你现在无法领悟圣火令法的要诣。\n"}

      Stats.query_dex(stats) < 35 ->
        {:error, "你现在身法太差，无法学习圣火令法。\n"}

      Stats.skill(stats, "force") < lvl ->
        {:error, "你的内功修为不足，无法领会更高深的圣火令法。\n"}

      lvl > 200 ->
        {:error, "你的圣火神功水平有限，无法领会更高深的圣火令法。\n"}

      lvl > Stats.skill(stats, "shenghuo-shengong") ->
        {:error, "你的圣火神功水平有限，无法领会更高深的圣火令法。\n"}

      Stats.skill(stats, "sword") < lvl ->
        {:error, "你的基本剑法水平有限，无法领会更高深的圣火令法。\n"}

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

  @doc """
  命中回调（LPC `hit_ob`）
  
  无创伤气血伤害 `random(shenghuo-shengong / 2) + damage_bonus`
  （以 `plain_damage` 表达，对应 `victim->receive_damage("qi", count)`）。
  
  LPC 另有 `me->query_temp("shenghuo-ling/max_hit")` 为真时追加
  `receive_wound("qi", damage_bonus)`；该 temp 由 perform 置位，
  `hit_ob` 快照读不到，故未建模。
  """
  @impl true
  def hit_ob(attacker, _victim, damage_bonus, _factor, rng) do
    shengong = Map.get(attacker.skills, "shenghuo-shengong", 0)
    count = Skill.lpc_random(rng, div(shengong, 2)) + damage_bonus

    {0, "只听“噗嗤”一声，一股鲜血至$n胸前射出！\n", [], %{plain_damage: count}}
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def perform_list() do
    %{
      "can" => Kantele.Combat.Skills.Performs.ShenghuoLing.Can,
      "hua" => Kantele.Combat.Skills.Performs.ShenghuoLing.Hua,
      "lian" => Kantele.Combat.Skills.Performs.ShenghuoLing.Lian,
      "xi" => Kantele.Combat.Skills.Performs.ShenghuoLing.Xi
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
