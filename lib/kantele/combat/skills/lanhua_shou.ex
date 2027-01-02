defmodule Kantele.Combat.Skills.LanhuaShou do
  @moduledoc """
  武学实装「lanhua-shou」（源 lanhua-shou.c，由 translate_skill.exs 生成）
  
  **已迁移**：静态招式 8 式、valid_enable（hand/parry）、practice_cost（qi 80 / neili 53）、
  valid_learn（空手/force 150/max_neili 1200/hand 基础/hand 等级）、query_skill_name、
  perform_list（fei/fu）。
  
  核对说明：
  - 动态招式：query_action/3 已实现 LPC「兰花指」分支（level>100 且 10% 概率且
    jingluo-xue>100 且 neili>1000 时施展固定数值动态招式；否则 NewRandom(i, 20,
    level/5) 从前 i 式中随机）。LPC 中 `me->add("neili", -300)` 的扣内副作用由
    调用层在 perform 结算时处理，query_action/3 仅负责选招与数值生成。
  - practice_check/1 已实现 LPC practice_skill 的 qi<100 / neili<60 门控及空手检查。
  - valid_combine("luoying-shenzhang")：ex Skill behaviour 未建模此回调，记为核对说明。
  - perform_action_file：默认从 perform_list() 查，已对应 fei/fu 两个 perform。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  alias Kantele.Combat.Skill

  @actions [
    %{
      "action" => "$N右手五指分开，微微一拂，一式「花疏云淡」拂向$n的膻中要穴",
      "force" => 100,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 15,
      "damage" => 15,
      "lvl" => 0,
      "damage_type" => "瘀伤",
      "skill_name" => "花疏云淡"
    },
    %{
      "action" => "$N侧身掠向$n，一式「轻云蔽月」，左手五指拨向$n的胸前大穴",
      "force" => 130,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 20,
      "damage" => 30,
      "lvl" => 30,
      "damage_type" => "瘀伤",
      "skill_name" => "轻云蔽月"
    },
    %{
      "action" => "$N使一式「云破月来」，左掌虚攻，并指斜前翻出，拍向$n的肩井穴",
      "force" => 170,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 25,
      "damage" => 40,
      "lvl" => 60,
      "damage_type" => "内伤",
      "skill_name" => "云破月来"
    },
    %{
      "action" => "$N微微侧身，右掌勾上，一式「幽兰弄影」，缓缓拂向$n的天突穴",
      "force" => 190,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 25,
      "damage" => 45,
      "lvl" => 80,
      "damage_type" => "瘀伤",
      "skill_name" => "幽兰弄影"
    },
    %{
      "action" => "$N使一式「芳兰竟体」，身影不定地掠至$n身后，猛地拍向$n的大椎穴",
      "force" => 220,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 30,
      "damage" => 50,
      "lvl" => 100,
      "damage_type" => "瘀伤",
      "skill_name" => "芳兰竟体"
    },
    %{
      "action" => "$N施出「兰桂齐芳」，双手向外一拨，逼向$n的华盖、璇玑、紫宫几处大穴",
      "force" => 250,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 35,
      "damage" => 55,
      "lvl" => 120,
      "damage_type" => "瘀伤",
      "skill_name" => "兰桂齐芳"
    },
    %{
      "action" => "$N一式「月影花香」，居高临下，拂出一道劲力罩向$n的百会大穴",
      "force" => 280,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 40,
      "damage" => 65,
      "lvl" => 140,
      "damage_type" => "内伤",
      "skill_name" => "月影花香"
    },
    %{
      "action" => "$N施展出「花好月圆」，双手疾拂，一环环的劲气逼向$n的上中下各大要穴",
      "force" => 320,
      "attack" => 0,
      "parry" => 0,
      "dodge" => 45,
      "damage" => 70,
      "lvl" => 160,
      "damage_type" => "内伤",
      "skill_name" => "花好月圆"
    }
  ]

  @impl true
  def id(), do: "lanhua-shou"

  @impl true
  def valid_enable(usage), do: usage in ["hand", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 80, neili: 53}

  # LPC `practice_skill(object me)`（源 lanhua-shou.c）：
  #   qi<100 或 neili<60 拒绝练习；否则扣 qi80/neili53（扣除由练习命令层按 practice_cost 落地）
  @impl true
  def practice_check(character) do
    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练兰花拂穴手必须空手。\n"}

      character.meta.vitals.qi < 100 ->
        {:error, "你的体力太低了，无法练兰花拂穴手。\n"}

      character.meta.vitals.neili < 60 ->
        {:error, "你的体力太低了，无法练兰花拂穴手。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 lanhua-shou.c）
  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())
    max_neili = max_neili_of(character)

    cond do
      Skill.wielding?(character) or Skill.secondary_wielding?(character) ->
        {:error, "练兰花拂穴手必须空手。\n"}

      Stats.skill(stats, "force") < 150 ->
        {:error, "你的内功火候不够，无法学兰花拂穴手。\n"}

      not is_nil(max_neili) and max_neili < 1200 ->
        {:error, "你的内力太弱，无法练兰花拂穴手。\n"}

      Stats.skill(stats, "hand") < 100 ->
        {:error, "你的基本手法太差，无法学习兰花拂穴手。\n"}

      Stats.skill(stats, "hand") < lvl ->
        {:error, "你的基本手法火候不够，无法领会更高深的兰花拂穴手。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    query_action(level, rng, nil)
  end

  @impl true
  def query_action(level, rng, attacker) do
    jingluo = Skill.skill_of(attacker, "jingluo-xue")
    neili = Map.get(attacker, :neili, 0)

    # LPC: if (level > 100 && random(10) == 1 &&
    #            me->query_skill("jingluo-xue", 1) > 100 &&
    #            me->query("neili") > 1000)
    #     me->add("neili", -300);
    #     return dynamic 兰花指
    dynamic? =
      level > 100 and
        Skill.lpc_random(rng, 10) == 0 and
        jingluo > 100 and
        neili > 1000

    if dynamic? do
      %{
        "action" => "$N两臂交叉置于胸前，指形作兰花状陡然翻上，疾点$n胸前诸多要穴",
        "attack" => 100,
        "dodge" => 300,
        "parry" => 300,
        "damage" => 100,
        "force" => 200,
        "lvl" => 0,
        "damage_type" => "点穴",
        "skill_name" => "兰花指"
      }
    else
      # LPC: for (i = sizeof(action); i > 0; i--)
      #          if(level > action[i - 1]["lvl"])
      #              return action[NewRandom(i, 20, level / 5)];
      i = Enum.count(@actions, fn action -> level > Map.get(action, "lvl", 0) end)
      idx = if i > 0, do: Skill.new_random(i, rng), else: 0
      Enum.at(@actions, idx) || List.first(@actions)
    end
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
      "fei" => Kantele.Combat.Skills.Performs.LanhuaShou.Fei,
      "fu" => Kantele.Combat.Skills.Performs.LanhuaShou.Fu
    }
  end

  # LPC `me->query("max_neili")`：vitals 里的上限值（不在 Stats 里）
  defp max_neili_of(%{meta: %{vitals: %{max_neili: n}}}) when is_integer(n), do: n
  defp max_neili_of(_character), do: nil
end
