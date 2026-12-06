defmodule Kantele.Combat.Skills.SongshanQuan do
  @moduledoc """
  武学实装「songshan-quan」（源 songshan-quan.c，由 translate_skill.exs 生成）

  **已迁移**：静态招式 8 式、valid_enable（cuff/parry）、practice_cost（qi 45 / neili 35）、
  valid_learn（空手/force 30/max_neili 200/cuff 20/cuff 等级）、query_skill_name、
  perform_list（chui）。

  核对说明：
  - query_action/3 已实现 LPC NewRandom(i, 5, level/5)（songshan-quan.c 使用 d=5）。
  - practice_check/1 已实现 LPC practice_skill 的 qi<60 / neili<50 门控及空手检查。
  - valid_combine("songshan-zhang")：ex Skill behaviour 未建模此回调，记为核对说明。
  - perform_action_file：默认从 perform_list() 查，已对应 chui 一个 perform。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N使一招「力破千军」，左手斜出，一拳向$n的$l打去",
      "force" => 10,
      "attack" => 0,
      "parry" => 25,
      "dodge" => 30,
      "damage" => 0,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "力破千军"
    },
    %{
      "action" => "$N使一招「天下大乱」，右手挥出，劈向$n的$l",
      "force" => 25,
      "attack" => 0,
      "parry" => 30,
      "dodge" => 48,
      "damage" => 0,
      "lvl" => 10,
      "damage_type" => "瘀伤",
      "skill_name" => "天下大乱"
    },
    %{
      "action" => "$N双手回撤，忽地反转，一式「风吹群山」，击向$n的$l",
      "force" => 35,
      "attack" => 0,
      "parry" => 45,
      "dodge" => 50,
      "damage" => 0,
      "lvl" => 20,
      "damage_type" => "瘀伤",
      "skill_name" => "风吹群山"
    },
    %{
      "action" => "$N双手分开，左右齐出，一招「鹰击长空」，分击$n的面门和$l",
      "force" => 42,
      "attack" => 0,
      "parry" => 71,
      "dodge" => 44,
      "damage" => 0,
      "lvl" => 30,
      "damage_type" => "瘀伤",
      "skill_name" => "鹰击长空"
    },
    %{
      "action" => "$N单脚踏出，屈身向前，一式「不卑不亢」，击向$n$l",
      "force" => 50,
      "attack" => 0,
      "parry" => 60,
      "dodge" => 55,
      "damage" => 0,
      "lvl" => 42,
      "damage_type" => "瘀伤",
      "skill_name" => "不卑不亢"
    },
    %{
      "action" => "$N双手猛然回收，突然右拳直出，一式「天外飞仙」向$n的$l打去",
      "force" => 60,
      "attack" => 0,
      "parry" => 62,
      "dodge" => 60,
      "damage" => 0,
      "lvl" => 55,
      "damage_type" => "瘀伤",
      "skill_name" => "天外飞仙"
    },
    %{
      "action" => "$N快步向前，一招「猛龙过江」，左拳直击$n$l",
      "force" => 70,
      "attack" => 0,
      "parry" => 71,
      "dodge" => 54,
      "damage" => 0,
      "lvl" => 65,
      "damage_type" => "瘀伤",
      "skill_name" => "猛龙过江"
    },
    %{
      "action" => "$N拳风凌厉，拳速猛然变快，一式「天下无敌」双拳已到$n$l",
      "force" => 80,
      "attack" => 0,
      "parry" => 80,
      "dodge" => 76,
      "damage" => 0,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "天下无敌"
    }
  ]

  @impl true
  def id(), do: "songshan-quan"

  @impl true
  def valid_enable(usage), do: usage in ["cuff", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 45, neili: 35}

  # LPC `practice_skill(object me)`（源 songshan-quan.c）：
  #   qi<60 或 neili<50 拒绝练习；否则扣 qi45/neili35（扣除由练习命令层落地）
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练嵩山拳法必须空手。\n"}

      character.meta.vitals.qi < 60 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 50 ->
        {:error, "你的内力不够练嵩山拳法。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 songshan-quan.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      (Skill.wielding?(character)) or (Skill.secondary_wielding?(character)) ->
        {:error, "练嵩山拳法必须空手。\n"}

      Stats.skill(stats, "force") < 30 ->
        {:error, "你的内功火候不够，无法学嵩山拳法。\n"}

      not is_nil(max_neili) and max_neili < 200 ->
        {:error, "你的内力修为太弱，无法练嵩山拳法。\n"}

      Stats.skill(stats, "cuff") < 20 ->
        {:error, "你的基本拳法火候太浅，无法练嵩山拳法。\n"}

      Stats.skill(stats, "cuff") < lvl ->
        {:error, "你的基本拳法水平有限，无法领会更高深的嵩山拳法。\n"}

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
    #              return action[NewRandom(i, 5, level / 5)];
    # songshan-quan.c 使用 d=5。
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
      "chui" => Kantele.Combat.Skills.Performs.SongshanQuan.Chui
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
