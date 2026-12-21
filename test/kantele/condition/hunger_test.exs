defmodule Kantele.Condition.HungerTest do
  @moduledoc """
  `Kantele.Condition.Hunger` 条件 daemon（对应 LPC `kungfu/condition/hunger.c`）。

  覆盖 P9 T4 验收：
  - duration 4/7 发出饥饿/口渴警告（food-only / water-only / both）
  - duration >= 13 触发 unconcious；巫师 / age < 16 自动设满 food/water 并归零 duration
  - food > 0 且 water > 0 时 daemon 不自行发作（条件由外部 CombatEvent.regen/2 移除）
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.ConditionRegistry
  alias Kantele.Condition.Hunger

  @msg_wizard_full "你眼看快要饿死了，好在你是巫师，变！变！变！你三口两口把变出来的不知道什么东西给吞下肚，感觉好多了。\n"
  @msg_child_full "你眼看就要不行了，突然天下掉下馅饼牛奶，你一阵狂吃滥喝，感觉总算是好多了。\n"

  # 状态形状：conditions / cond_applyer / attributes（与 ConditionEvent 约定一致）
  defp state(duration, attrs \\ %{}) do
    base_attrs = %{
      food: 0,
      water: 0,
      wizardp: false,
      age: 25
    }

    %{
      conditions: %{"hunger" => %{"duration" => duration}},
      cond_applyer: nil,
      attributes: Map.merge(base_attrs, attrs)
    }
  end

  describe "daemon/1" do
    test "hunger 返回 {:ok, Hunger}，未知条件返回 :error" do
      assert {:ok, Hunger} = Hunger.daemon("hunger")
      assert :error = Hunger.daemon("no_such_condition")
      assert {:ok, Hunger} = ConditionRegistry.daemon("hunger")
    end

    test "hunger 在注册表 all/0 中" do
      assert "hunger" in ConditionRegistry.all()
    end
  end

  describe "update_condition/1：永续，duration 递增，不自行到期" do
    test "每跳 +1" do
      assert {:continue, %{"duration" => 2}} = Hunger.update_condition(%{"duration" => 1})
      assert {:continue, %{"duration" => 11}} = Hunger.update_condition(%{"duration" => 10})
    end

    test "缺失 duration 按 0 处理，递增后为 1" do
      assert {:continue, %{"duration" => 1}} = Hunger.update_condition(%{})
    end
  end

  describe "do_effect/3：duration 4 轻度警告" do
    test "food<=0 且 water<=0：both 饥渴文案" do
      {:ok, s} = Hunger.do_effect(state(4), "hunger", nil)

      assert {:tell, "你饿得头晕眼花，渴得喉咙冒烟，看来要赶快找点吃喝的东西了。\n"} in s.condition_messages
      refute Map.get(s, :condition_unconcious)
      # 轻度不归零，生命周期由外部维护
      assert s.conditions["hunger"]["duration"] == 4
    end

    test "仅 food<=0：饥饿文案" do
      {:ok, s} = Hunger.do_effect(state(4, %{water: 50}), "hunger", nil)

      assert {:tell, "你饿得头晕眼花，看来要赶快找点吃的了。\n"} in s.condition_messages
      refute Map.get(s, :condition_unconcious)
    end

    test "仅 water<=0：口渴文案" do
      {:ok, s} = Hunger.do_effect(state(4, %{food: 50}), "hunger", nil)

      assert {:tell, "你渴得喉咙冒烟，看来要赶快喝点什么了。\n"} in s.condition_messages
      refute Map.get(s, :condition_unconcious)
    end
  end

  describe "do_effect/3：duration 7 重度警告" do
    test "both<=0：又饥又渴，快死了" do
      {:ok, s} = Hunger.do_effect(state(7), "hunger", nil)

      assert {:tell, "你又饥又渴，觉得自己快要死了。\n"} in s.condition_messages
      refute Map.get(s, :condition_unconcious)
    end

    test "仅 food<=0：饿得快死了" do
      {:ok, s} = Hunger.do_effect(state(7, %{water: 50}), "hunger", nil)

      assert {:tell, "你饿得快死了。\n"} in s.condition_messages
    end

    test "仅 water<=0：渴得要虚脱了" do
      {:ok, s} = Hunger.do_effect(state(7, %{food: 50}), "hunger", nil)

      assert {:tell, "你渴得要虚脱了。\n"} in s.condition_messages
    end
  end

  describe "do_effect/3：duration >= 13 昏厥分支" do
    test "非巫师/成年：condition_unconcious = true，duration 归零" do
      {:ok, s} = Hunger.do_effect(state(13, %{age: 25}), "hunger", nil)

      assert {:tell, "你又饥又渴，终于晕了过去。\n"} in s.condition_messages
      assert Map.get(s, :condition_unconcious) == true
      assert s.conditions["hunger"]["duration"] == 0
    end

    test "饥饿 only，duration 13：饿得晕了过去" do
      {:ok, s} = Hunger.do_effect(state(13, %{water: 50, age: 25}), "hunger", nil)

      assert {:tell, "你饿得晕了过去。\n"} in s.condition_messages
      assert Map.get(s, :condition_unconcious) == true
    end

    test "口渴 only，duration 13：渴得晕了过去" do
      {:ok, s} = Hunger.do_effect(state(13, %{food: 50, age: 25}), "hunger", nil)

      assert {:tell, "你渴得晕了过去。\n"} in s.condition_messages
      assert Map.get(s, :condition_unconcious) == true
    end

    test "duration > 13（如 20）同样昏厥" do
      {:ok, s} = Hunger.do_effect(state(20, %{age: 25}), "hunger", nil)

      assert Map.get(s, :condition_unconcious) == true
      assert s.conditions["hunger"]["duration"] == 0
    end
  end

  describe "do_effect/3：巫师 / age<16 自动进食饮水（不昏厥）" do
    test "巫师：food/water 设满，duration 归零，无 unconcious" do
      {:ok, s} =
        Hunger.do_effect(state(13, %{wizardp: true, food: 0, water: 0, age: 25}), "hunger", nil)

      assert s.attributes.food == 200
      assert s.attributes.water == 200
      assert s.conditions["hunger"]["duration"] == 0
      refute Map.get(s, :condition_unconcious)
      assert {:tell, @msg_wizard_full} in s.condition_messages
    end

    test "age < 16：food/water 设满，duration 归零，无 unconcious" do
      {:ok, s} =
        Hunger.do_effect(state(13, %{wizardp: false, food: 0, water: 0, age: 15}), "hunger", nil)

      assert s.attributes.food == 200
      assert s.attributes.water == 200
      assert s.conditions["hunger"]["duration"] == 0
      refute Map.get(s, :condition_unconcious)
      assert {:tell, @msg_child_full} in s.condition_messages
    end
  end

  describe "do_effect/3：food>0 且 water>0 时不发作（daemon 不自行过期）" do
    test "食水均正常：{:ok, state}，无消息，不昏厥" do
      {:ok, s} = Hunger.do_effect(state(4, %{food: 100, water: 100}), "hunger", nil)

      refute Map.get(s, :condition_messages)
      refute Map.get(s, :condition_unconcious)
      assert s.conditions["hunger"]["duration"] == 4
    end

    test "food>0 water=0：仍按口渴分档发作（不按 both 走）" do
      {:ok, s} = Hunger.do_effect(state(4, %{food: 100, water: 0}), "hunger", nil)

      assert {:tell, "你渴得喉咙冒烟，看来要赶快喝点什么了。\n"} in s.condition_messages
    end
  end
end
