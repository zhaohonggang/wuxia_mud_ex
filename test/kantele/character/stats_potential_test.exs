defmodule Kantele.Character.StatsPotentialTest do
  @moduledoc """
  潜能上限与发放（`Stats.potential_limit/2`、`Stats.improve_potential/3`）。

  对齐 LPC `clone/user/user.c:499-531`（`query_potential_limit`）与
  `user.c:573-582`（`improve_potential`）：

      p = reborn ? 150000
        : ultrap ? 90000 + i
        : 乾坤无量 ? query_int()*200 + 50000 + i
        : query_int()*100 + 20000 + i
      i = 玄黄 2500 + 龙甲 2500 + 镇狱 5000
      limit = learned_points + p
      max = limit - query("potential")   # 减的是累计总潜能，不是可用潜能

  EX 旧实现 `learned_points + 100` 是 P0 临时简化，会把所有奖励截断到 100 点；
  本测试锁定修复后的 LPC 真值。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Stats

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
