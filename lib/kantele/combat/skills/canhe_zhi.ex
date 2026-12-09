defmodule Kantele.Combat.Skills.CanheZhi do
  @moduledoc """
  武学实装「canhe-zhi」（源 canhe-zhi.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill, skill_improved
  - perform/exert 路由骨架见 tmp/perf_out/canhe_zhi/
  """

  use Kantele.Combat.Skill

  # LPC canhe-zhi.c: string main_skill() { return "canhe-zhi"; }
  @impl true
  def main_skill, do: "canhe-zhi"


  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `canhe-zhi.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 参合指之极意 ",
    "lvl" => 200,
    "skill_name" => "极意",
    "damage_type" => "刺伤"
  }

  @actions [
    %{
      "action" => "$N双指并拢虚点而出，合「",
      "force" => 480,
      "attack" => 110,
      "parry" => 90,
      "dodge" => 95,
      "damage" => 160,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N双指齐点而出，合「",
      "force" => 460,
      "attack" => 100,
      "parry" => 90,
      "dodge" => 115,
      "damage" => 180,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "只见$N十指箕张，随手指指点点，将「",
      "force" => 460,
      "attack" => 100,
      "parry" => 135,
      "dodge" => 125,
      "damage" => 180,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "只见$N纵身跃起，长啸一声，凌空而下，「",
      "force" => 460,
      "attack" => 100,
      "parry" => 115,
      "dodge" => 145,
      "damage" => 200,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N伸出两指，弹指无声，陡见两缕紫气由指尖透出，「",
      "force" => 460,
      "attack" => 120,
      "parry" => 130,
      "dodge" => 125,
      "damage" => 200,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "遥见$N伸出一指轻轻拂向$n，指未到，「",
      "force" => 480,
      "attack" => 120,
      "parry" => 150,
      "dodge" => 165,
      "damage" => 240,
      "lvl" => 0,
      "damage_type" => "刺伤"
    }
  ]

  @impl true
  def id(), do: "canhe-zhi"

  # LPC canhe-zhi.c mapping sub_skills：技能升级时整表失效，需重新演练合成。
  @sub_skills ~w(
    lianhua-zhi tianlong-zhi qilian-zhi tianzhu-fuzhi
    qixing-zhi youming-zhi xiuluo-zhi duoluoye-zhi
  )

  @impl true
  def skill_improved(stats) do
    Enum.reduce(@sub_skills, stats, fn name, acc -> Stats.delete_skill(acc, name) end)
  end

  # LPC canhe-zhi.c: int double_attack() { return 1; }
  @impl true
  def double_attack, do: true

  @impl true
  def valid_enable(usage), do: usage in ["finger", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 100, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练参合指必须空手。\n"}

      character.meta.vitals.qi < 130 ->
        {:error, "你的体力太低了。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 canhe-zhi.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练参合指必须空手。\n"}

      Stats.int(stats) < 34 ->
        {:error, "你的先天悟性太低，无法领会参合指。\n"}

      Stats.dex(stats) < 36 ->
        {:error, "你的先天身法孱弱，无法修炼参合指。\n"}

      Stats.skill(stats, "force") < 240 ->
        {:error, "你的内功火候不够，无法修炼合指。\n"}

      not is_nil(max_neili) and max_neili < 4500 ->
        {:error, "你的内力太弱，无法修炼参合指。\n"}

      Stats.skill(stats, "finger") < 160 ->
        {:error, "你的基本指法火候不够，无法修炼参合指。\n"}

      Stats.skill(stats, "jingluo-xue") < 160 ->
        {:error, "你发现这里面有很多奥妙都和人体的经络构造有关，难以理解。\n"}

      Stats.skill(stats, "martial-cognize") < 120 ->
        {:error, "你的武学修养尚待提高，暂且无法修炼参合指。\n"}

      Stats.skill(stats, "finger") < lvl ->
        {:error, "你的基本指法水平有限，无法领会更高深的参合指。\n"}

      true ->
        :ok
    end
  end

  # LPC `query_parry_msg` 的 switch(random(N)) 分支文案，剥离纯色码。
  @parry_msgs [
    "$n不退反进，右手食指径直指向$N胸前大穴，$N一惊，连忙回身自救。\n",
    "$n双指连连点出，迅捷有力，无数道钢劲的参合剑气护出周身，令$N无从下手。\n",
    "$n长啸一声，但见无数剑气自$N双指而出，笼罩在$P周围，犹如一张网一般，毫无破绽。\n",
  ]

  @impl true
  def query_parry_msg(_armed?), do: Enum.random(@parry_msgs)

  @doc "LPC parry_msg 表（供测试与审计）"
  def parry_msgs(), do: @parry_msgs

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
  #   attack = query_skill("finger",1)/4    + random(query_skill("finger",1)/2)
  #   dodge  = query_skill("dodge",1)/6  + random(query_skill("force",1)/3)
  #   parry  = query_skill("parry",1)/6  + random(query_skill("parry",1)/3)
  #   damage = query_skill("force",1)/4  + random(query_skill("finger",1)/2)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "finger")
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
  命中回调（LPC `hit_ob`）—— 只建模主分支

  门槛：`damage >= 220` 且 `skill >= 140`；再过
  `damage / 5 > 对方 dex && random(5) == 0 && 自身 neili > 65`，
  命中则自耗内力 80、追加创伤 `(damage - 80) / 3`。

  LPC 前置还有一段「对方身负六脉神剑绝技可折回剑气」的反噬分支：需要读对方
  **已准备的 finger 技能**并对**攻击方自身**造成创伤。`hit_ob` 契约拿不到对方
  prepared 映射、也不能对攻击方自身结算创伤，故未建模。
  """
  @impl true
  def hit_ob(attacker, victim, damage_bonus, _factor, rng) do
    skill = Map.get(attacker.skills, "canhe-zhi", 0)
    neili = Map.get(attacker, :neili, 0)
    dex = Map.get(victim, :dex, 0)

    cond do
      damage_bonus < 220 ->
        {0, nil}

      skill < 140 ->
        {0, nil}

      div(damage_bonus, 5) <= dex ->
        {0, nil}

      Skill.lpc_random(rng, 5) != 0 ->
        {0, nil}

      neili <= 65 ->
        {0, nil}

      true ->
        {div(damage_bonus - 80, 3), "你只听「嗤嗤嗤」破空声骤响，脸上竟溅到一些血滴！\n", [],
         %{attacker_neili: 80}}
    end
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def perform_list() do
    %{
      "canhe" => Kantele.Combat.Skills.Performs.CanheZhi.Canhe,
      "jin" => Kantele.Combat.Skills.Performs.CanheZhi.Jin,
      "you" => Kantele.Combat.Skills.Performs.CanheZhi.You,
      "zhi" => Kantele.Combat.Skills.Performs.CanheZhi.Zhi
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
