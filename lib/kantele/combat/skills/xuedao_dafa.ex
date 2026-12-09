defmodule Kantele.Combat.Skills.XuedaoDafa do
  @moduledoc """
  武学实装「xuedao-dafa」（源 xuedao-dafa.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：difficult_level, exert_function_file, hit_ob, perform_action_file, practice_skill, valid_force
  - perform/exert 路由骨架见 tmp/perf_out/xuedao_dafa/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `xuedao-dafa.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 血刀之极意 ",
    "lvl" => 350,
    "skill_name" => "极意",
    "damage_type" => "割伤"
  }

  @actions [
    %{
      "action" => "$N高举手中$w，使出一招「磨牙吮血」，一刀斜劈$n的$l",
      "force" => 210,
      "attack" => 20,
      "parry" => 25,
      "dodge" => 30,
      "damage" => 100,
      "lvl" => 0,
      "damage_type" => "割伤",
      "skill_name" => "磨牙吮血"
    },
    %{
      "action" => "$N就地一滚，使一招「刺血满地」，手中$w卷向$n的大腿",
      "force" => 240,
      "attack" => 25,
      "parry" => 35,
      "dodge" => 45,
      "damage" => 120,
      "lvl" => 140,
      "damage_type" => "割伤",
      "skill_name" => "刺血满地"
    },
    %{
      "action" => "$N足尖一点，使出「血海茫茫」，刀锋自上而下直插$n的$l",
      "force" => 280,
      "attack" => 40,
      "parry" => 40,
      "dodge" => 52,
      "damage" => 130,
      "lvl" => 160,
      "damage_type" => "割伤",
      "skill_name" => "血海茫茫"
    },
    %{
      "action" => "$N使出一招「呕心沥血」，将$w舞得如白雾一般压向$n",
      "force" => 320,
      "attack" => 45,
      "parry" => 42,
      "dodge" => 58,
      "damage" => 140,
      "lvl" => 180,
      "damage_type" => "割伤",
      "skill_name" => "呕心沥血"
    },
    %{
      "action" => "$N低吼一声，使出「血口喷人」，举$w直劈$n的$l",
      "force" => 340,
      "attack" => 50,
      "parry" => 45,
      "dodge" => 65,
      "damage" => 150,
      "lvl" => 200,
      "damage_type" => "割伤",
      "skill_name" => "血口喷人"
    },
    %{
      "action" => "$N使出「血迹斑斑」，飞身斜刺，忽然反手一刀横斩$n的腰部",
      "force" => 360,
      "attack" => 55,
      "parry" => 60,
      "dodge" => 70,
      "damage" => 160,
      "lvl" => 220,
      "damage_type" => "割伤",
      "skill_name" => "血迹斑斑"
    },
    %{
      "action" => "$N使一式「以血还血」，挥刀直指$n的胸口",
      "force" => 390,
      "attack" => 60,
      "parry" => 55,
      "dodge" => 80,
      "damage" => 170,
      "lvl" => 240,
      "damage_type" => "割伤",
      "skill_name" => "以血还血"
    },
    %{
      "action" => "$N刀锋虚点，使出一招「血流满面」，转身举$w横劈$n的面门",
      "force" => 420,
      "attack" => 70,
      "parry" => 60,
      "dodge" => 90,
      "damage" => 185,
      "lvl" => 260,
      "damage_type" => "割伤",
      "skill_name" => "血流漫面"
    }
  ]

  @impl true
  def id(), do: "xuedao-dafa"

  @impl true
  def valid_enable(usage), do: usage in ["blade", "force", "parry"]

  @impl true
  def valid_force(force), do: force in ["longxiang-gong", "xiaowuxiang", "mizong-neigong"]

  @doc "只能学(learn)不能练（LPC practice_skill 返回失败）"
  @impl true
  def practice_cost(), do: nil

  # LPC `hit_ob(me, victim, damage_bonus, factor)`（kungfu/skill/xuedao-dafa.c:163）
  #
  # 「血越低越猛」：先按已损气血比例算出临时攻/伤加成
  #   att_p = (max_qi - qi) * 100 / max_qi        （当前气血损耗百分比）
  #   dam_p = (max_qi - eff_qi) * 100 / max_qi    （气血上限损耗百分比）
  #   att = random(skill * (max_qi - qi) / max_qi)
  #   dam = random(skill * (max_qi - eff_qi) / max_qi)
  # **这两个 random 在门之前求值**（LPC 源码如此，故即使不触发也消耗随机数）。
  # 门：`random(4) == 1 && att_p > 20 && dam_p > 10 && !is_attacking`。
  # 过门后临时 `apply/attack += att` / `apply/damage += dam`，追加**一击**
  # `do_attack(me, victim, me->query_temp("weapon"), random(2) ? 10 : 30)`，
  # 然后回滚临时加成。LPC 函数无 `return`（`mixed` 默认 0）→ 不追加创伤。
  # 第 4 参 10/30 非 `combat.h` 常量，只影响未建模的还手分支，故不落地。
  @multi_msg "血刀大法-->天神下凡-->愈战愈勇！\n"

  @impl true
  def hit_ob(attacker, victim, _damage, _factor, rng) do
    qi = Map.get(attacker, :qi) || 0
    eff_qi = Map.get(attacker, :eff_qi) || 0
    max_qi = max(Map.get(attacker, :max_qi) || 0, 1)
    skill = Skill.skill_of(attacker, id())

    att_p = div((max_qi - qi) * 100, max_qi)
    dam_p = div((max_qi - eff_qi) * 100, max_qi)

    att = Skill.lpc_random(rng, div(skill * (max_qi - qi), max_qi))
    dam = Skill.lpc_random(rng, div(skill * (max_qi - eff_qi), max_qi))

    if Skill.lpc_random(rng, 4) == 1 and att_p > 20 and dam_p > 10 and
         not Map.get(attacker, :is_attacking, false) do
      {0, @multi_msg, [], %{extra_attacks: %{count: 1, attack: att, damage: dam}}}
    else
      {0, nil}
    end
  end

  defp gender_of(%{meta: %{env: %{gender: gender}}}) when is_binary(gender), do: gender
  defp gender_of(_), do: "男性"

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  # LPC `valid_learn(object me)`（源 xuedao-dafa.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)
    gender = gender_of(character)
    personality = personality_of(character)

    cond do
      personality == "光明磊落" or personality == "狡黠多变" ->
        {:error, "你心中暗道：这血刀大法邪气太重，甚过诡异，莫不是专门设来害人的？\n"}

      Stats.str(stats) < 28 ->
        {:error, "你先天膂力孱弱，无法修炼血刀大法。\n"}

      Stats.dex(stats) < 26 ->
        {:error, "你先天身法太差，无法修炼血刀大法。\n"}

      gender == "无性" and Stats.skill(stats, "xuedao-dafa") > 29 ->
        {:error, "你无根无性，阴阳不调，难以领会高深的血刀大法。\n"}

      Stats.skill(stats, "force") < 120 ->
        {:error, "你的基本内功火候不足，不能学血刀大法。\n"}

      not is_nil(max_neili) and max_neili < 1600 ->
        {:error, "你的内力修为不足，不能学血刀大法。\n"}

      Stats.skill(stats, "force") < lvl ->
        {:error, "你的基本内功水平不够，难以锻炼更深厚的血刀大法。\n"}

      lvl > 120 and Stats.skill(stats, "blade") < lvl ->
        {:error, "你的基本刀法水平不够，难以锻炼更深厚的血刀大法。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_neili_improve(object me)`（源 xuedao-dafa.c）：`lvl*lvl*15*15/100/200`，逐步整除。
  @impl true
  def query_neili_improve(stats, _character) do
    lvl = Stats.skill(stats, "xuedao-dafa")

    div(div(lvl * lvl * 15 * 15, 100), 200)
  end

  # LPC `int difficult_level()` → 400（研修速度分母 100 + 本值）。
  @impl true
  def difficult_level(_stats), do: 400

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
  #   attack = query_skill("blade",1)/4    + random(query_skill("blade",1)/2)
  #   dodge  = query_skill("dodge",1)/6  + random(query_skill("force",1)/3)
  #   parry  = query_skill("parry",1)/6  + random(query_skill("parry",1)/3)
  #   damage = query_skill("force",1)/4  + random(query_skill("blade",1)/2)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "blade")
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
      "chi" => Kantele.Combat.Skills.Performs.XuedaoDafa.Chi,
      "shi" => Kantele.Combat.Skills.Performs.XuedaoDafa.Shi,
      "xue" => Kantele.Combat.Skills.Performs.XuedaoDafa.Xue,
      "ying" => Kantele.Combat.Skills.Performs.XuedaoDafa.Ying
    }
  end

  @impl true
  def exert_list() do
    %{
      "powerup" => Kantele.Combat.Skills.Performs.XuedaoDafa.Powerup,
      "resurrect" => Kantele.Combat.Skills.Performs.XuedaoDafa.Resurrect
    }
  end

  # LPC `me->query("character")`：天性。本端口未建模 register 流程 → 恒 nil，
  # 与 LPC 未设定时 `query()` 返回 0 等价（`nil == "X"` 假、`nil != "X"` 真）。
  defp personality_of(%{meta: meta}) when is_map(meta), do: Map.get(meta, :character)
  defp personality_of(_character), do: nil
end
