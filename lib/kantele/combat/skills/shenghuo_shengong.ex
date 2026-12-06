defmodule Kantele.Combat.Skills.ShenghuoShengong do
  @moduledoc """
  圣火神功（对照 `kungfu/skill/shenghuo-shengong.c`）

  内功载体：`valid_enable("force")`；仅可学不可练。
  `valid_force` 接受 圣火心法 共存。

  核对说明：
  - LPC `valid_learn` 的「无性」性别限制按 `meta.env[:gender]` 实装（>49 级拒绝）；
    引擎无 LPC `::valid_learn` 的父类附加检查（`can_learn` 系列），此层未迁移。
  - `query_neili_improve` 成长公式未接入。
  - `hit_ob` 被动（圣火令法连击）属攻击侧被动，未建模。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @impl true
  def id(), do: "shenghuo-shengong"

  # LPC hit_ob（combatd.c:707 force 路径）：门控 lvl<140、damage_bonus 为 0、
  # force 未映射本技能、sword 未映射 shenghuo-ling、无武器、武器非 sword、flvl<140、
  # shenghuo-ling/hit 已置、neili<200 → 不触发；
  # 触发条件 lvl/2 + random(lvl) > 对手 force 等级（且 max_hit 未置）。
  # LPC 实际效果 = 多段 do_attack 剑招连绵，单轮无此通道，仅还原文案。
  # shenghuo-ling/hit、max_hit 去重标志未建模（按未置处理）。
  @impl true
  def hit_ob(attacker, victim, db, _factor, rng) do
    lvl = Map.get(attacker.skills, id(), 0)
    flvl = Map.get(attacker.skills, "shenghuo-ling", 0)

    if lvl < 140 or db <= 0 or Map.get(attacker.mapped, "force") != id() or
         Map.get(attacker.mapped, "sword") != "shenghuo-ling" or
         is_nil(attacker.weapon_name) or attacker.weapon_skill_type != "sword" or
         flvl < 140 or attacker.neili < 200 do
      {0, nil}
    else
      if div(lvl, 2) + Kantele.Combat.Engine.rand(rng, max(lvl, 1)) >
           Map.get(victim.skills, "force", 0) do
        msg = "\n刹那间$N身法陡然加快，剑招连绵而出，招式诡异无比，令$n难以琢磨。\n"
        {0, msg, []}
      else
        {0, nil}
      end
    end
  end

  @impl true
  def valid_enable(usage), do: usage == "force"

  @impl true
  def valid_force(force), do: force == "shenghuo-xinfa"

  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())

    cond do
      gender_of(character) == "无性" and lvl > 49 ->
        {:error, "你无根无性，阴阳不调，难以领会高深的圣火神功。\n"}

      Stats.int(stats) < 32 ->
        {:error, "你先天悟性不够，无法领悟圣火神功。\n"}

      Stats.skill(stats, "force") < 180 ->
        {:error, "你的基本内功火候还不够，还不能学习圣火神功。\n"}

      true ->
        :ok
    end
  end

  defp gender_of(%{meta: %{env: %{gender: gender}}}) when is_binary(gender), do: gender
  defp gender_of(_), do: "男性"

  @doc "只能学(learn)不能练（LPC practice_skill 返回失败）"
  @impl true
  def practice_cost(), do: nil

  # LPC `query_neili_improve(object me)`（源 shenghuo-shengong.c）：`lvl*lvl*15*16/100/200`，逐步整除。
  @impl true
  def query_neili_improve(stats, _character) do
    lvl = Stats.skill(stats, "shenghuo-shengong")

    div(div(lvl * lvl * 15 * 16, 100), 200)
  end

  @impl true
  def query_action(_level, _rng \\ &:rand.uniform/1), do: %{}

  @impl true
  def exert_list() do
    %{
      "powerup" => Kantele.Combat.Skills.ShenghuoShengong.Powerup,
      "shield" => Kantele.Combat.Skills.ShenghuoShengong.Shield
    }
  end
end

defmodule Kantele.Combat.Skills.ShenghuoShengong.Powerup do
  @moduledoc """
  运功「powerup」（对照 `kungfu/skill/shenghuo-shengong/powerup.c`）

  需 150 内力，耗 150；临时提升 attack=dodge=parry=圣火/3，持续 圣火 秒；
  战斗中 busy 1..3 轮。
  """

  use Kantele.Combat.Performs.Simple,
    spec: %Kantele.Combat.Performs.Spec{
      id: "shenghuo-shengong/powerup",
      gates: [
        {:neili_min, 150, "你的内力不够。\n"},
        {:no_buff, "powerup", "你已经在运功中了。\n"}
      ],
      costs: %{neili: 150},
      effects: [
        {:buff, "powerup",
         %{
           attack: {:div, {:skill, "shenghuo-shengong"}, 3},
           dodge: {:div, {:skill, "shenghuo-shengong"}, 3},
           parry: {:div, {:skill, "shenghuo-shengong"}, 3}
         }}
      ],
      busy: {:if_fighting, {:random, 1, 3}},
      duration: {:skill, "shenghuo-shengong"},
      expire_message: "你的圣火神功运行完毕，长长地吐了口气，将内力收回丹田。\n",
      message: "$N默运圣火神功，脸色先由黄翻紫，紧接着由紫翻蓝，再由蓝翻红，最后又恢复为黄色，甚为诡异。\n"
    }
end

defmodule Kantele.Combat.Skills.ShenghuoShengong.Shield do
  @moduledoc """
  运功「shield」（对照 `kungfu/skill/shenghuo-shengong/shield.c`）

  需圣火 ≥40，耗 100 内力，临时提升 armor=圣火/2，持续 圣火 秒；战斗中 busy 2 轮。
  """

  use Kantele.Combat.Performs.Simple,
    spec: %Kantele.Combat.Performs.Spec{
      id: "shenghuo-shengong/shield",
      gates: [
        {:neili_min, 100, "你的真气不够。\n"},
        {:skill_min, "shenghuo-shengong", 40, "你的圣火神功等级不够。\n"},
        {:no_buff, "shield", "你已经在运功中了。\n"}
      ],
      costs: %{neili: 100},
      effects: [
        {:buff, "shield", %{armor: {:div, {:skill, "shenghuo-shengong"}, 2}}}
      ],
      busy: {:if_fighting, 2},
      duration: {:skill, "shenghuo-shengong"},
      expire_message: "你的圣火神功运行完毕，将内力收回丹田。\n",
      message: "$N默念圣火神功口诀，一股真气流至奇经八脉，护住全身。\n"
    }
end
