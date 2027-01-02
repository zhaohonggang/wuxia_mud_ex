defmodule Kantele.Combat.Skills.LanshaShou do
  @moduledoc """
  武学实装「lansha-shou」（源 lansha-shou.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill, valid_combine
  - perform/exert 路由骨架见 tmp/perf_out/lansha_shou/
  """

  use Kantele.Combat.Skill

  alias Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.PoisonHit

  @actions [
    %{
      "action" => "$N跨前一步，双掌陡然攻出，带着丝丝阴风击向$n的$l",
      "force" => 100,
      "attack" => 25,
      "parry" => 20,
      "dodge" => 15,
      "damage" => 10,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N左掌护胸，右掌掌心带着极寒之气拍向$n的$l",
      "force" => 130,
      "attack" => 30,
      "parry" => 15,
      "dodge" => 10,
      "damage" => 20,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N双掌拍出满天阴风，忽然右掌悄无声息的拍向$n的$l",
      "force" => 180,
      "attack" => 50,
      "parry" => 30,
      "dodge" => 20,
      "damage" => 30,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N怪叫一声，身形一跃，左掌快若疾电般击向$n的$l",
      "force" => 210,
      "attack" => 65,
      "parry" => 20,
      "dodge" => 25,
      "damage" => 35,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N阴笑一声，双掌一错，右掌忽然暴长数尺击向$n的$l",
      "force" => 210,
      "attack" => 65,
      "parry" => 20,
      "dodge" => 25,
      "damage" => 35,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N身形急晃，一跃而至$n跟前，右掌带着冲天寒气击向$n的$l",
      "force" => 210,
      "attack" => 65,
      "parry" => 20,
      "dodge" => 25,
      "damage" => 35,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N仰天长啸，双掌掌风似千古不化的寒冰般扑向$n的$l",
      "force" => 210,
      "attack" => 65,
      "parry" => 20,
      "dodge" => 25,
      "damage" => 35,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N身法陡然一变，掌影千变万幻，令$n无法躲闪",
      "force" => 250,
      "attack" => 45,
      "parry" => 20,
      "dodge" => 15,
      "damage" => 25,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    },
    %{
      "action" => "$N仰天一声狂啸，双掌携带着万古冰坚直直贯向$n",
      "force" => 330,
      "attack" => 35,
      "parry" => 20,
      "dodge" => 25,
      "damage" => 15,
      "lvl" => 0,
      "damage_type" => "瘀伤"
    }
  ]

  @impl true
  def id(), do: "lansha-shou"

  # LPC hit_ob：lvl>=80 且 jiali>=10 且 damage!=0，`jiali*2 + random(lvl)`
  # 压过对手 force 时上「砂毒」（duration = lvl/50 + random(lvl/20)）。
  @impl true
  def hit_ob(attacker, victim, damage, _factor, rng) do
    PoisonHit.strike(attacker, victim, damage, rng,
      skill: id(),
      cnd: "sha_poison",
      msg: "$n忽然感到一股莫名的恶心，全身瘫软，嘴皮乌紫。\n"
    )
  end

  @impl true
  def valid_enable(usage), do: usage in ["hand", "parry"]

  # LPC valid_learn：空手 / force>=100 / max_neili>=800 / hand>=本技能。
  # 空手检查未建模（character 快照不含持械，见 MEMORY）。

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 60}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够练蓝砂手。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 lansha-shou.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练蓝砂手必须空手。\n"}

      Stats.skill(stats, "force") < 100 ->
        {:error, "你的内功火候不够，无法练习蓝砂手。\n"}

      not is_nil(max_neili) and max_neili < 800 ->
        {:error, "你的内力太弱，无法练习蓝砂手。\n"}

      Stats.skill(stats, "hand") < lvl ->
        {:error, "你的基本手法水平有限，无法领会更高深的蓝砂手。\n"}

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

  @impl true
  def perform_list() do
    %{
      "po" => Kantele.Combat.Skills.Performs.LanshaShou.Po
    }
  end
end
