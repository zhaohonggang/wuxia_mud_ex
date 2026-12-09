defmodule Kantele.Combat.Skills.ChousuiZhang do
  @moduledoc """
  抽髓掌（对照 kungfu/skill/chousui-zhang.c）

  招式表为纯数据（`@actions`，5 式静态招式）。源文件第 5 式用了 `"dmage"` 拼写
  （缺 `damage`），此处按原值写入 `"damage"`。

  第 6 式「极意」（lvl 200）的力/攻/闪/架/伤由 `query_action/3` 按出招者的
  `force`/`strike`/`dodge`/`parry` **实时生成**（见 `@ultimate` 与 `ultimate_values/2`）。

  **未迁移**：`valid_combine`（三阴蜈蚣爪）—— 引擎无组合技回调，见核对说明。
  `practice_check/1` 已实现 LPC `practice_skill` 门控：qi>=70、neili>=60。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  # 第 6 式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  @ultimate %{
    "action" => "$N凝神静气，使出极招 抽髓掌之极意 ",
    "lvl" => 200,
    "skill_name" => "极意",
    "damage_type" => "瘀伤"
  }

  @doc "第 6 式「极意」的静态部分（动态数值由 query_action/3 生成）"
  def ultimate(), do: @ultimate

  @actions [
    %{
      "action" => "$N脸上露出诡异的笑容，隐隐泛出绿色的双掌扫向$n的$l",
      "force" => 180,
      "attack" => 49,
      "dodge" => -30,
      "parry" => -37,
      "damage" => 32,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N突然身形旋转起来扑向$n，双掌飞舞着拍向$n的$l",
      "force" => 230,
      "attack" => 56,
      "dodge" => -22,
      "parry" => -34,
      "damage" => 47,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N将毒质运至右手，一招「腐尸毒」阴毒无比地抓向$n的$l",
      "force" => 260,
      "attack" => 61,
      "dodge" => -20,
      "parry" => 10,
      "damage" => 60,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N一声怪叫，双掌挟着一股腥臭之气拍向$n的$l",
      "force" => 380,
      "attack" => 79,
      "dodge" => 17,
      "parry" => 36,
      "damage" => 65,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N咬破舌尖，口中喷血，聚集全身的力量击向$n",
      "force" => 420,
      "attack" => 81,
      "dodge" => 27,
      "parry" => 21,
      "damage" => 75,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    }
  ]

  @impl true
  def id(), do: "chousui-zhang"

  @impl true
  def valid_enable(usage), do: usage == "strike" or usage == "parry"

  @impl true
  def practice_cost(), do: %{qi: 65, neili: 55}

  # LPC practice_skill(object me)（源 chousui-zhang.c）：
  #   qi<70 或 neili<60 拒绝；
  #   否则扣 qi65/neili55（由 practice 流程落地）
  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 70 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的内力不够练抽髓掌。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 chousui-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      Stats.skill(stats, "poison") < 50 ->
        {:error, "你的基本毒技不足，无法练抽髓掌。\n"}

      Stats.skill(stats, "force") < 100 ->
        {:error, "你的内功火候不够，无法练抽髓掌。\n"}

      Stats.skill(stats, "strike") < 80 ->
        {:error, "你的掌法根基不足，无法练抽髓掌。\n"}

      not is_nil(max_neili) and max_neili < 1000 ->
        {:error, "你的内力修为太弱，无法练抽髓掌。\n"}

      Stats.skill(stats, "strike") < Stats.skill(stats, "choushui-zhang") ->
        {:error, "你的基本掌法水平有限，无法领会更高深的抽髓掌法。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc """
  带角色上下文选招：等级 > 200 时把动态第 6 式「极意」并入招式表

  LPC 原文（`kungfu/skill/chousui-zhang.c`）：

      "force"  : query_skill("force",1)/2 + random(query_skill("force",1)),
      "attack" : query_skill("strike",1)/4 + random(query_skill("strike",1)/2),
      "dodge"  : query_skill("dodge",1)/6 + random(query_skill("force",1)/3),
      "parry"  : query_skill("parry",1)/6 + random(query_skill("parry",1)/3),
      "damage" : query_skill("force",1)/4 + random(query_skill("strike",1)/2),
  """
  @impl true
  def query_action(level, rng, attacker) do
    Kantele.Combat.Skill.pick_action_with_ultimate(
      @actions,
      level,
      attacker,
      @ultimate,
      &ultimate_values/2,
      rng
    )
  end

  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    strike = Skill.skill_of(attacker, "strike")
    dodge = Skill.skill_of(attacker, "dodge")
    parry = Skill.skill_of(attacker, "parry")
    r = &Skill.lpc_random(rng, &1)

    %{
      "force" => div(force, 2) + r.(force),
      "attack" => div(strike, 4) + r.(div(strike, 2)),
      "dodge" => div(dodge, 6) + r.(div(force, 3)),
      "parry" => div(parry, 6) + r.(div(parry, 3)),
      "damage" => div(force, 4) + r.(div(strike, 2))
    }
  end

  @impl true
  def perform_list() do
    %{
      "dan" => Kantele.Combat.Skills.Performs.ChousuiZhang.Dan,
      "shi" => Kantele.Combat.Skills.Performs.ChousuiZhang.Shi,
      "tao" => Kantele.Combat.Skills.Performs.ChousuiZhang.Tao
    }
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @doc "当前等级对应的最高招式名（query_skill_name）"
  def query_skill_name(level),
    do: Kantele.Combat.Skill.skill_name_from(actions() ++ [@ultimate], level)

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil

end
