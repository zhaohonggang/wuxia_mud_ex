defmodule Kantele.Combat.Skills.LiumaiShenjian do
  @moduledoc """
  武学实装「liumai-shenjian」（源 liumai-shenjian.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：difficult_level, hit_ob, perform_action_file, practice_skill, skill_improved
  - perform/exert 路由骨架见 tmp/perf_out/liumai_shenjian/
  """

  use Kantele.Combat.Skill

  # LPC liumai-shenjian.c: string main_skill() { return "liumai-shenjian"; }
  @impl true
  def main_skill, do: "liumai-shenjian"

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N双手拇指同时捺出，嗤嗤两声急响，「",
      "force" => 460,
      "attack" => 240,
      "parry" => 90,
      "dodge" => 90,
      "damage" => 260,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少商剑"
    },
    %{
      "action" => "$N大拇指一按，嗤嗤两指，劲道使得甚巧，「",
      "force" => 460,
      "attack" => 240,
      "parry" => 90,
      "dodge" => 90,
      "damage" => 260,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少商剑"
    },
    %{
      "action" => "$N大拇指连挥，「",
      "force" => 460,
      "attack" => 240,
      "parry" => 90,
      "dodge" => 90,
      "damage" => 260,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少商剑"
    },
    %{
      "action" => "$N双手拇指同时捺出，「",
      "force" => 460,
      "attack" => 240,
      "parry" => 90,
      "dodge" => 90,
      "damage" => 260,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少商剑"
    },
    %{
      "action" => "$N食指连动，手腕园转，「",
      "force" => 440,
      "attack" => 245,
      "parry" => 95,
      "dodge" => 110,
      "damage" => 280,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "商阳剑"
    },
    %{
      "action" => "$N变招奇速，右手食指疾从袖底穿出，「",
      "force" => 440,
      "attack" => 245,
      "parry" => 95,
      "dodge" => 110,
      "damage" => 280,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "商阳剑"
    },
    %{
      "action" => "$N拇指一屈，食指随即点出，嗤嗤两声急响，变成商阳剑法，「",
      "force" => 440,
      "attack" => 245,
      "parry" => 95,
      "dodge" => 110,
      "damage" => 280,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "商阳剑"
    },
    %{
      "action" => "$N以食指急运「",
      "force" => 480,
      "attack" => 245,
      "parry" => 95,
      "dodge" => 110,
      "damage" => 280,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "商阳剑"
    },
    %{
      "action" => "$N右手中指一竖，「",
      "force" => 560,
      "attack" => 255,
      "parry" => 70,
      "dodge" => 10,
      "damage" => 220,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "中冲剑"
    },
    %{
      "action" => "$N将中指向上一刺，「",
      "force" => 560,
      "attack" => 245,
      "parry" => 70,
      "dodge" => 10,
      "damage" => 220,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "中冲剑"
    },
    %{
      "action" => "电光火石之间，$N猛然翻掌，右手陡然探出，中指「",
      "force" => 560,
      "attack" => 235,
      "parry" => 70,
      "dodge" => 10,
      "damage" => 220,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "中冲剑"
    },
    %{
      "action" => "$N右手无名指伸出，「",
      "force" => 530,
      "attack" => 240,
      "parry" => 95,
      "dodge" => 100,
      "damage" => 280,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "关冲剑"
    },
    %{
      "action" => "$N俯身斜倚，无名指「",
      "force" => 530,
      "attack" => 240,
      "parry" => 95,
      "dodge" => 100,
      "damage" => 280,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "关冲剑"
    },
    %{
      "action" => "$N无名指轻轻一挥，「嗤啦」一声，拙滞古朴的「",
      "force" => 530,
      "attack" => 240,
      "parry" => 95,
      "dodge" => 100,
      "damage" => 280,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "关冲剑"
    },
    %{
      "action" => "$N左手小指一伸，一条气流从少冲穴中激射而出，「",
      "force" => 500,
      "attack" => 260,
      "parry" => 92,
      "dodge" => 95,
      "damage" => 270,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少泽剑"
    },
    %{
      "action" => "忽见$N左手小指一伸，一条气流从$P少冲穴中激射而出，一股「",
      "force" => 500,
      "attack" => 260,
      "parry" => 92,
      "dodge" => 95,
      "damage" => 270,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少泽剑"
    },
    %{
      "action" => "$N右手小指伸出，真气自少冲穴激荡而出，「",
      "force" => 480,
      "attack" => 250,
      "parry" => 95,
      "dodge" => 90,
      "damage" => 240,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少冲剑"
    },
    %{
      "action" => "$N掌托于胸前，伸出右小指，一招「",
      "force" => 530,
      "attack" => 270,
      "parry" => 95,
      "dodge" => 90,
      "damage" => 260,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少冲剑"
    },
    %{
      "action" => "$N小指一弹，「",
      "force" => 430,
      "attack" => 280,
      "parry" => 95,
      "dodge" => 90,
      "damage" => 280,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少冲剑"
    },
    %{
      "action" => "$N一招「",
      "force" => 530,
      "attack" => 280,
      "parry" => 95,
      "dodge" => 90,
      "damage" => 240,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少冲剑"
    },
    %{
      "action" => "$N右手小指一挥，一招「",
      "force" => 530,
      "attack" => 280,
      "parry" => 95,
      "dodge" => 90,
      "damage" => 280,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "少冲剑"
    }
  ]

  @impl true
  def id(), do: "liumai-shenjian"

  # LPC liumai-shenjian.c mapping sub_skills：技能升级时整表失效，需重新演练合成。
  @sub_skills ~w(
    shaoshang-sword shangyang-sword zhongchong-sword
    guanchong-sword shaoze-sword shaochong-sword
  )

  @impl true
  def skill_improved(stats) do
    Enum.reduce(@sub_skills, stats, fn name, acc -> Stats.delete_skill(acc, name) end)
  end

  # LPC liumai-shenjian.c: int double_attack() { return 1; }
  @impl true
  def double_attack, do: true

  @impl true
  def valid_enable(usage), do: usage in ["finger", "parry"]

  # LPC `hit_ob(me, victim, damage_bonus)`（kungfu/skill/liumai-shenjian.c:414）
  #
  # ① 追加攻击（`COMBAT_D->do_attack` 循环）：`attack_time = lvl/50`（玩家，
  #    上限 6）/ `lvl/25`（NPC）。七道门（非 busy / damage>120 / neili>400 /
  #    `action_flag != 0` / martial-cognize≥220 / liumai≥180 / jingluo-xue≥200）
  #    全过才进；玩家再过 `random(3)!=1` 一道——**该随机失败时直接 `return 0`，
  #    连 ② 溅血分支一起跳过**。过门后 `start_busy(1+random(attack_time))`
  #    （NPC 固定 1）、自耗 `attack_time*50` 内力，再循环打 `attack_time` 次。
  # ② 溅血：`damage/5 > 对手 dex && damage>150 && neili>200`（+ 三技能门）时
  #    自耗 50、追加 `(damage-80)/2` 创伤，返回二分文案。
  #
  # 两分支可同时成立；② 未成立时末尾 `return 1` → `plain_damage: 1`。
  # 未建模：`query_temp("liumai-shenjian/hit_msg")` 去重标志（按每次展示）；
  # `action_flag` 由 `Fighter.action_flag` 提供（见该字段注释）。
  @multi_msg "\n霎时间$N只觉思绪狂涌，六脉剑谱中的六路剑法交替展现，登时十指纷弹，此去彼来，连绵无尽。\n"
  @splash_msgs [
    "你听到「嗤啦」一声轻响，脸上竟飞溅到了一些血滴！\n",
    "你只听「噗嗤」一声轻响，一股血柱至$n身上溅出！\n"
  ]

  @impl true
  def hit_ob(attacker, victim, damage, _factor, rng) do
    lvl = Skill.skill_of(attacker, id())
    is_npc = Map.get(attacker, :is_npc, false)
    neili = Map.get(attacker, :neili) || 0

    attack_time = if is_npc, do: div(lvl, 25), else: min(div(lvl, 50), 6)

    multi? =
      (Map.get(attacker, :busy) || 0) == 0 and damage > 120 and neili > 400 and
        (Map.get(attacker, :action_flag) || 0) != 0 and
        Skill.skill_of(attacker, "martial-cognize") >= 220 and lvl >= 180 and
        Skill.skill_of(attacker, "jingluo-xue") >= 200

    if multi? and not is_npc and Skill.lpc_random(rng, 3) != 1 do
      {0, nil}
    else
      {count, busy, cost, multi_msg} =
        if multi? and attack_time > 0 do
          busy = if is_npc, do: 1, else: 1 + Skill.lpc_random(rng, attack_time)
          {attack_time, busy, attack_time * 50, if(is_npc, do: nil, else: @multi_msg)}
        else
          {0, 0, 0, nil}
        end

      splash? =
        div(damage, 5) > (Map.get(victim, :dex) || 0) and damage > 150 and neili > 200 and
          Skill.skill_of(attacker, "martial-cognize") >= 220 and lvl >= 160 and
          Skill.skill_of(attacker, "jingluo-xue") >= 180

      {wound, text, extra} =
        if splash? do
          splash = Enum.at(@splash_msgs, Skill.lpc_random(rng, 2))
          {div(damage - 80, 2), join_msg(multi_msg, splash), %{attacker_neili: cost + 50}}
        else
          {0, multi_msg, %{attacker_neili: cost, plain_damage: 1}}
        end

      extra =
        if count > 0 do
          Map.put(extra, :extra_attacks, %{count: count, busy: busy})
        else
          extra
        end

      {wound, text, [], extra}
    end
  end

  defp join_msg(nil, b), do: b
  defp join_msg(a, nil), do: a
  defp join_msg(a, b), do: a <> b

  @impl true
  def practice_cost(), do: %{qi: 88, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 100 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 100 ->
        {:error, "你的内力不够练六脉神剑。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 liumai-shenjian.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练六脉神剑必须空手。\n"}

      Stats.int(stats) < 36 ->
        {:error, "你研究了半天，只感六种剑法毫无牵连，无法再作研究。\n"}

      Stats.con(stats) < 36 ->
        {:error, "你研究了一会儿，只觉得眼前金星乱冒，太阳穴突突的跳。\n"}

      Stats.skill(stats, "literate") < 250 ->
        {:error, "你觉得六脉神剑极其深奥，不是你这种学问水平所能研究的。\n"}

      Stats.skill(stats, "lamaism") < 250 ->
        {:error, "你发现这里面有很多奥妙都和密宗心法有关，难以理解。\n"}

      Stats.skill(stats, "buddhism") < 250 ->
        {:error, "你发现这里面有很多奥妙都和禅宗心法有关，难以理解。\n"}

      Stats.skill(stats, "jingluo-xue") < 250 ->
        {:error, "你发现这里面有很多奥妙都和人体的经络构造有关，难以理解。\n"}

      not is_nil(max_neili) and max_neili < 5000 ->
        {:error, "你的内力太弱，无法学六脉神剑。\n"}

      Stats.skill(stats, "finger") < 250 ->
        {:error, "你的基本指法火候不够。\n"}

      Stats.skill(stats, "force") < lvl + 10 ->
        {:error, "你现在必须先提高你基本内功的水平。\n"}

      Stats.skill(stats, "finger") < lvl + 10 ->
        {:error, "你现在必须先提高你基本指法的水平。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_parry_msg` 的 switch(random(N)) 分支文案，剥离纯色码。
  @parry_msgs [
    "$n随意挥洒，道道剑气纵横交错，宛若天网，$N唯有望洋兴叹，徒呼奈何。\n",
    "$n不闪不避，一招中冲剑直袭$N的胸前大穴，迫得$N只有回身自救。\n",
    "$n六剑连出，剑气回荡，直割得$N眉毛削落，脸面生通，再也不能前进半分！\n",
    "$n一声长笑，无形剑气四处散开，将$N层层裹住，惟有勉强支撑。才约略摆脱了$n的反击。\n"
  ]

  @impl true
  def query_parry_msg(_armed?), do: Enum.random(@parry_msgs)

  @doc "LPC parry_msg 表（供测试与审计）"
  def parry_msgs(), do: @parry_msgs

  # LPC `difficult_level()`：jiuyang-shengong > 200 且未转世 → 1000，否则 600。
  @impl true
  def difficult_level(stats, character) do
    if Stats.skill(stats, "jiuyang-shengong") > 200 and not reborn?(character),
      do: 1000,
      else: 600
  end

  @impl true
  def difficult_level(_stats), do: 600

  # LPC `me->query("reborn")`：转世记录存在 env.reborn.count 或 stats.reborn。
  defp reborn?(character) do
    meta = Map.get(character || %{}, :meta, %{}) || %{}
    env = Map.get(meta, :env, %{}) || %{}
    stats = Map.get(meta, :stats, %{}) || %{}
    count = Map.get(env, :reborn) || Map.get(env, "reborn") || %{}

    count =
      if is_map(count), do: Map.get(count, :count) || Map.get(count, "count") || 0, else: count

    bonus = if is_map(stats), do: Map.get(stats, :reborn) || %{}, else: %{}

    count > 0 or Enum.any?(bonus, fn {_k, v} -> is_number(v) and v > 0 end)
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  # LPC action 表使用 "name" 键，而 query_skill_name 读取 "skill_name"，LPC 实际返回 nil。
  @doc "LPC query_skill_name：action 表无 skill_name 键，返回 nil"
  def query_skill_name(_level), do: nil

  @impl true
  def perform_list() do
    %{
      "qi" => Kantele.Combat.Skills.Performs.LiumaiShenjian.Qi,
      "six" => Kantele.Combat.Skills.Performs.LiumaiShenjian.Six,
      "zong" => Kantele.Combat.Skills.Performs.LiumaiShenjian.Zong
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
