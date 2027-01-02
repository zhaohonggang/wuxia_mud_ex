defmodule Kantele.Combat.Skills.QixingShou do
  @moduledoc """
  武学实装「qixing-shou」（源 qixing-shou.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：perform_action_file, practice_skill, valid_combine
  - perform/exert 路由骨架见 tmp/perf_out/qixing_shou/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N右手五指分开，微微一拂，一式「天枢指」拂向$n的膻中要穴",
      "force" => 100,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 15,
      "damage" => 15,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "天枢指"
    },
    %{
      "action" => "$N侧身掠向$n，一式「天旋指」，左手五指拨向$n的胸前大穴",
      "force" => 130,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 20,
      "damage" => 30,
      "lvl" => 30,
      "damage_type" => "瘀伤",
      "skill_name" => "天旋指"
    },
    %{
      "action" => "$N使一式「天玑指」，左掌虚攻，并指斜前翻出，拍向$n的肩井穴",
      "force" => 170,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 25,
      "damage" => 40,
      "lvl" => 60,
      "damage_type" => "内伤",
      "skill_name" => "天玑指"
    },
    %{
      "action" => "$N微微侧身，右掌勾上，一式「天权指」，缓缓拂向$n的天突穴",
      "force" => 190,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 25,
      "damage" => 45,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "天权指"
    },
    %{
      "action" => "$N使一式「玉衡指」，身影不定地掠至$n身后，猛地拍向$n的大椎穴",
      "force" => 220,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 30,
      "damage" => 50,
      "lvl" => 100,
      "damage_type" => "瘀伤",
      "skill_name" => "玉衡指"
    },
    %{
      "action" => "$N施出「开阳指」，双手向外一拨，逼向$n的华盖、璇玑、紫宫几处大穴",
      "force" => 250,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 35,
      "damage" => 55,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "开阳指"
    },
    %{
      "action" => "$N一式「摇光指」，居高临下，拂出一道劲力罩向$n的百会大穴",
      "force" => 280,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 40,
      "damage" => 65,
      "lvl" => 140,
      "damage_type" => "内伤",
      "skill_name" => "摇光指"
    },
    %{
      "action" => "$N施展出「璇玑开破」，双手疾拂，一环环的劲气逼向$n的上中下各大要穴",
      "force" => 320,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 45,
      "damage" => 70,
      "lvl" => 160,
      "damage_type" => "内伤",
      "skill_name" => "璇玑开破"
    }
  ]

  @impl true
  def id(), do: "qixing-shou"

  @impl true
  def valid_enable(usage), do: usage in ["hand", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 80, neili: 53}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 100 ->
        {:error, "你的体力太低了，无法练七星分天手。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的体力太低了，无法练七星分天手。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 qixing-shou.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练七星分天手必须空手。\n"}

      Stats.skill(stats, "force") < 100 ->
        {:error, "你的内功火候不够，无法学七星分天手。\n"}

      not is_nil(max_neili) and max_neili < 800 ->
        {:error, "你的内力太弱，无法练七星分天手。\n"}

      Stats.skill(stats, "hand") < 80 ->
        {:error, "你的基本手法太差，无法学习七星分天手。\n"}

      Stats.skill(stats, "hand") < lvl ->
        {:error, "你基本手法火候不够，无法领会更高深的七星分天手。\n"}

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
      "po" => Kantele.Combat.Skills.Performs.QixingShou.Po
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
