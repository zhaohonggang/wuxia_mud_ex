defmodule Kantele.Combat.AttackPlanTest do
  use ExUnit.Case, async: true

  alias Kantele.Combat.AttackPlan
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Skills
  alias Kantele.Combat.Skills.TaijiQuan

  defp rng(n), do: min(n, 9)

  defp fighter(attrs \\ []) do
    Enum.reduce(attrs, Fighter.new(), fn {key, value}, acc -> Map.put(acc, key, value) end)
  end

  describe "attack_types/1（LPC reset_action / fight 的 askill 选择）" do
    test "持械时武器 skill_type 优先" do
      f = fighter(weapon_skill_type: "blade", weapon_name: "单刀", prepared: %{"cuff" => "x"})
      assert AttackPlan.attack_types(f) == {"blade", "blade"}
    end

    test "pin 归一为 sword" do
      assert AttackPlan.attack_types(fighter(weapon_skill_type: "pin")) == {"sword", "sword"}
    end

    test "空手且无组合为 unarmed" do
      assert AttackPlan.attack_types(fighter()) == {"unarmed", "unarmed"}
    end

    test "空手单组合：首击次击同一 usage" do
      f = fighter(prepared: %{"strike" => "chongtian-zhang"})
      assert AttackPlan.attack_types(f) == {"strike", "strike"}
    end

    test "空手双组合：action_flag 决定两只手" do
      prepared = %{"cuff" => "taiji-quan", "strike" => "wudang-zhang"}
      assert AttackPlan.attack_types(fighter(prepared: prepared)) == {"cuff", "strike"}

      assert AttackPlan.attack_types(fighter(prepared: prepared, action_flag: 1)) ==
               {"strike", "cuff"}
    end

    test "D4 预备绝招键不参与组合判定" do
      f = fighter(prepared: %{"sword" => "huashan-jian/jie", "cuff" => "taiji-quan"})
      assert AttackPlan.combination(f.prepared) == %{"cuff" => "taiji-quan"}
      assert AttackPlan.attack_types(f) == {"cuff", "cuff"}
    end
  end

  describe "double_attack?/2" do
    test "LPC 默认技能为 false" do
      assert Skills.get("liumai-shenjian").double_attack() == true
      assert TaijiQuan.double_attack() == false
    end

    test "无映射技能时不掷 random(dex)，也不因双组合放行" do
      f = fighter(dex: 100, mapped: %{}, prepared: %{"cuff" => "x", "strike" => "y"})
      refute AttackPlan.double_attack?(f, &rng/1)
    end

    test "random(dex) < 8 时不触发" do
      f = fighter(dex: 8, mapped: %{"unarmed" => "liumai-shenjian"}, action_flag: 0)
      # &rng/1.(8) = 8 → lpc_random = 7 < 8
      refute AttackPlan.double_attack?(f, &rng/1)
    end

    test "技能 double_attack() 为真时触发" do
      f = fighter(dex: 100, mapped: %{"unarmed" => "liumai-shenjian"})
      assert AttackPlan.double_attack?(f, &rng/1)
    end

    test "空手双组合即使技能本身为 false 也触发" do
      f =
        fighter(
          dex: 100,
          mapped: %{"cuff" => "taiji-quan"},
          prepared: %{"cuff" => "taiji-quan", "strike" => "wudang-zhang"}
        )

      assert AttackPlan.double_attack?(f, &rng/1)
    end

    test "持械时双组合不成立，只看技能钩子" do
      f =
        fighter(
          dex: 100,
          weapon_skill_type: "cuff",
          weapon_name: "铁拳套",
          mapped: %{"cuff" => "taiji-quan"},
          prepared: %{"cuff" => "taiji-quan", "strike" => "wudang-zhang"}
        )

      refute AttackPlan.double_attack?(f, &rng/1)
    end
  end

  describe "decide/3（combatd.c#fight 三分支）" do
    test "防守方忙或死亡：TYPE_QUICK 强攻" do
      f = fighter(str: 10)
      assert %{attack: true, quick: true} = AttackPlan.decide(f, %{str: 200, busy: 1}, &rng/1)
      assert %{attack: true, quick: true} = AttackPlan.decide(f, %{str: 200, dead: true}, &rng/1)
    end

    test "力量对抗胜出：TYPE_REGULAR" do
      f = fighter(str: 30)
      plan = AttackPlan.decide(f, %{str: 20, busy: 0}, &rng/1)
      assert plan.attack
      refute plan.quick
      assert plan.guard_msg == nil
    end

    test "力量对抗失败且未守卫：广播守卫文案" do
      f = fighter(str: 5, temp: %{})
      plan = AttackPlan.decide(f, %{str: 100, busy: 0}, &rng/1)
      refute plan.attack
      assert plan.guard_msg == "$N慢慢地移动著脚步，伺机出手。\n"
    end

    test "已在守卫且不攻击：不再重复广播" do
      f = fighter(str: 5, temp: %{"guarding" => 1})
      plan = AttackPlan.decide(f, %{str: 100, busy: 0}, &rng/1)
      refute plan.attack
      assert plan.guard_msg == nil
    end

    test "双招标志在强攻分支也保留" do
      f =
        fighter(
          str: 30,
          dex: 100,
          mapped: %{"unarmed" => "liumai-shenjian"}
        )

      plan = AttackPlan.decide(f, %{str: 20, busy: 0}, &rng/1)
      assert plan.attack
      assert plan.double_attack
    end
  end

  test "fighter_for/3 把 usage 与出招位写进第二击快照" do
    f = fighter()
    first = AttackPlan.fighter_for(f, {"cuff", "strike"}, 0)
    second = AttackPlan.fighter_for(f, {"cuff", "strike"}, 1)

    assert {first.attack_skill, first.action_flag} == {"cuff", 0}
    assert {second.attack_skill, second.action_flag} == {"strike", 1}
  end
end
