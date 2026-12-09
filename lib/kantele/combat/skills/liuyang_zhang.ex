defmodule Kantele.Combat.Skills.LiuyangZhang do
  @moduledoc """
  武学实装「liuyang-zhang」（源 liuyang-zhang.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill, valid_combine
  - perform/exert 路由骨架见 tmp/perf_out/liuyang_zhang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `liuyang-zhang.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 天山六阳之极意 ",
    "lvl" => 200,
    "skill_name" => "极意",
    "damage_type" => "瘀伤"
  }

  @actions [
    %{
      "action" => "$N一招「落日熔金」，左掌叠于右掌之上，劈向$n",
      "force" => 100,
      "attack" => 2,
      "parry" => 1,
      "dodge" => 30,
      "damage" => 5,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "落日熔金"
    },
    %{
      "action" => "$N一招「安禅制毒龙」，面色凝重，双掌轻飘飘地拍向$n",
      "force" => 130,
      "attack" => 8,
      "parry" => 3,
      "dodge" => 25,
      "damage" => 30,
      "lvl" => 20,
      "damage_type" => "内伤",
      "skill_name" => "安禅制毒龙"
    },
    %{
      "action" => "$N一招「日斜归路晚霞明」，双掌幻化一片掌影，将$n笼罩于内。",
      "force" => 160,
      "attack" => 12,
      "parry" => 4,
      "dodge" => 43,
      "damage" => 35,
      "lvl" => 30,
      "damage_type" => "瘀伤",
      "skill_name" => "日斜归路晚霞明"
    },
    %{
      "action" => "$N一招「阳关三叠」，向$n的$l连击三掌",
      "force" => 210,
      "attack" => 15,
      "parry" => 8,
      "dodge" => 55,
      "damage" => 50,
      "lvl" => 40,
      "damage_type" => "瘀伤",
      "skill_name" => "阳关三叠"
    },
    %{
      "action" => "$N一招「阳春一曲和皆难」，只见一片掌影攻向$n",
      "force" => 250,
      "attack" => 22,
      "parry" => 0,
      "dodge" => 52,
      "damage" => 30,
      "lvl" => 60,
      "damage_type" => "瘀伤",
      "skill_name" => "阳春一曲和皆难"
    },
    %{
      "action" => "$N双掌平挥，一招「云霞出海曙」击向$n",
      "force" => 300,
      "attack" => 23,
      "parry" => 11,
      "dodge" => 65,
      "damage" => 50,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "云霞出海曙"
    },
    %{
      "action" => "$N一招「白日参辰现」，只见一片掌影攻向$n",
      "force" => 310,
      "attack" => 28,
      "parry" => 5,
      "dodge" => 63,
      "damage" => 80,
      "lvl" => 100,
      "damage_type" => "内伤",
      "skill_name" => "白日参辰现"
    },
    %{
      "action" => "$N左掌虚晃，右掌一记「云霞出薛帷」击向$n的头部",
      "force" => 330,
      "attack" => 25,
      "parry" => 12,
      "dodge" => 77,
      "damage" => 90,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "云霞出薛帷"
    },
    %{
      "action" => "$N施出「青阳带岁除」，右手横扫$n的$l，左手攻向$n的胸口",
      "force" => 360,
      "attack" => 31,
      "parry" => 15,
      "dodge" => 80,
      "damage" => 100,
      "lvl" => 140,
      "damage_type" => "瘀伤",
      "skill_name" => "青阳带岁除"
    },
    %{
      "action" => "$N施出「阳歌天钧」，双掌同时击向$n的$l",
      "force" => 400,
      "attack" => 32,
      "parry" => 10,
      "dodge" => 81,
      "damage" => 130,
      "lvl" => 160,
      "damage_type" => "瘀伤",
      "skill_name" => "阳歌天钧"
    }
  ]

  @impl true
  def id(), do: "liuyang-zhang"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike", "throwing"]

  # LPC `hit_ob(me, target)`（kungfu/skill/liuyang-zhang.c:175）
  #
  # 仅逍遥派/灵鹫宫弟子生效；`random(2)` 非零、内力 > 200、且**不在追加攻击中**
  # （`query_temp("is_attacking")`，引擎在重放期间置 `Fighter.is_attacking`）时：
  # `n = 1`，`random(zhemei-shou) > 100` 再加 1 段；自耗 `n*30` 内力；
  # 若映射内功是北冥/八荒则临时 `apply/damage += beiming/10 + bahuang/10`；
  # 若映射轻功是凌波微步则临时 `apply/attack += lingbo/5`；随后打 n 次
  # `do_attack(me, target, 0, 0)`，打完回滚临时加成。
  #
  # LPC 该函数无 `return`（`mixed` 默认 0）→ 不追加创伤、不叠 `plain_damage`。
  @multi_msg "\n天山六阳掌,炉火纯青！\n"

  @impl true
  def hit_ob(attacker, victim, _damage, _factor, rng) do
    family = Map.get(attacker, :family_name)

    cond do
      family not in ["逍遥派", "灵鹫宫"] ->
        {0, nil}

      # 门派门在外层：非逍遥/灵鹫弟子**不消耗**任何随机数（LPC 同构）
      true ->
        roll = Skill.lpc_random(rng, 2)

        if roll == 0 or (Map.get(attacker, :neili) || 0) <= 200 or
             Map.get(attacker, :is_attacking, false) do
          {0, nil}
        else
          zm = Skill.skill_of(attacker, "zhemei-shou")
          count = if Skill.lpc_random(rng, zm) > 100, do: 2, else: 1

          {0, @multi_msg, [],
           %{
             attacker_neili: count * 30,
             extra_attacks: %{
               count: count,
               damage: if(beiming_force?(attacker), do: count_damage(attacker), else: 0),
               attack: if(lingbo_dodge?(attacker), do: count_attack(attacker), else: 0)
             }
           }}
        end
    end
  end

  defp beiming_force?(attacker) do
    Map.get(attacker.mapped || %{}, "force") in ["beiming-shengong", "bahuang-gong"]
  end

  defp lingbo_dodge?(attacker), do: Map.get(attacker.mapped || %{}, "dodge") == "lingbo-weibu"

  defp count_damage(attacker) do
    div(Skill.skill_of(attacker, "beiming-shengong"), 10) +
      div(Skill.skill_of(attacker, "bahuang-gong"), 10)
  end

  defp count_attack(attacker), do: div(Skill.skill_of(attacker, "lingbo-weibu"), 5)

  @impl true
  def practice_cost(), do: %{qi: 81, neili: 73}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 90 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够练天山六阳掌。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 liuyang-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练天山六阳掌必须空手。\n"}

      Stats.str(stats) < 30 ->
        {:error, "你先天膂力不足，无法学习刚猛的天山六阳掌。\n"}

      Stats.skill(stats, "force") < 130 ->
        {:error, "你的内功火候不够，无法练天山六阳掌。\n"}

      not is_nil(max_neili) and max_neili < 1000 ->
        {:error, "你的内力太弱，无法练天山六阳掌。\n"}

      Stats.skill(stats, "strike") < 100 ->
        {:error, "你的基本掌法火候不够，无法练天山六阳掌。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法水平有限，无法领会更高深的天山六阳掌。\n"}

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
  #   attack = query_skill("strike",1)/4    + random(query_skill("strike",1)/2)
  #   dodge  = query_skill("dodge",1)/6  + random(query_skill("force",1)/3)
  #   parry  = query_skill("parry",1)/6  + random(query_skill("parry",1)/3)
  #   damage = query_skill("force",1)/4  + random(query_skill("strike",1)/2)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "strike")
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

  @impl true
  def perform_list() do
    %{
      "huan" => Kantele.Combat.Skills.Performs.LiuyangZhang.Huan,
      "po" => Kantele.Combat.Skills.Performs.LiuyangZhang.Po,
      "zhong" => Kantele.Combat.Skills.Performs.LiuyangZhang.Zhong
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
