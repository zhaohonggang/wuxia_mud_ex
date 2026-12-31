defmodule Kantele.World.RoomActions.PrayTest do
  @moduledoc """
  T7 死亡保护丹来源之二：文庙 / 武庙二楼 `pray` 祈福。

  覆盖：
  - 注册表：`beijing:wenmiao` / `city:wumiao2` 都挂 `do_pray`。
  - `Kantele.Character.Age`：LPC `update_age()`/`age_month()` 的年龄与月份换算。
  - `Kantele.World.ChineseNumber`：LPC `chinese_number()` 逐档。
  - 文庙：忙 → 拒绝；年龄不足 → 无效果 + busy 1..5；生日 → 潜能分档 +
    `skybook/guard/death +1` + `birthgift/<age>` 落位 + busy 3；重复生日 →
    贺卡 + 「你获得过N次生日祝福」；潜能封顶 123450。
  - 武庙二楼：忙 → 拒绝；当日已祝福 → 拒绝；平日 ×1；元旦 ×2；周末 ×2；
    清明（周末+节日）×4 叠加；潜能下限 5000 / 封顶 50000 与
    `improve_potential` 封顶发放；`state/jifen`/`state/pray` 计数；
    `skybook/guard/death` 按倍率置位。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.Age
  alias Kantele.Character.Combat
  alias Kantele.Character.DeathPenalty
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.ChineseNumber
  alias Kantele.World.GameTime.Calendar
  alias Kantele.World.RoomActionHandlers

  alias Kantele.World.RoomActions.Beijing.Wenmiao.Pray, as: Wenmiao
  alias Kantele.World.RoomActions.City.Wumiao2.Pray, as: Wumiao2

  # 参考时刻（UTC+8 中午；tm_wday: 0=周日 … 6=周六）
  @monday_20260615 1_781_496_000
  @saturday_20260103 1_767_412_800
  @sunday_20260104 1_767_499_200
  @new_year_20260101 1_767_240_000
  @qingming_20260405 1_775_361_600
  @dragonboat_20260619 1_781_798_400

  # ---------------------------------------------------------------------------
  # 注册表
  # ---------------------------------------------------------------------------

  describe "注册表" do
    test "文庙 / 武庙二楼都注册了 do_pray" do
      assert RoomActionHandlers.registered?("beijing:wenmiao", "do_pray")
      assert RoomActionHandlers.registered?("city:wumiao2", "do_pray")
    end

    test "解析到对应模块" do
      assert {:ok, {Wenmiao, :run}} = RoomActionHandlers.lookup("beijing:wenmiao", "do_pray")
      assert {:ok, {Wumiao2, :run}} = RoomActionHandlers.lookup("city:wumiao2", "do_pray")
    end
  end

  # ---------------------------------------------------------------------------
  # Age
  # ---------------------------------------------------------------------------

  describe "Kantele.Character.Age" do
    test "mud_age=0 → age 14、age_month 1（EX 当前恒态）" do
      c = character(env: %{mud_age: 0})
      assert Age.age(c) == 14
      assert Age.age_month(c) == 1
    end

    test "一年 = 2_628_000 秒 → age +1" do
      assert Age.age(character(env: %{mud_age: Age.seconds_per_year()})) == 15
      assert Age.age(character(env: %{mud_age: 2 * Age.seconds_per_year()})) == 16
    end

    test "age_modify 叠加" do
      assert Age.age(character(env: %{mud_age: Age.seconds_per_year(), age_modify: 3})) == 18
    end

    test "一月 = 219_000 秒 → age_month +1；13 归 1" do
      assert Age.age_month(character(env: %{mud_age: Age.seconds_per_month()})) == 2
      assert Age.age_month(character(env: %{mud_age: 11 * Age.seconds_per_month()})) == 12
      assert Age.age_month(character(env: %{mud_age: 12 * Age.seconds_per_month()})) == 1
      assert Age.age_month(character(env: %{mud_age: 30 * Age.seconds_per_month()})) == 1
    end

    test "env 缺省按 0 处理" do
      assert Age.mud_age(character(env: %{})) == 0
      assert Age.age_modify(character(env: %{})) == 0
    end
  end

  # ---------------------------------------------------------------------------
  # ChineseNumber
  # ---------------------------------------------------------------------------

  describe "Kantele.World.ChineseNumber" do
    test "0..20 基本档" do
      assert ChineseNumber.chinese(0) == "零"
      assert ChineseNumber.chinese(7) == "七"
      assert ChineseNumber.chinese(10) == "十"
      assert ChineseNumber.chinese(15) == "十五"
      assert ChineseNumber.chinese(20) == "二十"
    end

    test "百 / 千 / 万档与零位" do
      assert ChineseNumber.chinese(100) == "一百"
      assert ChineseNumber.chinese(105) == "一百零五"
      assert ChineseNumber.chinese(123) == "一百二十三"
      assert ChineseNumber.chinese(1000) == "一千"
      assert ChineseNumber.chinese(1234) == "一千二百三十四"
      assert ChineseNumber.chinese(10_005) == "一万零五"
      assert ChineseNumber.chinese(12_345) == "一万二千三百四十五"
      assert ChineseNumber.chinese(123_450) == "十二万三千四百五十"
    end
  end

  # ---------------------------------------------------------------------------
  # 文庙
  # ---------------------------------------------------------------------------

  describe "beijing:wenmiao" do
    test "忙碌 → 拒绝祈祷" do
      conn = Wenmiao.run(conn("beijing:wenmiao", busy: 2), params("beijing:wenmiao"))

      assert output_text(conn) =~ "你现在正忙着呢，没法静下心来祈祷。"
      assert published(conn) == []
    end

    test "年龄 14（mud_age=0）→ 祈祷无效果，busy 1..5" do
      conn = Wenmiao.run(conn("beijing:wenmiao"), params("beijing:wenmiao"))

      assert output_text(conn) =~ "你感觉自己的祈祷没有任何效果。"
      assert [vision] = published(conn)
      assert vision =~ "跪在神像前，恭恭敬敬的磕了三个响头"

      busy = applied(conn).meta.combat.busy
      assert busy in 1..5
    end

    test "生日（age 16、month 1、exp 100 万）→ 潜能 16*1500 + 保护 +1 + birthgift 落位 + busy 3" do
      character =
        character(
          room_id: "beijing:wenmiao",
          env: %{mud_age: 2 * Age.seconds_per_year()},
          combat_exp: 1_000_000
        )

      before = character.meta.stats.potential

      conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))
      applied = applied(conn)

      # combat_exp 默认 1000 → 走 1500 档
      assert applied.meta.stats.potential - before == 16 * 1500
      assert DeathPenalty.protection_count(applied) == 1
      assert applied.meta.env["birthgift/16"] == 1
      assert applied.meta.combat.busy == 3

      assert output_text(conn) =~ "生日快乐，你获得了二万四千点潜能祝福。"
      # 贺卡主体 + 结尾空行（LPC 第二处 tell_object 多一个 \n）
      assert output_text(conn) =~ "炎黄群侠传恭贺"
      assert String.ends_with?(output_text(conn), "┛\n\n")
    end

    test "实战经验分档：5 千万 → age*3000" do
      character =
        character(
          room_id: "beijing:wenmiao",
          env: %{mud_age: 2 * Age.seconds_per_year()},
          combat_exp: 50_000_000
        )

      before = character.meta.stats.potential
      conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))

      assert applied(conn).meta.stats.potential - before == 16 * 3000
    end

    test "实战经验分档：100 万 → age*1500；99 万 → age*1000" do
      for {exp, mult} <- [{1_000_000, 1500}, {999_999, 1000}] do
        character =
          character(
            room_id: "beijing:wenmiao",
            env: %{mud_age: 2 * Age.seconds_per_year()},
            combat_exp: exp
          )

        before = character.meta.stats.potential
        conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))

        assert applied(conn).meta.stats.potential - before == 16 * mult
      end
    end

    test "实战经验分档：1 千万 → age*2000；5 千万 → age*3000" do
      for {exp, mult} <- [{10_000_000, 2000}, {50_000_000, 3000}] do
        character =
          character(
            room_id: "beijing:wenmiao",
            env: %{mud_age: 2 * Age.seconds_per_year()},
            combat_exp: exp
          )

        before = character.meta.stats.potential
        conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))

        assert applied(conn).meta.stats.potential - before == 16 * mult
      end
    end

    test "潜能封顶 123450（age 42、5 千万档 → 126000 截断）" do
      character =
        character(
          room_id: "beijing:wenmiao",
          env: %{mud_age: 28 * Age.seconds_per_year()},
          combat_exp: 50_000_000
        )

      assert Age.age(character) == 42
      before = character.meta.stats.potential
      conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))

      assert applied(conn).meta.stats.potential - before == 123_450
      assert output_text(conn) =~ "十二万三千四百五十点潜能祝福"
    end

    test "重复生日 → 只展示贺卡 + 「你获得过一次生日祝福」，不再发潜能" do
      character =
        character(
          room_id: "beijing:wenmiao",
          env: %{"birthgift/16" => 1, mud_age: 2 * Age.seconds_per_year()}
        )

      before = character.meta.stats.potential
      conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))
      applied = applied(conn)

      assert applied.meta.stats.potential == before
      assert DeathPenalty.protection_count(applied) == 0
      assert applied.meta.combat.busy == 3
      assert output_text(conn) =~ "你获得过一次生日祝福"
      assert output_text(conn) =~ "炎黄群侠传恭贺"
      refute output_text(conn) =~ "点潜能祝福"
    end

    test "age 15（未过 15 岁）→ 无效果" do
      character = character(room_id: "beijing:wenmiao", env: %{mud_age: Age.seconds_per_year()})
      conn = Wenmiao.run(char_conn(character), params("beijing:wenmiao"))

      assert output_text(conn) =~ "你感觉自己的祈祷没有任何效果。"
    end

    test "LPC 怪现象：age > 15 时 age_month 恒为 1（生日判定等价只看年龄）" do
      for years <- [2, 3, 10, 28] do
        character =
          character(
            room_id: "beijing:wenmiao",
            env: %{mud_age: years * Age.seconds_per_year()}
          )

        assert Age.age(character) == 14 + years
        assert Age.age_month(character) == 1
      end
    end
  end

  # ---------------------------------------------------------------------------
  # 武庙二楼
  # ---------------------------------------------------------------------------

  describe "city:wumiao2" do
    test "忙碌 → 拒绝祈祷" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2", busy: 2),
          params("city:wumiao2", now: @monday_20260615)
        )

      assert output_text(conn) =~ "你现在正忙着呢，没法静下心来祈祷。"
      assert published(conn) == []
    end

    test "当日已祝福 → 提示明天再来，不改属性" do
      character =
        character(room_id: "city:wumiao2", env: %{"festival/2026/6" => 15})

      conn =
        Wumiao2.run(
          char_conn(character),
          params("city:wumiao2", now: @monday_20260615)
        )

      assert output_text(conn) =~ "但是你今天已经被祝福过了（请明天再来吧）。"
      assert DeathPenalty.protection_count(applied(conn)) == 0
    end

    test "平日（周一）→ 倍率 1：潜能 5000 + 积分 1 + 保护 1 + 记日" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @monday_20260615)
        )

      applied = applied(conn)

      # 未绑定手机提示（EX 恒走 LPC 的 else 分支）
      assert output_text(conn) =~ "你还没绑定手机号码"
      refute output_text(conn) =~ "奖励加倍"

      assert DeathPenalty.protection_count(applied) == 1
      assert applied.meta.jifen == 1
      assert applied.meta.env["state/pray"] == 1
      assert applied.meta.env["festival/2026/6"] == 15
      assert applied.meta.combat.busy == 3

      # 潜能：exp 1000 → exp/100=10 → 下限 5000 → improve_potential 按 LPC 上限发放
      assert applied.meta.stats.potential == 5_000
      # 两条广播：祈祷动作 + 结算文案
      assert [pray_vision, reward] = published(conn)
      assert pray_vision =~ "跪在神像前"
      assert reward =~ "获得了五千点潜能奖励和一点积分。"
    end

    test "元旦（周四）→ 节日加倍，倍率 2" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @new_year_20260101)
        )

      applied = applied(conn)

      assert output_text(conn) =~ "今天是元旦，奖励加倍^_^"
      assert DeathPenalty.protection_count(applied) == 2
      assert applied.meta.jifen == 2
      assert applied.meta.env["festival/2026/1"] == 1
      assert published(conn) |> Enum.any?(&(&1 =~ "二点积分"))
    end

    test "周六 → 周末加倍，倍率 2" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @saturday_20260103)
        )

      applied = applied(conn)

      assert output_text(conn) =~ "今天是周末，奖励加倍^_^"
      assert DeathPenalty.protection_count(applied) == 2
      assert applied.meta.jifen == 2
    end

    test "周日 → 周末加倍（tm_wday=0）" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @sunday_20260104)
        )

      assert output_text(conn) =~ "今天是周末，奖励加倍^_^"
      assert DeathPenalty.protection_count(applied(conn)) == 2
    end

    test "清明恰逢周日 → 周末 ×2 与节日 ×2 叠加，倍率 4" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @qingming_20260405)
        )

      applied = applied(conn)

      assert output_text(conn) =~ "今天是周末，奖励加倍^_^"
      assert output_text(conn) =~ "今天是清明节，奖励加倍^_^"
      assert DeathPenalty.protection_count(applied) == 4
      assert applied.meta.jifen == 4
      assert published(conn) |> Enum.any?(&(&1 =~ "四点积分"))
    end

    test "保护丹已 ≥ 倍率 → 不回退（只增不减）" do
      character =
        character(room_id: "city:wumiao2", env: %{"skybook/guard/death" => 9})

      conn =
        Wumiao2.run(
          char_conn(character),
          params("city:wumiao2", now: @monday_20260615)
        )

      assert DeathPenalty.protection_count(applied(conn)) == 9
    end

    test "农历换算接入：端午（2026-06-19 = 五月初五）加倍并提示" do
      conn =
        Wumiao2.run(
          conn("city:wumiao2"),
          params("city:wumiao2", now: @dragonboat_20260619)
        )

      assert output_text(conn) =~ "今天是端午节，奖励加倍^_^"
      assert applied(conn).meta.jifen == 2
      refute Enum.any?(applied(conn).inventory, &(&1.item_id == "naobaijin"))
    end

    test "农历节日 + 实战经验 ≥ 100000 → 发放脑白金（LPC new(GIFT)->move(me)）" do
      character = character(room_id: "city:wumiao2", combat_exp: 100_000)

      conn =
        Wumiao2.run(
          char_conn(character),
          params("city:wumiao2", now: @dragonboat_20260619)
        )

      assert output_text(conn) =~ "你得到节日礼物脑白金^_^"
      assert Enum.count(applied(conn).inventory, &(&1.item_id == "naobaijin")) == 1
    end

    test "非农历节日不误加倍；表按 LPC 原样保留九条" do
      assert Wumiao2.lunar_festival(%{year: 2026, month: 6, day: 15, weekday: 1}) == nil
      assert Wumiao2.lunar_festival(%{year: 2026, month: 6, day: 19, weekday: 5}) == "端午节"
      assert Wumiao2.lunar_festival(%{year: 2024, month: 2, day: 10, weekday: 6}) == "春节"
      # 超出 LPC 换算表范围时不误加倍（LPC 该情形为未定义行为）
      assert Wumiao2.lunar_festival(%{year: 2033, month: 1, day: 1, weekday: 0}) == nil
      assert length(Wumiao2.lunar_days()) == 9
      assert length(Wumiao2.solar_days()) == 4
    end
  end

  # ---------------------------------------------------------------------------
  # Calendar 真实墙钟
  # ---------------------------------------------------------------------------

  describe "Calendar.real_localtime/1" do
    test "按 UTC+8 取真实日历，weekday 用 tm_wday 语义" do
      assert %{year: 2026, month: 6, day: 15, weekday: 1} =
               Calendar.real_localtime(@monday_20260615)

      assert %{weekday: 6} = Calendar.real_localtime(@saturday_20260103)
      assert %{weekday: 0} = Calendar.real_localtime(@sunday_20260104)
    end

    test "与游戏钟不同：游戏 datetime 被换到游戏纪元" do
      assert Calendar.datetime(@monday_20260615).year != 2026
      assert Calendar.real_datetime(@monday_20260615).year == 2026
    end
  end

  # ---------------------------------------------------------------------------
  # helpers
  # ---------------------------------------------------------------------------

  defp params(room_id, opts \\ []),
    do: %{verb: "pray", trailing: "", room_id: room_id} |> Map.merge(Map.new(opts))

  defp conn(room_id, opts \\ []), do: char_conn(character(Keyword.put(opts, :room_id, room_id)))

  defp character(opts) do
    # 潜能置 0：让 improve_potential 有额度可发（LPC 上限 = int*100 + 20000 + learned）
    stats =
      Stats.new()
      |> Map.put(:combat_exp, Keyword.get(opts, :combat_exp, 1000))
      |> Map.put(:potential, Keyword.get(opts, :potential, 0))

    combat =
      case Keyword.get(opts, :busy, 0) do
        0 -> Combat.new()
        n -> Combat.start_busy(Combat.new(), n)
      end

    %Kalevala.Character{
      id: "pray-test-#{System.unique_integer([:positive])}",
      name: "祈祷测试者#{System.unique_integer([:positive])}",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "z:room"),
      attributes: %{},
      inventory: [],
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: stats,
        combat: combat,
        damage: %{},
        temp: %{},
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp char_conn(character) do
    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp applied(conn), do: conn.private.update_character || conn.character

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %{data: data} when is_binary(data) -> data
      other -> inspect(other)
    end)
    |> Enum.join()
  end

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end

