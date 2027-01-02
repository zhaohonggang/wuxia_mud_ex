defmodule Kantele.Combat.Skills.HanbingZhang do
  @moduledoc """
  武学实装「hanbing-zhang」（源 hanbing-zhang.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/hanbing_zhang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N使一招「冰封万里」，右掌一翻，向$n的$l拍去",
      "force" => 90,
      "attack" => 4,
      "parry" => 25,
      "dodge" => 30,
      "damage" => 25,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "冰封万里"
    },
    %{
      "action" => "$N使一招「不寒而栗」，左手猛地拍向$n的$l",
      "force" => 110,
      "attack" => 6,
      "parry" => 30,
      "dodge" => 48,
      "damage" => 40,
      "lvl" => 25,
      "damage_type" => "瘀伤",
      "skill_name" => "不寒而栗"
    },
    %{
      "action" => "$N双目微闭，一式「冰冻三尺」，掌力浑厚，击向$n的$l",
      "force" => 120,
      "attack" => 10,
      "parry" => 60,
      "dodge" => 50,
      "damage" => 48,
      "lvl" => 50,
      "damage_type" => "瘀伤",
      "skill_name" => "冰冻三尺"
    },
    %{
      "action" => "$N双手微抬，左右齐出，一招「水火不容」，已将$n$l笼罩",
      "force" => 150,
      "attack" => 12,
      "parry" => 71,
      "dodge" => 44,
      "damage" => 55,
      "lvl" => 70,
      "damage_type" => "瘀伤",
      "skill_name" => "水火不容"
    },
    %{
      "action" => "$N双掌翻腾，却欲停止，一式「万里雪飘」，飘然不定，击向$n$l",
      "force" => 180,
      "attack" => 15,
      "parry" => 60,
      "dodge" => 55,
      "damage" => 60,
      "lvl" => 90,
      "damage_type" => "瘀伤",
      "skill_name" => "万里雪飘"
    },
    %{
      "action" => "$N单掌直出，内劲十足，一式「寒冰无极」，掌法一快一慢，向$n的$l打去",
      "force" => 210,
      "attack" => 15,
      "parry" => 62,
      "dodge" => 60,
      "damage" => 70,
      "lvl" => 100,
      "damage_type" => "瘀伤",
      "skill_name" => "寒冰无极"
    },
    %{
      "action" => "$N快步踏出，双掌暗自运劲，一招「冰天雪地」，掌风已到$n$l",
      "force" => 240,
      "attack" => 18,
      "parry" => 71,
      "dodge" => 80,
      "damage" => 80,
      "lvl" => 110,
      "damage_type" => "瘀伤",
      "skill_name" => "冰天雪地"
    },
    %{
      "action" => "$N左掌忽地拍向$n，又突然收回，紧跟着右掌斜出，一招「",
      "force" => 280,
      "attack" => 25,
      "parry" => 80,
      "dodge" => 76,
      "damage" => 90,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "天寒地冻"
    }
  ]

  @impl true
  def id(), do: "hanbing-zhang"

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  @impl true
  def practice_cost(), do: %{qi: 65, neili: 60}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 80 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 70 ->
        {:error, "你的内力不够练寒冰掌。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  @doc """
  学习门槛（对照 `hanbing-zhang.c` valid_learn）
  
  - 必须空手
  - `me->query_skill("force") < 120` → 内功（有效等级）
  - `me->query("max_neili") < 600` → vitals
  - `me->query_skill("strike", 1) < 100` / `< 本门` → 掌法门槛
  LPC 以 `return 1` 收尾。
  """
  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练寒冰掌必须空手。\n"}

      Stats.effective(stats, "force") < 120 ->
        {:error, "你的内功火候不够，无法学寒冰掌。\n"}

      not is_integer(max_neili) or max_neili < 600 ->
        {:error, "你的内力太弱，无法练寒冰掌。\n"}

      Stats.skill(stats, "strike") < 100 ->
        {:error, "你的基本掌法火候太浅。\n"}

      Stats.skill(stats, "strike") < Stats.skill(stats, id()) ->
        {:error, "你的基本掌法水平有限，无法领会更高深的寒冰掌。\n"}

      true ->
        :ok
    end
  end

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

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
      "han" => Kantele.Combat.Skills.Performs.HanbingZhang.Han,
      "hen" => Kantele.Combat.Skills.Performs.HanbingZhang.Hen
    }
  end
end
