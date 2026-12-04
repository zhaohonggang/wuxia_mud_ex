defmodule Kantele.Combat.SkillsB3PriorityBatch2Test do
  use ExUnit.Case, async: true

  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Skills.{Dodge, Parry, Taoism, Unarmed}

  @dodge_msgs [
    "但是和$p$l偏了几寸。\n",
    "但是被$p机灵地躲开了。\n",
    "但是$n身子一侧，闪了开去。\n",
    "但是被$p及时避开。\n",
    "但是$n已有准备，不慌不忙的躲开。\n"
  ]

  @parry_msgs [
    "只听见「锵」一声，被$p格开了。\n",
    "结果「当」地一声被$p挡开了。\n",
    "但是被$n用手中兵刃架开。\n",
    "但是$n身子一侧，用手中兵刃格开。\n"
  ]

  @unarmed_parry_msgs [
    "但是被$p格开了。\n",
    "结果被$p挡开了。\n"
  ]

  defp seq_rng(values) do
    {:ok, agent} = Agent.start_link(fn -> values end)

    fn n ->
      Agent.get_and_update(agent, fn
        [v | rest] -> {min(v, n), rest}
        [] -> {n, []}
      end)
    end
  end

  defp attacker() do
    %Fighter{
      Fighter.new()
      | id: "b3-2-attacker",
        name: "甲",
        str: 20,
        skills: %{"sword" => 1},
        attack_skill: "sword",
        weapon_name: "长剑"
    }
  end

  defp victim(opts \\ []) do
    weapon = Keyword.get(opts, :weapon, nil)

    %Fighter{
      Fighter.new()
      | id: "b3-2-victim",
        name: "乙",
        dex: 20,
        skills: %{"dodge" => 1, "parry" => 1},
        weapon_name: weapon
    }
  end

  describe "B3 批次 2：基础战斗文案" do
    test "dodge.c / parry.c 的五段与两套文案逐字迁移" do
      assert Dodge.query_dodge_msg("头部") in @dodge_msgs
      assert Parry.query_parry_msg(true) in @parry_msgs
      assert Parry.query_parry_msg(false) in @unarmed_parry_msgs
    end

    test "引擎在未映射特技时使用基础 dodge 文案" do
      round = Engine.attack_round(attacker(), victim(), rng: fn _n -> 1 end)

      assert round.outcome == :dodge
      assert Enum.any?(round.segments, &(&1 in @dodge_msgs))
    end

    test "引擎在未映射特技时使用基础 parry 文案，并按防守方是否持械分表" do
      # 第一掷 limb、第二掷不闪、第三掷必招架。
      bare = Engine.attack_round(attacker(), victim(weapon: nil), rng: seq_rng([1, 2, 1]))
      armed = Engine.attack_round(attacker(), victim(weapon: "木剑"), rng: seq_rng([1, 2, 1]))

      assert bare.outcome == :parry
      assert armed.outcome == :parry
      assert Enum.any?(bare.segments, &(&1 in @unarmed_parry_msgs))
      assert Enum.any?(armed.segments, &(&1 in @parry_msgs))
    end
  end

  describe "B3 批次 2：基本技能钩子清理" do
    test "taoism 的 practice_skill 只拒绝练习" do
      assert Taoism.practice_cost() == nil
      assert Taoism.practice_check(%{}) == {:error, "天师正道只能靠学习来提高。\n"}
    end

    test "unarmed 的空 skill_improved 沿用默认无副作用实现" do
      stats = %{skills: %{"unarmed" => 10}}
      assert Unarmed.skill_improved(stats) == stats
    end

    test "六项基本技能已无 TODO(migrate) 占位" do
      paths = [
        "lib/kantele/combat/skills/dodge.ex",
        "lib/kantele/combat/skills/parry.ex",
        "lib/kantele/combat/skills/unarmed.ex",
        "lib/kantele/combat/skills/sword.ex",
        "lib/kantele/combat/skills/claw.ex",
        "lib/kantele/combat/skills/taoism.ex"
      ]

      for path <- paths do
        refute File.read!(path) =~ "TODO(migrate)", "#{path} 不应残留 TODO(migrate)"
      end
    end
  end
end
