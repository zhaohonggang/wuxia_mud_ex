defmodule Kantele.Combat.Skills.QingliangDaxuefa do
  @moduledoc """
  武学实装「qingliang-daxuefa」（源 qingliang-daxuefa.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/qingliang_daxuefa/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N左手施展出一招「清心普善」，手中的$w疾点向$n的期门穴",
      "force" => 90,
      "attack" => 15,
      "parry" => 20,
      "dodge" => -10,
      "damage" => 25,
      "lvl" => 0,
      "damage_type" => "刺伤",
      "skill_name" => "清心普善"
    },
    %{
      "action" => "$N吐气开声一招「寒梅映雪」，$w如灵蛇吞吐，向$n白海穴戳去",
      "force" => 130,
      "attack" => 30,
      "parry" => 30,
      "dodge" => -10,
      "damage" => 30,
      "lvl" => 40,
      "damage_type" => "刺伤",
      "skill_name" => "寒梅映雪"
    },
    %{
      "action" => "$N向前跨上一步，混身充满战意，手中$w使出「追风逐电」，疾点$n的地仓穴",
      "force" => 170,
      "attack" => 40,
      "parry" => 32,
      "dodge" => 5,
      "damage" => 35,
      "lvl" => 60,
      "damage_type" => "刺伤",
      "skill_name" => "追风逐电"
    },
    %{
      "action" => "$N手中的$w自左而右地一晃，使出「飞黄腾达」带着呼呼风声横打$n的章门穴",
      "force" => 190,
      "attack" => 50,
      "parry" => 35,
      "dodge" => 5,
      "damage" => 40,
      "lvl" => 80,
      "damage_type" => "刺伤",
      "skill_name" => "飞黄腾达"
    },
    %{
      "action" => "$N飞身跃起，一式「快马加鞭」，卷起漫天笔影，$w向$n电射而去",
      "force" => 240,
      "attack" => 60,
      "parry" => 45,
      "dodge" => 10,
      "damage" => 50,
      "lvl" => 100,
      "damage_type" => "刺伤",
      "skill_name" => "快马加鞭"
    },
    %{
      "action" => "$N凝气守中，$w逼出尺许雪亮笔锋，挥出「灵台观景」，一笔快似一笔地攻向$n",
      "force" => 260,
      "attack" => 65,
      "parry" => 50,
      "dodge" => 5,
      "damage" => 60,
      "lvl" => 120,
      "damage_type" => "刺伤",
      "skill_name" => "灵台观景"
    },
    %{
      "action" => "$N使出一招「群山叠影」挺笔中宫直进，笔尖颤动，中途忽然转而向上变幻无方",
      "force" => 280,
      "attack" => 70,
      "parry" => 52,
      "dodge" => 5,
      "damage" => 75,
      "lvl" => 140,
      "damage_type" => "刺伤",
      "skill_name" => "群山叠影"
    },
    %{
      "action" => "$N侧身斜刺一笔，一招「风雷卷破」卷带着呼呼笔风，将$n包围紧裹",
      "force" => 310,
      "attack" => 75,
      "parry" => 64,
      "dodge" => 5,
      "damage" => 90,
      "lvl" => 150,
      "damage_type" => "刺伤",
      "skill_name" => "风雷卷破"
    }
  ]

  @impl true
  def id(), do: "qingliang-daxuefa"

  @impl true
  def valid_enable(usage), do: usage in ["dagger", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 65, neili: 62}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) != "dagger" ->
        {:error, "你所持的武器无法练习清凉打穴法。\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你的体力不够练清凉打穴法。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够练清凉打穴法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 qingliang-daxuefa.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      not is_nil(max_neili) and max_neili < 500 ->
        {:error, "你的内力不够。\n"}

      Stats.skill(stats, "force") < 100 ->
        {:error, "你的内功火候太浅。\n"}

      Stats.skill(stats, "dagger") < 10 ->
        {:error, "你的基本短兵火候太浅。\n"}

      Stats.skill(stats, "dagger") < lvl ->
        {:error, "你的基本短兵水平有限，无法领会更高深的清凉打穴法。\n"}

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
      "ding" => Kantele.Combat.Skills.Performs.QingliangDaxuefa.Ding
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
