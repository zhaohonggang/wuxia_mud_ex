defmodule Kantele.Combat.Skills.HuntianBaojian do
  @moduledoc """
  武学实装「huntian-baojian」（源 huntian-baojian.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：difficult_level, exert_function_file, perform_action_file, practice_skill, valid_force
  - perform/exert 路由骨架见 tmp/perf_out/huntian_baojian/
  **已迁移：**`valid_learn(stats)` 匹配 LPC `huntian-baojian.c`：恒拒绝，
  文案与 LPC 源一致。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @actions [
    %{
      "action" => "$N施出一招",
      "force" => 481,
      "attack" => 161,
      "parry" => 114,
      "dodge" => 137,
      "damage" => 131,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N错步上前，一招",
      "force" => 485,
      "attack" => 180,
      "parry" => 121,
      "dodge" => 138,
      "damage" => 137,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N陡然使出",
      "force" => 451,
      "attack" => 193,
      "parry" => 113,
      "dodge" => 121,
      "damage" => 241,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N一声巨喝，贯出",
      "force" => 451,
      "attack" => 193,
      "parry" => 113,
      "dodge" => 121,
      "damage" => 241,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N施展",
      "force" => 261,
      "attack" => 221,
      "parry" => 209,
      "dodge" => 241,
      "damage" => 233,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N陡然使出",
      "force" => 373,
      "attack" => 103,
      "parry" => 241,
      "dodge" => 261,
      "damage" => 391,
      "lvl" => 0,
      "damage_type" => "割伤"
    },
    %{
      "action" => "$N施出一招",
      "force" => 424,
      "attack" => 239,
      "parry" => 254,
      "dodge" => 272,
      "damage" => 353,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N站立不动，一声暴喝，施出",
      "force" => 484,
      "attack" => 298,
      "parry" => 254,
      "dodge" => 267,
      "damage" => 339,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N施展",
      "force" => 884,
      "attack" => 251,
      "parry" => 304,
      "dodge" => 329,
      "damage" => 358,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N陡然使出",
      "force" => 703,
      "attack" => 393,
      "parry" => 513,
      "dodge" => 321,
      "damage" => 461,
      "lvl" => 0,
      "damage_type" => "刺伤"
    },
    %{
      "action" => "$N施出一招",
      "force" => 884,
      "attack" => 398,
      "parry" => 454,
      "dodge" => 312,
      "damage" => 433,
      "lvl" => 0,
      "damage_type" => "刺伤"
    }
  ]

  @impl true
  def id(), do: "huntian-baojian"

  # LPC huntian-baojian.c: int double_attack() { return 1; }
  @impl true
  def double_attack, do: true

  @impl true
  def valid_enable(usage), do: usage in ["force", "parry", "unarmed"]

  @impl true
  def valid_learn(_stats), do: {:error, "%……—（%￥·！·！·*#--\n"}

  # LPC `query_neili_improve(object me)`（源 huntian-baojian.c）：`lvl*lvl*15*50/100/200`，逐步整除。
  @impl true
  def query_neili_improve(stats, _character) do
    lvl = Stats.skill(stats, "huntian-baojian")

    div(div(lvl * lvl * 15 * 50, 100), 200)
  end

  # LPC `int difficult_level()` → 9000（研修速度分母 100 + 本值）。
  @impl true
  def difficult_level(_stats), do: 9000

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  @impl true
  def exert_list() do
    %{
      "powerup" => Kantele.Combat.Skills.Performs.HuntianBaojian.Powerup,
      "sword" => Kantele.Combat.Skills.Performs.HuntianBaojian.Sword
    }
  end
end
