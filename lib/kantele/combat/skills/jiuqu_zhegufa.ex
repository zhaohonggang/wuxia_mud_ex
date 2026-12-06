defmodule Kantele.Combat.Skills.JiuquZhegufa do
  @moduledoc """
  武学实装「jiuqu-zhegufa」（源 jiuqu-zhegufa.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/jiuqu_zhegufa/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N一声冷哼，以掌化爪，五指如钩，直逼$n的膻中要穴",
      "force" => 130,
      "attack" => 65,
      "parry" => 40,
      "dodge" => 5,
      "damage" => 85,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N左手虚晃，右手上下直击，反扣$n的肩井大穴",
      "force" => 160,
      "attack" => 72,
      "parry" => 42,
      "dodge" => 10,
      "damage" => 92,
      "lvl" => 30,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N一矮身，掌指齐出，拍拿并施，拿向$n的三路要害",
      "force" => 180,
      "attack" => 81,
      "parry" => 45,
      "dodge" => 15,
      "damage" => 130,
      "lvl" => 60,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N左手鹰抓，右手蛇举，身形微微晃动，双手疾扣$n的中节大脉",
      "force" => 230,
      "attack" => 85,
      "parry" => 46,
      "dodge" => 20,
      "damage" => 140,
      "lvl" => 90,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N上前一步，四面八方出现无数掌影，一爪突出，抓向$n的胸口",
      "force" => 240,
      "attack" => 93,
      "parry" => 54,
      "dodge" => 25,
      "damage" => 150,
      "lvl" => 120,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N大喝一声，两手环扣，全身关节啪啪作响，击向$n的$l",
      "force" => 270,
      "attack" => 98,
      "parry" => 58,
      "dodge" => 30,
      "damage" => 160,
      "lvl" => 150,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N身形一展，十指齐伸，遮天蔽日般地笼罩$n的全身要穴",
      "force" => 330,
      "attack" => 101,
      "parry" => 62,
      "dodge" => 35,
      "damage" => 170,
      "lvl" => 180,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N岳立霆峙，在一阵暴雷声中，双手同时拍向$n的全身各处",
      "force" => 380,
      "attack" => 127,
      "parry" => 65,
      "dodge" => 50,
      "damage" => 180,
      "lvl" => 210,
      "damage_type" => "内伤"
    }
  ]

  @impl true
  def id(), do: "jiuqu-zhegufa"

  # LPC hit_ob：damage_bonus>=200 且 bonus/5 > 对手 dex 时追加断骨创伤。
  # LPC 从 victim->query("limbs") 取部位名，本模型无该列表，改用 `$l` 占位
  # （渲染层按本轮部位替换，等价于 LPC 的 limbs[random]）。
  @impl true
  def hit_ob(_attacker, victim, damage_bonus, _factor, _rng) do
    if damage_bonus >= 200 and div(damage_bonus, 5) > Map.get(victim, :dex, 0) do
      {div(damage_bonus - 200, 2),
       "$n稍一迟疑，只见$N手正搭在自己$l上，只听「咔嚓」一声脆响，此处骨骼顿时应声而碎！\n"}
    else
      {0, nil}
    end
  end

  @impl true
  def valid_enable(usage), do: usage in ["hand", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 100, neili: 100}

  @impl true
  def practice_check(character) do
    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "九曲折骨法必须空手练习。\n"}

      character.meta.vitals.qi < 120 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 120 ->
        {:error, "你的内力不够练九曲折骨法。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 jiuqu-zhegufa.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练九曲折骨法必须空手。\n"}

      Stats.skill(stats, "force") < 200 ->
        {:error, "你的内功火候不够，无法学九曲折骨法。\n"}

      not is_nil(max_neili) and max_neili < 2800 ->
        {:error, "你的内力太弱，无法练九曲折骨法。\n"}

      Stats.skill(stats, "hand") < 180 ->
        {:error, "你的基本手法火候不够，无法学九曲折骨法。\n"}

      Stats.skill(stats, "hand") < lvl ->
        {:error, "你的基本手法水平有限，无法领会更高深的九曲折骨法。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
