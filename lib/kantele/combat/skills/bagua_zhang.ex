defmodule Kantele.Combat.Skills.BaguaZhang do
  @moduledoc """
  武学实装「bagua-zhang」（源 bagua-zhang.c，由 translate_skill.exs 生成）

  **已迁移**：静态招式 8 式、valid_enable（strike/parry）、practice_cost（qi 80 / neili 50）、
  valid_learn（baihua-cuoquan>0 排他/空手/max_neili 150/strike 等级）、query_skill_name、
  perform_list（ding/jia）。

  核对说明：
  - query_action/3 已实现 LPC NewRandom(i, 20, level/5)（bagua-zhang.c 使用 d=20）。
  - practice_check/1 已实现 LPC practice_skill 的 qi<100 / neili<80 门控及空手检查。
  - valid_combine("bagua-quan")：ex Skill behaviour 未建模此回调，记为核对说明。
  - perform_action_file：默认从 perform_list() 查，已对应 ding/jia 两个 perform。
  """

  use Kantele.Combat.Skill

  # LPC bagua-zhang.c: string main_skill() { return "baihua-cuoquan"; }
  @impl true
  def main_skill, do: "baihua-cuoquan"


  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N左肩低，右肩高，左手斜，右手正，一式「怀中抱月」，双掌疾推向$n的肩头",
      "force" => 60,
      "attack" => 5,
      "parry" => 5,
      "dodge" => 40,
      "damage" => 2,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "怀中抱月"
    },
    %{
      "action" => "$N先退又进，使招「猛虎伏桩」，左掌切向$n的$l，跟着右掌变拳，直击他前胸",
      "force" => 80,
      "attack" => 11,
      "parry" => 6,
      "dodge" => 43,
      "damage" => 7,
      "lvl" => 20,
      "damage_type" => "瘀伤",
      "skill_name" => "猛虎伏桩"
    },
    %{
      "action" => "$N身法陡然一变，使出一式「沉肘擒拿」，掌影千变万幻，令$n无法躲闪",
      "force" => 100,
      "attack" => 8,
      "parry" => 8,
      "dodge" => 45,
      "damage" => 6,
      "lvl" => 40,
      "damage_type" => "瘀伤",
      "skill_name" => "沉肘擒拿"
    },
    %{
      "action" => "$N左掌向外一穿，右掌「游空探爪」斜劈，对准$n的$l拍出一排掌影，隐隐带着风声",
      "force" => 120,
      "attack" => 15,
      "parry" => 11,
      "dodge" => 47,
      "damage" => 11,
      "lvl" => 60,
      "damage_type" => "瘀伤",
      "skill_name" => "游空探爪"
    },
    %{
      "action" => "$N左掌画了个圈圈，暗藏诸多变化，右掌推出，一招「金龙抓爪」直取$n的$l",
      "force" => 140,
      "attack" => 24,
      "parry" => 13,
      "dodge" => 49,
      "damage" => 15,
      "lvl" => 90,
      "damage_type" => "瘀伤",
      "skill_name" => "金龙抓爪"
    },
    %{
      "action" => "$N左掌突然张开，变掌为爪，直击化为横扫，一招「遁甲擒踪」便往$n的$l招呼过去",
      "force" => 160,
      "attack" => 28,
      "parry" => 18,
      "dodge" => 54,
      "damage" => 18,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "遁甲擒踪"
    },
    %{
      "action" => "$N使出「劈雷坠地」，身形凌空飞起，从空中当头向$n的$l出掌攻击",
      "force" => 190,
      "attack" => 31,
      "parry" => 23,
      "dodge" => 53,
      "damage" => 15,
      "lvl" => 150,
      "damage_type" => "内伤",
      "skill_name" => "劈雷坠地"
    },
    %{
      "action" => "$N前腿踢出，后腿脚尖点地，一式「双打奇门」，二掌直出，双双攻向$n的上中下三路",
      "force" => 210,
      "attack" => 33,
      "parry" => 25,
      "dodge" => 55,
      "damage" => 13,
      "lvl" => 180,
      "damage_type" => "内伤",
      "skill_name" => "双打奇门"
    }
  ]

  @impl true
  def id(), do: "bagua-zhang"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  @impl true
  def practice_cost(), do: %{qi: 80, neili: 50}

  # LPC `practice_skill(object me)`（源 bagua-zhang.c）：
  #   qi<100 或 neili<80 拒绝练习；否则扣 qi80/neili50（扣除由练习命令层落地）
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练八卦掌必须空手。\n"}

      character.meta.vitals.qi < 100 ->
        {:error, "你现在手足酸软，休息一下再练吧。\n"}

      character.meta.vitals.neili < 80 ->
        {:error, "你的内力不够了。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 bagua-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Stats.skill(stats, "baihua-cuoquan") > 0 ->
        {:error, "你已经练成了百花错拳，不必再单独学习了。\n"}

      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练八卦掌必须空手。\n"}

      not is_nil(max_neili) and max_neili < 150 ->
        {:error, "你的内力不够，无法练习八卦掌。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法火候有限，无法领会更高深的八卦掌。\n"}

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
      "ding" => Kantele.Combat.Skills.Performs.BaguaZhang.Ding,
      "jia" => Kantele.Combat.Skills.Performs.BaguaZhang.Jia
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
