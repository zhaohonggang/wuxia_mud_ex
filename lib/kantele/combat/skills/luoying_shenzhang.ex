defmodule Kantele.Combat.Skills.LuoyingShenzhang do
  @moduledoc """
  武学实装「luoying-shenzhang」（源 luoying-shenzhang.c，由 translate_skill.exs 生成）

  **已迁移**：静态招式 13 式、valid_enable（strike/parry）、practice_cost（qi 45 / neili 40）、
  valid_learn（空手/force 80/max_neili 400/strike 等级）、query_skill_name、
  perform_list（zhuan）。

  核对说明：
  - query_action/3 已实现 LPC NewRandom(i, 20, level/5)（与大多数技能一致的 d=20）。
  - practice_check/1 已实现 LPC practice_skill 的 qi<60 / neili<50 门控及空手检查。
  - valid_combine("lanhua-shou")：ex Skill behaviour 未建模此回调，记为核对说明。
  - perform_action_file：默认从 perform_list() 查，已对应 zhuan 一个 perform。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N双手平伸，向外掠出，一式「春云乍展」，指尖轻轻反点$n的$l",
      "force" => 68,
      "attack" => 12,
      "parry" => 5,
      "dodge" => 4,
      "damage" => 2,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "春云乍展"
    },
    %{
      "action" => "$N右手五指缓缓一收，一式「回风拂柳」，五指忽然拂向$n五处大穴",
      "force" => 80,
      "attack" => 14,
      "parry" => 8,
      "dodge" => 7,
      "damage" => 5,
      "lvl" => 20,
      "damage_type" => "内伤",
      "skill_name" => "回风拂柳"
    },
    %{
      "action" => "$N陡然一个轻巧转身，单掌劈落，一式「江城飞花」，拍向$n的头顶",
      "force" => 91,
      "attack" => 17,
      "parry" => 13,
      "dodge" => 10,
      "damage" => 9,
      "lvl" => 40,
      "damage_type" => "瘀伤",
      "skill_name" => "江城飞花"
    },
    %{
      "action" => "$N突然跃起，双手连环，运掌如剑，一式「雨急风狂」，攻向$n的全身",
      "force" => 108,
      "attack" => 22,
      "parry" => 15,
      "dodge" => 17,
      "damage" => 12,
      "lvl" => 60,
      "damage_type" => "瘀伤",
      "skill_name" => "雨急风狂"
    },
    %{
      "action" => "$N伸出右手并拢食指中指，捻个剑决，一式「星河在天」，直指$n中盘",
      "force" => 138,
      "attack" => 29,
      "parry" => 25,
      "dodge" => 20,
      "damage" => 23,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "星河在天"
    },
    %{
      "action" => "$N突然抽身而退，一式「流华纷飞」，平身飞起，双掌向$n连拍数掌",
      "force" => 180,
      "attack" => 33,
      "parry" => 16,
      "dodge" => 13,
      "damage" => 28,
      "lvl" => 100,
      "damage_type" => "瘀伤",
      "skill_name" => "流华纷飞"
    },
    %{
      "action" => "$N突然抽身跃起，右掌翻滚，一式「彩云追月」抢在左掌前向$n的$l拍去",
      "force" => 210,
      "attack" => 38,
      "parry" => 25,
      "dodge" => 30,
      "damage" => 33,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "彩云追月"
    },
    %{
      "action" => "$N使一式「天如穹庐」，全身飞速旋转，双掌忽前忽后猛地拍向$n的胸口",
      "force" => 260,
      "attack" => 44,
      "parry" => 26,
      "dodge" => 34,
      "damage" => 41,
      "lvl" => 140,
      "damage_type" => "瘀伤",
      "skill_name" => "天如穹庐"
    },
    %{
      "action" => "$N前后一揉，一式「朝云横度」，化掌如剑，一股凌厉剑气袭向$n下盘",
      "force" => 290,
      "attack" => 52,
      "parry" => 45,
      "dodge" => 43,
      "damage" => 51,
      "lvl" => 160,
      "damage_type" => "内伤",
      "skill_name" => "朝云横度"
    },
    %{
      "action" => "$N使一式「白虹经天」，双掌舞出无数圈劲气，一环环向$n的$l斫去",
      "force" => 310,
      "attack" => 72,
      "parry" => 55,
      "dodge" => 41,
      "damage" => 68,
      "lvl" => 180,
      "damage_type" => "内伤",
      "skill_name" => "白虹经天"
    },
    %{
      "action" => "$N双手食指和中指一和，一式「紫气东来」，一股强烈的气流涌向$n全身",
      "force" => 330,
      "attack" => 79,
      "parry" => 61,
      "dodge" => 36,
      "damage" => 85,
      "lvl" => 200,
      "damage_type" => "内伤",
      "skill_name" => "紫气东来"
    },
    %{
      "action" => "$N一式「落英漫天」，双掌在身前疾转，掌花飞舞，铺天盖地直指向$n",
      "force" => 378,
      "attack" => 84,
      "parry" => 65,
      "dodge" => 41,
      "damage" => 103,
      "lvl" => 220,
      "damage_type" => "瘀伤",
      "skill_name" => "落英漫天"
    }
  ]

  @impl true
  def id(), do: "luoying-shenzhang"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  @impl true
  def practice_cost(), do: %{qi: 45, neili: 40}

  # LPC `practice_skill(object me)`（源 luoying-shenzhang.c）：
  #   qi<60 或 neili<50 拒绝练习；否则扣 qi45/neili40（扣除由练习命令层落地）
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练落英神剑掌必须空手。\n"}

      character.meta.vitals.qi < 60 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 50 ->
        {:error, "你的内力不够练落英神剑掌。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 luoying-shenzhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练落英神剑掌必须空手。\n"}

      Stats.skill(stats, "force") < 80 ->
        {:error, "你的内功火候不够，无法学落英神剑掌。\n"}

      not is_nil(max_neili) and max_neili < 400 ->
        {:error, "你的内力太弱，无法练落英神剑掌。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法水平有限，无法领会更高深的落英神剑掌。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    query_action(level, rng, nil)
  end

  @impl true
  def query_action(level, rng, _attacker) do
    # LPC: for (i = sizeof(action); i > 0; i--)
    #          if(level > action[i - 1]["lvl"])
    #              return action[NewRandom(i, 20, level / 5)];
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
      "zhuan" => Kantele.Combat.Skills.Performs.LuoyingShenzhang.Zhuan
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
