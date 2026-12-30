defmodule Kantele.Character.StatsTest do
  @moduledoc """
  `Kantele.Character.Stats` 纯逻辑测试：派生属性查询、有效技能等级、潜能上限与发放。

  合并自：
  - test/kantele/character/stats_attribute_test.exs (派生属性查询)
  - test/kantele/character/stats_effective_test.exs (有效技能等级)
  - test/kantele/character/stats_potential_test.exs (潜能上限与发放)

  对齐 LPC attribute.c / query_skill / query_potential_limit / improve_potential。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kalevala.Character

  # =========================================================
  # 派生属性查询（迁入自 stats_attribute_test.exs）
  # =========================================================

  describe "派生属性查询 (LPC attribute.c 移植)" do

    test "query_str: base + tattoo + reborn + skill/10 + temp" do
      stats = %Stats{
        str: 20,
        skills: %{"unarmed" => 60, "dodge" => 30},
        tattoo: %{str: 5},
        reborn: %{str: 10}
      }

      # base(20) + tattoo(5) + reborn(10) + unarmed/10(6) + temp(0) = 41
      assert Stats.query_str(stats) == 41
    end

    test "query_str with temp applies" do
      stats = %Stats{
        str: 20,
        skills: %{"unarmed" => 60},
        tattoo: %{str: 0},
        reborn: %{str: 0}
      }

      temp_applies = %{str: 8}
      # base(20) + tattoo(0) + reborn(0) + unarmed/10(6) + temp(8) = 34
      assert Stats.query_str(stats, temp_applies) == 34
    end

    test "query_str picks max melee skill" do
      stats = %Stats{
        str: 20,
        skills: %{"unarmed" => 30, "cuff" => 50, "strike" => 10},
        tattoo: %{str: 0},
        reborn: %{str: 0}
      }

      # max(cuff=50, unarmed=30, strike=10) = 50, 50/10 = 5
      # base(20) + 0 + 0 + 5 = 25
      assert Stats.query_str(stats) == 25
    end

    test "query_int: base + tattoo + reborn + literate/10 + temp" do
      stats = %Stats{
        int: 25,
        skills: %{"literate" => 80},
        tattoo: %{int: 3},
        reborn: %{int: 5}
      }

      # base(25) + tattoo(3) + reborn(5) + literate/10(8) = 41
      assert Stats.query_int(stats) == 41
    end

    test "query_con: base + tattoo + reborn + force/10 + temp" do
      stats = %Stats{
        con: 22,
        skills: %{"force" => 50},
        tattoo: %{con: 2},
        reborn: %{con: 0}
      }

      # base(22) + tattoo(2) + reborn(0) + force/10(5) = 29
      assert Stats.query_con(stats) == 29
    end

    test "query_dex: base + tattoo + reborn + dodge/10 + temp" do
      stats = %Stats{
        dex: 18,
        skills: %{"dodge" => 70},
        tattoo: %{dex: 4},
        reborn: %{dex: 8}
      }

      # base(18) + tattoo(4) + reborn(8) + dodge/10(7) = 37
      assert Stats.query_dex(stats) == 37
    end

    test "query_per: base + tattoo + temp - age_penalty" do
      stats = %Stats{
        tattoo: %{per: 2},
        reborn: %{}
      }

      # base(20 default) + tattoo(2) + temp(0) - age_penalty(0, age=30) = 22
      assert Stats.query_per(stats, %{}, 30) == 22
    end

    test "query_per with age penalty" do
      stats = %Stats{
        tattoo: %{per: 0},
        reborn: %{}
      }

      # base(20) + 0 - age_penalty(2, age=35) = 18
      assert Stats.query_per(stats, %{}, 35) == 18
    end

    test "query_per with high age penalty" do
      stats = %Stats{
        tattoo: %{per: 0},
        reborn: %{}
      }

      # base(20) + 0 - 6 (age > 70) = 14
      assert Stats.query_per(stats, %{}, 75) == 14
    end

    test "query_level: pow(combat_exp * 10, 1/3) + 1" do
      stats = %Stats{combat_exp: 1000}

      # pow(10000, 1/3) ≈ 21.5, floor = 21, + 1 = 22
      assert Stats.query_level(stats) == 22
    end

    test "query_level with zero exp" do
      stats = %Stats{combat_exp: 0}

      # pow(0, 1/3) = 0, floor = 0, + 1 = 1
      assert Stats.query_level(stats) == 1
    end
  end

  # =========================================================
  # 有效技能等级（迁入自 stats_effective_test.exs）
  # =========================================================

  defp stats_effective(skills, mapped \\ %{}) do
    struct(Stats.new(), skills: skills, mapped: mapped)
  end

  describe "Stats.effective/3（LPC query_skill 语义）" do

    test "未映射：基本技能折半" do
      s = stats_effective(%{"sword" => 60})
      assert Stats.effective(s, "sword") == 30
    end

    test "已映射：基本折半 + 特技全值" do
      s = stats_effective(%{"sword" => 60, "liuxin-jian" => 15}, %{"sword" => "liuxin-jian"})
      assert Stats.effective(s, "sword") == 45
    end

    test "未习得技能为 0" do
      assert Stats.effective(stats_effective(%{}), "sword") == 0
    end

    test "apply 加成叠加在折半结果之上（LPC apply/<skill>）" do
      s = stats_effective(%{"sword" => 60, "liuxin-jian" => 15}, %{"sword" => "liuxin-jian"})
      assert Stats.effective(s, "sword", %{sword: 5}) == 50
    end

    test "applies 支持字符串键（从 JSON 恢复的 prop）" do
      s = stats_effective(%{"sword" => 60})
      assert Stats.effective(s, "sword", %{"sword" => 5}) == 35
    end

    test "applies 缺该键时为 0" do
      s = stats_effective(%{"sword" => 60})
      assert Stats.effective(s, "sword", %{parry: 9}) == 30
    end

    test "applies 传 nil 也安全" do
      s = stats_effective(%{"sword" => 60})
      assert Stats.effective(s, "sword", nil) == 30
    end
  end

  describe "Combat.skill_applies/1" do

    test "角色无 combat 状态 → 空表（不抛错）" do
      character = %Character{id: "p1", name: "张三", meta: %PlayerMeta{}}
      assert Combat.skill_applies(character) == %{}
      assert Combat.skill_applies(nil) == %{}
    end

    test "combat.temp 的 apply 键被带出" do
      combat = Combat.new() |> Combat.apply_temp(%{sword: 7, parry: 3})
      character = %Character{id: "p1", name: "张三", meta: %PlayerMeta{combat: combat}}

      applies = Combat.skill_applies(character)
      assert applies.sword == 7
      assert applies.parry == 3
    end

    test "装备 prop（护腕 armor_prop）计入 applies，从而抬高有效等级" do
      # 护腕 armor_prop: sword => apply_armor()/6+1，简化为 prop %{sword: 4}
      combat = %Combat{Combat.new() | equipped: %{wrists: %{name: "护腕", prop: %{sword: 4}}}}
      character = %Character{id: "p1", name: "张三", meta: %PlayerMeta{combat: combat}}

      s = stats_effective(%{"sword" => 60, "liuxin-jian" => 15}, %{"sword" => "liuxin-jian"})
      assert Stats.effective(s, "sword", Combat.skill_applies(character)) == 49
    end

    test "vitals 存在也不影响 applies" do
      combat = Combat.new() |> Combat.apply_temp(%{whip: 2})
      meta = %PlayerMeta{vitals: %Vitals{qi: 100}, combat: combat}
      character = %Character{id: "p1", name: "张三", meta: meta}
      assert Combat.skill_applies(character).whip == 2
    end
  end

  # =========================================================
  # 潜能上限与发放（迁入自 stats_potential_test.exs）
  # =========================================================

  test "potential 返回可用潜能（总潜力 - 已学点数）" do
    stats = Stats.new()

    assert Stats.potential(stats) == Stats.available_potential(stats)
    assert Stats.potential(stats) == 100
  end

  test "add_potential 发放潜能（正数记入总潜力）" do
    stats = Stats.new() |> Stats.add_potential(50)

    assert stats.potential == 150
    assert Stats.potential(stats) == 150
  end

  test "add_potential 消耗潜能（负数记入已学点数）" do
    stats = Stats.new() |> Stats.add_potential(-30)

    assert stats.learned_points == 30
    assert Stats.potential(stats) == 70

    drained = Stats.new() |> Stats.add_potential(-999)
    assert Stats.potential(drained) == 0
  end

  describe "potential_limit/2 —— LPC query_potential_limit()" do

    test "普通角色 = learned_points + int*100 + 20000" do
      stats = Stats.new()
      # int=20，literate 缺省 0 → query_int()=20
      assert Stats.query_int(stats) == 20
      assert Stats.potential_limit(stats) == 20_000 + 20 * 100

      stats = Stats.spend_potential(stats, 10)
      assert Stats.potential_limit(stats) == 10 + 20_000 + 20 * 100
    end

    test "query_int 含纹身 / 转世 / literate/10 加成" do
      stats =
        Stats.new()
        |> Map.put(:tattoo, %{str: 0, int: 5, con: 0, dex: 0, per: 0})
        |> Map.put(:reborn, %{str: 0, int: 3, con: 0, dex: 0})
        |> Map.put(:skills, Map.put(Stats.new().skills, "literate", 50))

      assert Stats.query_int(stats) == 20 + 5 + 3 + 5
      assert Stats.potential_limit(stats) == 20_000 + 33 * 100
    end

    test "转世角色 = learned_points + 150000（不吃丹药加成）" do
      stats = Stats.new()

      assert Stats.potential_limit(stats, reborn?: true) == 150_000
      assert Stats.potential_limit(stats, %{reborn?: true, zhenyu?: true}) == 150_000
    end

    test "大宗师 = learned_points + 90000 + 丹药加成" do
      stats = Stats.new()

      assert Stats.potential_limit(stats, ultrap?: true) == 90_000
      assert Stats.potential_limit(stats, %{ultrap?: true, xuanhuang?: true}) == 92_500
    end

    test "乾坤无量 = learned_points + int*200 + 50000 + 丹药加成" do
      stats = Stats.new()

      assert Stats.potential_limit(stats, special_potential?: true) == 50_000 + 20 * 200
      assert Stats.potential_limit(stats, %{special_potential?: true, longjia?: true}) ==
               52_500 + 20 * 200
    end

    test "三种丹药叠加 +10000" do
      stats = Stats.new()

      assert Stats.potential_limit(stats, %{xuanhuang?: true, longjia?: true, zhenyu?: true}) ==
               20_000 + 20 * 100 + 2_500 + 2_500 + 5_000
    end

    test "优先级：reborn > ultrap > 乾坤无量" do
      stats = Stats.new()
      ctx = %{reborn?: true, ultrap?: true, special_potential?: true}

      assert Stats.potential_limit(stats, ctx) == 150_000
      assert Stats.potential_limit(stats, %{ultrap?: true, special_potential?: true}) == 90_000
    end

    test "可直接传角色 struct，从 meta.env / attributes 自动取标记" do
      character = %Kalevala.Character{
        meta: %Kantele.Character.PlayerMeta{
          stats: Stats.new(),
          env: %{
            "opinion/ultra" => true,
            "skybook/item/xuanhuang" => 1,
            reborn: %{count: 0, point: 0}
          }
        },
        attributes: %{}
      }

      assert Stats.potential_limit(character.meta.stats, character) == 90_000 + 2_500
    end

    test "角色 env[:reborn].count >= 1 → 转世上限" do
      character = %Kalevala.Character{
        meta: %Kantele.Character.PlayerMeta{
          stats: Stats.new(),
          env: %{reborn: %{count: 2, point: 2}}
        },
        attributes: %{}
      }

      assert Stats.potential_limit(character.meta.stats, character) == 150_000
    end

    test "attributes.special_skills.potential → 乾坤无量上限" do
      character = %Kalevala.Character{
        meta: %Kantele.Character.PlayerMeta{stats: Stats.new(), env: %{}},
        attributes: %{"special_skills" => %{"potential" => true}}
      }

      assert Stats.potential_limit(character.meta.stats, character) == 50_000 + 20 * 200
    end
  end

  describe "improve_potential/3 —— LPC improve_potential()" do

    test "达到上限时不再发放（room = limit - 累计总潜能 = 0）" do
      stats = Stats.new() |> Map.put(:potential, 20_000 + 20 * 100)

      assert Stats.potential(Stats.improve_potential(stats, 20)) == 20_000 + 20 * 100
    end

    test "消耗后腾出空间，按请求发放" do
      spent = Stats.new() |> Stats.add_potential(-40) |> Stats.improve_potential(20)
      assert Stats.potential(spent) == 80
    end

    test "请求超过额度 → 只发到上限" do
      stats = Stats.new() |> Stats.add_potential(-40)

      # p = 20*100 + 20000 = 22000；limit = 40+22000 = 22040
      # room = 22040 - 100 = 21940，请求 99999 → 只发 21940
      after_grant = Stats.improve_potential(stats, 99_999)
      assert after_grant.potential == 100 + 21_940
      assert Stats.potential(after_grant) == 22_000
    end

    test "转世角色可一次性领满 150000 上限" do
      stats = Stats.new()
      after_grant = Stats.improve_potential(stats, 200_000, reborn?: true)

      assert after_grant.potential == 150_000
      assert Stats.potential(after_grant) == 150_000
    end

    test "零请求 / 负请求不发放" do
      stats = Stats.new()
      assert Stats.improve_potential(stats, 0) == stats
    end
  end
end
