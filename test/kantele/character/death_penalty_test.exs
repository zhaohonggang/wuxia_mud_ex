defmodule Kantele.Character.DeathPenaltyTest do
  @moduledoc """
  死亡惩罚结算（`Kantele.Character.DeathPenalty`）与杀戮保护（`Kantele.Character.DieGuard`）单测。

  覆盖 LPC `adm/daemons/combatd.c:1937-2010` 与 `feature/skill.c:185` 的移植：
  - 无保护死亡：shen/weiwang/combat_exp/score 按比例扣、potential 砍半差额、
    max_neili -20、掉技能（未打通生死玄关 100%）。
  - 有死亡保护丹：不扣属性、消耗一次保护、no_death +1。
  - 巫师 temp 保护：不扣属性、不消耗丹。
  - 巫师角色：完全不惩罚。
  - 已打通生死玄关：掉技能概率按 combat_exp 分档。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character
  alias Kantele.Character.Combat
  alias Kantele.Character.DeathPenalty
  alias Kantele.Character.DieGuard
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  # 强制命中掉技能的随机函数（rand.(100) 返回 1 → 0 < flag 恒真，除非 flag=0）
  defp always_roll_1(_n), do: 1
  # 永不命中（rand.(100) 返回 100 → 99 < flag，flag<100 时恒假）
  defp never_roll_100(_n), do: 100

  defp character(opts \\ []) do
    stats =
      Stats.new()
      |> Map.put(:shen, Keyword.get(opts, :shen, 100))
      |> Map.put(:weiwang, Keyword.get(opts, :weiwang, 100))
      |> Map.put(:combat_exp, Keyword.get(opts, :combat_exp, 10_000))
      |> Map.put(:score, Keyword.get(opts, :score, 100))
      |> Map.put(:potential, Keyword.get(opts, :potential, 1000))
      |> Map.put(:learned_points, Keyword.get(opts, :learned_points, 0))
      |> Map.put(:skills, Keyword.get(opts, :skills, %{"sword" => 50, "dodge" => 1}))

    vitals =
      Vitals.new()
      |> Map.put(:max_neili, Keyword.get(opts, :max_neili, 200))

    %Character{
      id: "dp-test-#{System.unique_integer([:positive])}",
      name: "测试者",
      pid: self(),
      room_id: "z:room",
      attributes: Keyword.get(opts, :attributes, %{}),
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
        env: Keyword.get(opts, :env, %{}),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  describe "无保护死亡 → 按公式扣属性" do
    test "shen/weiwang/combat_exp/score 按比例扣、potential 砍半差额、max_neili -20" do
      {c, outcome} = DeathPenalty.penalize(character(), &never_roll_100/1)

      assert outcome == :penalized
      assert c.meta.stats.shen == 90
      assert c.meta.stats.weiwang == 90
      assert c.meta.stats.combat_exp == 9_700
      assert c.meta.stats.score == 90
      # potential 1000 > learned 0 → 1000 + (0-1000)/2 = 500
      assert c.meta.stats.potential == 500
      assert c.meta.vitals.max_neili == 180
    end

    test "未打通生死玄关 → 掉技能（100%）" do
      {c, :penalized} = DeathPenalty.penalize(character(), &always_roll_1/1)
      # sword 50 → 49；dodge 1 → 跌破 1 删除
      assert c.meta.stats.skills["sword"] == 49
      refute Map.has_key?(c.meta.stats.skills, "dodge")
    end

    test "potential <= learned_points 时不动" do
      {c, :penalized} =
        DeathPenalty.penalize(
          character(potential: 500, learned_points: 800),
          &never_roll_100/1
        )

      assert c.meta.stats.potential == 500
    end
  end

  describe "有死亡保护丹 → 不扣属性，消耗一次保护" do
    test "guard/death 2 → 1，no_death +1，属性不变" do
      before = character(env: %{"skybook/guard/death" => 2})
      {c, outcome} = DeathPenalty.penalize(before, &always_roll_1/1)

      assert outcome == :protected
      assert c.meta.stats.shen == 100
      assert c.meta.stats.combat_exp == 10_000
      assert c.meta.vitals.max_neili == 200
      assert c.meta.env["skybook/guard/death"] == 1
      assert c.meta.env["skybook/no_death"] == 1
    end
  end

  describe "巫师 temp 保护（guard_death）→ 不扣属性、不消耗丹" do
    test "guard_death temp 存在 → :protected，丹不减少，no_death +1" do
      before = character(env: %{"skybook/guard/death" => 3}, temp: %{"guard_death" => 1})
      {c, outcome} = DeathPenalty.penalize(before, &always_roll_1/1)

      assert outcome == :protected
      assert c.meta.stats.shen == 100
      assert c.meta.env["skybook/guard/death"] == 3
      assert c.meta.env["skybook/no_death"] == 1
    end
  end

  describe "巫师角色 → 完全不惩罚" do
    test "wiz_level >= 1 → :wizard，属性全不变" do
      before = character(attributes: %{"wiz_level" => 1})
      {c, outcome} = DeathPenalty.penalize(before, &always_roll_1/1)

      assert outcome == :wizard
      assert c.meta.stats.shen == 100
      assert c.meta.stats.skills["sword"] == 50
    end
  end

  describe "已打通生死玄关 → 掉技能概率按实战经验分档" do
    test "60M → 0%（不掉技能）" do
      assert DeathPenalty.skill_loss_chance(
               character(env: %{death: true}, combat_exp: 60_000_000)
             ) == 0
    end

    test "35M → 10%" do
      assert DeathPenalty.skill_loss_chance(
               character(env: %{death: true}, combat_exp: 35_000_000)
             ) == 10
    end

    test "25M → 20%" do
      assert DeathPenalty.skill_loss_chance(
               character(env: %{death: true}, combat_exp: 25_000_000)
             ) == 20
    end

    test "12M → 40%" do
      assert DeathPenalty.skill_loss_chance(
               character(env: %{death: true}, combat_exp: 12_000_000)
             ) == 40
    end

    test "6M → 50%" do
      assert DeathPenalty.skill_loss_chance(character(env: %{death: true}, combat_exp: 6_000_000)) ==
               50
    end

    test "1M → 70%" do
      assert DeathPenalty.skill_loss_chance(character(env: %{death: true}, combat_exp: 1_000_000)) ==
               70
    end

    test "未打通 → 100%" do
      assert DeathPenalty.skill_loss_chance(character(combat_exp: 60_000_000)) == 100
    end

    test "death 标志 + 60M → 不扣技能（即使 rand 命中）" do
      {c, :penalized} =
        DeathPenalty.penalize(
          character(env: %{death: true}, combat_exp: 60_000_000),
          &always_roll_1/1
        )

      assert c.meta.stats.skills["sword"] == 50
    end
  end

  describe "保护状态查询" do
    test "protection_count / protected? / death_gate?" do
      c = character(env: %{"skybook/guard/death" => 1, death: true})
      assert DeathPenalty.protection_count(c) == 1
      assert DeathPenalty.protected?(c)
      assert DeathPenalty.death_gate?(c)

      c2 = character()
      assert DeathPenalty.protection_count(c2) == 0
      refute DeathPenalty.protected?(c2)
      refute DeathPenalty.death_gate?(c2)
    end

    test "put_protection / put_death_gate 写回" do
      c =
        character()
        |> DeathPenalty.put_protection(5)
        |> DeathPenalty.put_death_gate(true)

      assert DeathPenalty.protection_count(c) == 5
      assert DeathPenalty.death_gate?(c)
    end
  end

  describe "DieGuard 倒计时" do
    test "duration 2 → 1 继续" do
      assert DieGuard.update_condition(%{"duration" => 2}) == {:continue, %{"duration" => 1}}
    end

    test "duration 1 → 到期" do
      assert DieGuard.update_condition(%{"duration" => 1}) == {:expire}
    end

    test "裸整数 duration 也支持" do
      assert DieGuard.update_condition(2) == {:continue, %{"duration" => 1}}
      assert DieGuard.update_condition(1) == {:expire}
    end

    test "info/1 构造施加载荷" do
      assert DieGuard.info(6000) == %{"duration" => 6000}
    end
  end
end
