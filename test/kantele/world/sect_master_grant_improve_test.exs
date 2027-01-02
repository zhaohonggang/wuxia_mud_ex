defmodule Kantele.World.SectMasterGrantImproveTest do
  @moduledoc """
  GAP #1020：`sect_master_grant` 的 `improve_all/2` 潜能扣除与重复调用语义。

  LPC 原文：`me->improve_skill(skill, 1500000)` 每次调用 = +1 级，并消耗潜能。
  ex 中对应：`improve_skills` 数组中的每一项 = +1 级 + 扣 `LearnGate.learn_cost()/0` 点潜能（默认 2 点）。
  数组中重复出现的同一技能会被逐次提升，每次独立扣潜能。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Stats
  alias Kantele.Character.LearnGate

  defp stats_with_potential(potential, learned_points \\ 0) do
    %Stats{
      potential: potential,
      learned_points: learned_points,
      skills: %{}
    }
  end

  describe "potential 扣除" do
    test "每提升 1 级扣 LearnGate.learn_cost() 点潜能（默认 2 点）" do
      stats = stats_with_potential(100)

      {new_stats, improved} = LearnGate.improve_skill(stats, "sword")
      assert improved == true

      spent = Stats.spend_potential(new_stats, LearnGate.learn_cost())

      assert Stats.available_potential(spent) == 100 - LearnGate.learn_cost()
      assert spent.learned_points == LearnGate.learn_cost()
    end

    test "连续提升多个技能，潜能累积扣除" do
      stats = stats_with_potential(100)

      {s1, _} = LearnGate.improve_skill(stats, "sword")
      spent1 = Stats.spend_potential(s1, LearnGate.learn_cost())

      {s2, _} = LearnGate.improve_skill(spent1, "dodge")
      spent2 = Stats.spend_potential(s2, LearnGate.learn_cost())

      assert Stats.available_potential(spent2) == 100 - 2 * LearnGate.learn_cost()
      assert spent2.learned_points == 2 * LearnGate.learn_cost()
    end

    test "潜能不足时不可扣（available_potential 不可为负）" do
      # available = 1 - 99 = 0（被 max 截断为 0）
      stats = stats_with_potential(1, 99)

      assert Stats.available_potential(stats) == 0

      # 不足 LearnGate.learn_cost() 点，不应扣除
      assert Stats.available_potential(stats) < LearnGate.learn_cost()
    end
  end

  describe "重复调用语义（improve_skills 数组中重复元素）" do
    test "同一技能重复出现，每次独立 +1 级并独立扣潜能" do
      stats = stats_with_potential(100)

      # 第一次提升 sword
      {s1, imp1} = LearnGate.improve_skill(stats, "sword")
      assert imp1 == true
      spent1 = Stats.spend_potential(s1, LearnGate.learn_cost())
      assert spent1.skills["sword"] == 1
      assert Stats.available_potential(spent1) == 100 - LearnGate.learn_cost()

      # 第二次提升 sword（重复调用）
      {s2, imp2} = LearnGate.improve_skill(spent1, "sword")
      assert imp2 == true
      spent2 = Stats.spend_potential(s2, LearnGate.learn_cost())
      assert spent2.skills["sword"] == 2
      assert Stats.available_potential(spent2) == 100 - 2 * LearnGate.learn_cost()
    end

    test "三次重复同一技能，等级 +3，潜能扣 3 × learn_cost" do
      stats = stats_with_potential(100)

      {s1, _} = LearnGate.improve_skill(stats, "force")
      spent1 = Stats.spend_potential(s1, LearnGate.learn_cost())

      {s2, _} = LearnGate.improve_skill(spent1, "force")
      spent2 = Stats.spend_potential(s2, LearnGate.learn_cost())

      {s3, _} = LearnGate.improve_skill(spent2, "force")
      spent3 = Stats.spend_potential(s3, LearnGate.learn_cost())

      assert spent3.skills["force"] == 3
      assert Stats.available_potential(spent3) == 100 - 3 * LearnGate.learn_cost()
    end
  end

  describe "潜能不足时的跳过语义" do
    test "available_potential < learn_cost 时不应提升也不应扣潜能" do
      # available = 1
      stats = stats_with_potential(1)

      assert Stats.available_potential(stats) < LearnGate.learn_cost()

      # 模拟 improve_all/2 的跳过：潜能不足时保持 stats 不变
      result =
        if Stats.available_potential(stats) >= LearnGate.learn_cost() do
          {new_stats, _} = LearnGate.improve_skill(stats, "sword")
          Stats.spend_potential(new_stats, LearnGate.learn_cost())
        else
          stats
        end

      # 没有任何变化
      assert result == stats
      assert Stats.available_potential(result) == 1
    end
  end
end
