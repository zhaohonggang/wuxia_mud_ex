defmodule Kantele.Combat.Skills.SanyinWugongzhao do
  @moduledoc """
  武学实装「sanyin-wugongzhao」（源 sanyin-wugongzhao.c，由 translate_skill.exs 生成）
  
  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（末式「极意」已按 LPC 公式实装，见 @ultimate + ultimate_values/2）
  - 源码钩子/条件：perform_action_file, practice_skill, valid_combine
  - perform/exert 路由骨架见 tmp/perf_out/sanyin_wugongzhao/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  # 末式「极意」的静态部分；五项数值由 ultimate_values/2 出招时生成
  # （LPC `sanyin-wugongzhao.c` 末式，原文本含 RED/NOR 色码，已按本仓惯例剥离）
  @ultimate %{
    "action" => "$N凝神静气，使出极招 三阴蜈蚣爪之极意 ",
    "lvl" => 200,
    "skill_name" => "极意",
    "damage_type" => "抓伤"
  }

  @actions [
    %{
      "action" => "$N爪现青白，骨结隆起，自上而下撕扯$n的$l",
      "force" => 120,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 10,
      "damage" => 30,
      "lvl" => 0,
      "damage_type" => "抓伤"
    },
    %{
      "action" => "$N双手忽隐忽现，爪爪鬼魅般抓向$n的$l",
      "force" => 150,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 20,
      "damage" => 45,
      "lvl" => 30,
      "damage_type" => "抓伤"
    },
    %{
      "action" => "$N身形围$n一转，爪影纵横毫不留情对着$n的$l抓下",
      "force" => 180,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 30,
      "damage" => 55,
      "lvl" => 60,
      "damage_type" => "抓伤"
    },
    %{
      "action" => "$N一声怪叫，一爪横出直击$n的$l",
      "force" => 240,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 50,
      "damage" => 60,
      "lvl" => 90,
      "damage_type" => "抓伤",
      "skill_name" => "唯我独尊"
    },
    %{
      "action" => "$N两眼邪光闪动，身子飘飘忽忽，抽身探出一爪猛然击向$n的$l",
      "force" => 270,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 60,
      "damage" => 90,
      "lvl" => 120,
      "damage_type" => "抓伤",
      "skill_name" => "唯我独尊"
    }
  ]

  @impl true
  def id(), do: "sanyin-wugongzhao"

  @impl true
  def valid_enable(usage), do: usage in ["claw", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 30, neili: 31}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 40 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 40 ->
        {:error, "你的内力不够练三阴蜈蚣爪。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 sanyin-wugongzhao.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练三阴蜈蚣爪必须空手。\n"}

      not is_nil(max_neili) and max_neili < 200 ->
        {:error, "你的内力太弱，无法练三阴蜈蚣爪。\n"}

      Stats.skill(stats, "claw") < lvl ->
        {:error, "你的基本爪法水平有限，无法领会更高深的三阴蜈蚣爪法。\n"}

      true ->
        :ok
    end
  end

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
  #   force  = query_skill("force")/2   + random(query_skill("force"))
  #   attack = query_skill("claw")/4     + random(query_skill("claw")/2)
  #   dodge  = query_skill("dodge")/4   + random(query_skill("force")/3)
  #   parry  = query_skill("parry")/4   + random(query_skill("parry")/3)
  #   damage = query_skill("force")/3   + random(query_skill("claw")/3)
  defp ultimate_values(attacker, rng) do
    force = Skill.skill_of(attacker, "force")
    atk = Skill.skill_of(attacker, "claw")
    dodge = Skill.skill_of(attacker, "dodge")
    parry = Skill.skill_of(attacker, "parry")
    r = &Skill.lpc_random(rng, &1)

    %{
      "force" => div(force, 2) + r.(force),
      "attack" => div(atk, 4) + r.(div(atk, 2)),
      "dodge" => div(dodge, 4) + r.(div(force, 3)),
      "parry" => div(parry, 4) + r.(div(parry, 3)),
      "damage" => div(force, 3) + r.(div(atk, 3))
    }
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
      "zhua" => Kantele.Combat.Skills.Performs.SanyinWugongzhao.Zhua
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
