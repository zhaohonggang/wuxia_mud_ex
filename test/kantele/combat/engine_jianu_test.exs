defmodule Kantele.Combat.EngineJianuTest do
  @moduledoc """
  狂怒加伤（LPC `combatd.c:684-696`）的引擎级验证。

  回源：

      damage_bonus = me->query_str();
      if (my["jianu"])
      {
          damage_bonus += me->cost_craze(my["jianu"]);
          if (me->query_craze() > 1000 &&
              random(my["jianu"] + 200) > 200)
          {
              damage_info += random(2) ? A : B;
              me->cost_craze(200 + random(300));
              damage_bonus += my["jianu"] * 2;
          }
      }
  """

  use ExUnit.Case, async: true

  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter

  # rng 恒取最大：random(n) = n-1
  defp max_rng(), do: fn n -> n end
  # rng 恒取最小：random(n) = 0
  defp min_rng(), do: fn _n -> 1 end

  defp attacker(opts \\ []) do
    %Fighter{
      id: "attacker",
      name: "张三",
      pid: self(),
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      combat_exp: 0,
      skills: %{"sword" => 1, "dodge" => 1, "parry" => 1},
      mapped: %{},
      applies: Keyword.get(opts, :applies, %{damage: 22, armor: 0}),
      busy: 0,
      jiali: 0,
      neili: 0,
      attack_skill: "sword",
      weapon_name: "长剑",
      craze: Keyword.get(opts, :craze, 0),
      jianu: Keyword.get(opts, :jianu, 0)
    }
  end

  defp victim() do
    %Fighter{
      id: "victim",
      name: "野猪",
      pid: self(),
      str: 16,
      dex: 20,
      con: 20,
      int: 6,
      combat_exp: 0,
      skills: %{"dodge" => 1, "parry" => 1},
      mapped: %{},
      applies: %{armor: 2},
      busy: 0,
      neili: 0,
      attack_skill: "unarmed",
      weapon_name: nil
    }
  end

  describe "未设置 jianu（默认）" do
    test "不消耗 craze、不加伤（与基线完全一致）" do
      round = Engine.attack_round(attacker(), victim(), rng: max_rng())

      assert round.outcome == :hit
      assert round.attacker_craze_cost == 0
      # 既有基线：damage 35 / wounded 0（见 engine_test「最大随机值时命中」）
      assert round.damage == 35
    end
  end

  describe "设置了 jianu 但 craze 不足" do
    test "craze=0 时首段消耗为 0，不加伤、不暴怒" do
      round = Engine.attack_round(attacker(jianu: 50, craze: 0), victim(), rng: max_rng())

      assert round.attacker_craze_cost == 0
      assert round.damage == 35
    end

    test "craze=30 < jianu=50：只消耗 30，剩余 0 不暴怒" do
      round = Engine.attack_round(attacker(jianu: 50, craze: 30), victim(), rng: max_rng())

      # cost_craze(50) 在 craze=30 时返回 30（扣光）
      assert round.attacker_craze_cost == 30
      # base_bonus = 20 + 30 = 50 → damage = 22 + (50+49)/3 = 22 + 33 = 55
      assert round.damage == 55
    end
  end

  describe "首段消耗（damage_bonus += cost_craze(jianu)）" do
    test "craze=800 ≤ 1000：只走首段，不暴怒" do
      round = Engine.attack_round(attacker(jianu: 50, craze: 800), victim(), rng: max_rng())

      assert round.attacker_craze_cost == 50
      # base_bonus = 20 + 50 = 70 → damage = 22 + (70+69)/3 = 22 + 46 = 68
      assert round.damage == 68
    end
  end

  describe "暴怒段（剩余 craze > 1000 且 random(jianu+200) > 200）" do
    test "max_rng 必触发：文案 + 额外消耗 + damage_bonus += jianu*2" do
      round = Engine.attack_round(attacker(jianu: 50, craze: 2000), victim(), rng: max_rng())

      # 首段 50，剩余 1950 > 1000；random(250)=249 > 200 触发
      # 第二段 cost_craze(200 + random(300)) = 200 + 299 = 499（≤1950 不截断）
      assert round.attacker_craze_cost == 50 + 499

      # base_bonus = 20 + 50 + 100 = 170 → damage = 22 + (170+169)/3 = 22 + 113 = 135
      assert round.damage == 135

      text = IO.iodata_to_binary(round.segments)
      assert text =~ "杀气" or text =~ "毫不容情"
    end

    test "min_rng 不触发暴怒段（random(jianu+200)=0 不大于 200）" do
      round = Engine.attack_round(attacker(jianu: 50, craze: 2000), victim(), rng: min_rng())

      # 最小随机值下必定闪避，不进入伤害链
      assert round.outcome == :dodge
      assert round.attacker_craze_cost == 0
    end

    test "剩余 craze 恰好 1000 时不触发（LPC 严格大于）" do
      # jianu=50、craze=1050 → 首段后剩余 1000，不满足 > 1000
      round = Engine.attack_round(attacker(jianu: 50, craze: 1050), victim(), rng: max_rng())

      assert round.attacker_craze_cost == 50
      assert round.damage == 68
    end
  end

  describe "Round 字段" do
    test "attacker_craze_cost 与 attacker_craze 分列（cost 为正、improve 默认 0）" do
      round = Engine.attack_round(attacker(jianu: 50, craze: 800), victim(), rng: max_rng())

      assert round.attacker_craze_cost == 50
      assert round.attacker_craze == 0
    end
  end
end
