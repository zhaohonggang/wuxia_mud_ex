defmodule Kantele.Combat.Skills.RulaiZhang do
  @moduledoc """
  武学实装「rulai-zhang」（源 rulai-zhang.c，由 translate_skill.exs 生成）

  **已迁移**：武学实装已包含静态招式、valid_enable、practice_cost 等基础实装。
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：hit_ob, perform_action_file, practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/rulai_zhang/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N一声大喝，左掌叠于右掌之上，劈向$n",
      "force" => 210,
      "attack" => 22,
      "parry" => 31,
      "dodge" => 30,
      "damage" => 15,
      "lvl" => 0,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N面色凝重，双掌轻抖，飘忽不定地拍向$n",
      "force" => 270,
      "attack" => 38,
      "parry" => 33,
      "dodge" => 25,
      "damage" => 30,
      "lvl" => 20,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N气沉丹田，双掌幻化一片掌影，将$n笼罩于内。",
      "force" => 320,
      "attack" => 62,
      "parry" => 44,
      "dodge" => 43,
      "damage" => 35,
      "lvl" => 40,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N跨前一步，右掌中攻直进，向$n的$l连击三掌",
      "force" => 370,
      "attack" => 75,
      "parry" => 68,
      "dodge" => 55,
      "damage" => 50,
      "lvl" => 60,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N沉身顿气，贯出双掌，顿时只见一片掌影攻向$n",
      "force" => 420,
      "attack" => 82,
      "parry" => 80,
      "dodge" => 52,
      "damage" => 30,
      "lvl" => 80,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N双掌平挥，猛击向$n的$l，毫无半点花巧可言",
      "force" => 460,
      "attack" => 103,
      "parry" => 101,
      "dodge" => 65,
      "damage" => 50,
      "lvl" => 100,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N体内真气迸发，双掌缤纷拍出，顿时一片掌影笼罩$n",
      "force" => 510,
      "attack" => 128,
      "parry" => 125,
      "dodge" => 63,
      "damage" => 80,
      "lvl" => 120,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N左掌虚晃，右掌携着千钧之力猛然向$n的头部击落",
      "force" => 530,
      "attack" => 125,
      "parry" => 152,
      "dodge" => 77,
      "damage" => 90,
      "lvl" => 140,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N身子蓦的横移，右手横扫$n的$l，左手攻向$n的胸口",
      "force" => 580,
      "attack" => 131,
      "parry" => 115,
      "dodge" => 80,
      "damage" => 100,
      "lvl" => 160,
      "damage_type" => "内伤"
    },
    %{
      "action" => "$N陡然一声暴喝，真气迸发，双掌同时击向$n的$l",
      "force" => 620,
      "attack" => 132,
      "parry" => 123,
      "dodge" => 81,
      "damage" => 130,
      "lvl" => 180,
      "damage_type" => "内伤"
    }
  ]

  @impl true
  def id(), do: "rulai-zhang"

  # LPC rulai-zhang.c: int double_attack() { return 1; }
  @impl true
  def double_attack, do: true

  @impl true
  def valid_enable(usage), do: usage in ["parry", "strike"]

  # LPC `hit_ob(me, victim, i, damage_bonus)`（kungfu/skill/rulai-zhang.c:135）
  #
  # 门（C 短路求值顺序原样保留）：`me->is_busy()` 为真直接 0、**不消耗随机数**；
  # 否则先掷 `random(2)==0` 拒绝，再看对手 busy / damage<150 / neili<600 /
  # `action_flag==0` / buddhism<300 / rulai-zhang<180。
  # 过门后：`start_busy(1+random(3))`、自耗 200，固定打 4 段
  # `do_attack(me, victim, 0, 20)`（第 4 参 20 非 `combat.h` 常量，LPC 原样传入，
  # 仅影响 `attack_type == TYPE_REGULAR` 的还手分支——本引擎未建模 guarding/还手，
  # 故不落地）。
  # 之后 `damage/6 > 对手 con` 时再自耗 80、追加 `(damage-120)/2` 创伤并返回文案；
  # 否则末尾 `return 1` → `plain_damage: 1`。
  #
  # 未建模：`!living(victim)`（引擎只对活着的防守方调 hit_ob）、
  # `query_temp("rulai-zhang/hit_msg")` 去重（按每次展示）、
  # `RANK_D->query_respect/query_self` 动态敬称（GAP #758，此处用固定称谓）。
  @multi_msg "\n$N忽然喝道：「大侠，接在下一掌。」说罢轻飘飘拍出一掌，招式甚为寻常。但掌到中途，忽然微微摇晃，登时一掌变两掌，两掌又变四掌，四势连环，尽数笼罩$n周身。\n"
  @wound_msgs [
    "$n被$N凌厉的掌风划中气门，只感内息窒滞，“哇”的喷出一口鲜血！\n",
    "$N一掌拍出，只听$n胸前“喀嚓喀嚓”几声脆响，竟似断了数根肋骨！\n"
  ]

  @impl true
  def hit_ob(attacker, victim, damage, _factor, rng) do
    neili = Map.get(attacker, :neili) || 0
    lvl = Skill.skill_of(attacker, id())

    cond do
      (Map.get(attacker, :busy) || 0) > 0 ->
        {0, nil}

      # 非 busy 才消耗这次 random(2)（LPC `random(2) == 0` 为拒绝）
      Skill.lpc_random(rng, 2) == 0 or
        (Map.get(victim, :busy) || 0) > 0 or damage < 150 or neili < 600 or
        (Map.get(attacker, :action_flag) || 0) == 0 or
        Skill.skill_of(attacker, "buddhism") < 300 or lvl < 180 ->
        {0, nil}

      true ->
        busy = 1 + Skill.lpc_random(rng, 3)
        attacks = %{count: 4, busy: busy}

        if div(damage, 6) > (Map.get(victim, :con) || 0) do
          text = @multi_msg <> Enum.at(@wound_msgs, Skill.lpc_random(rng, 2))
          {div(damage - 120, 2), text, [], %{attacker_neili: 280, extra_attacks: attacks}}
        else
          {0, @multi_msg, [], %{attacker_neili: 200, plain_damage: 1, extra_attacks: attacks}}
        end
    end
  end

  @impl true
  def practice_cost(), do: %{qi: 180, neili: 200}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 200 ->
        {:error, "你的体力太低了。\n"}

      character.meta.vitals.neili < 220 ->
        {:error, "你的内力不够练千手如来掌。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 rulai-zhang.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练千手如来掌必须空手。\n"}

      Stats.con(stats) < 32 ->
        {:error, "你先天根骨不足，无法学习千手如来掌。\n"}

      Stats.dex(stats) < 30 ->
        {:error, "你先天身法不足，无法学习千手如来掌。\n"}

      Stats.skill(stats, "buddhism") < 300 ->
        {:error, "你的禅宗心法不够，无法练千手如来掌。\n"}

      Stats.skill(stats, "force") < 300 ->
        {:error, "你的内功火候不够，无法练千手如来掌。\n"}

      not is_nil(max_neili) and max_neili < 3500 ->
        {:error, "你的内力修为太浅，无法练千手如来掌。\n"}

      Stats.skill(stats, "strike") < 200 ->
        {:error, "你的基本掌法火候不够，无法练千手如来掌。\n"}

      Stats.skill(stats, "strike") < lvl ->
        {:error, "你的基本掌法水平有限，无法领会更高深的千手如来掌。\n"}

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
      "zong" => Kantele.Combat.Skills.Performs.RulaiZhang.Zong
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
