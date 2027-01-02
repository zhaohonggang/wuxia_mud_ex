defmodule Kantele.World.GameTime.LunarCalendarTest do
  @moduledoc """
  LPC `cmds/usr/time.c::CalConv()` / `to_lunar()` 表驱动换算的保真单测。

  - 表逐行对照（96 年，1936–2031）；
  - 已知节日/春节/闰月日期；
  - 错误码沿用 LPC `CalConv()`（1 年份 / 2 月份 / 3 日期）；
  - 双向 round-trip（含闰月、跨春节）。
  """

  use ExUnit.Case, async: true

  alias Kantele.World.GameTime.LunarCalendar, as: L

  describe "表与基础工具" do
    test "LunarCal 96 行、每行 17 项、首尾与 LPC 逐字一致" do
      rows = L.lunar_cal()
      assert length(rows) == 96
      assert Enum.all?(rows, &(&1 |> length() == 17))
      assert L.first_year() == 1936
      assert L.last_year() == 2031
      assert hd(rows) == [23, 3, 2, 17, 1, 0, 0, 1, 0, 0, 1, 1, 0, 1, 1, 1, 0]
      assert List.last(rows) == [22, 3, 2, 36, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0]
    end

    test "GetLeap 与 LPC 一致（400/100/4）" do
      assert L.leap_index(2000) == 1
      assert L.leap_index(1900) == 0
      assert L.leap_index(2024) == 1
      assert L.leap_index(2023) == 0
      assert L.leap_year?(2000)
      refute L.leap_year?(1900)
    end
  end

  describe "to_lunar/3 —— CalConv Source=0" do
    test "春节：2024-02-10 → 甲辰年正月初一" do
      assert {:ok, %{year: 2024, month: 1, day: 1, gan: 0, zhi: 4}} = L.to_lunar(2024, 2, 10)
    end

    test "跨春节回退：2024-02-09 → 2023 年十二月三十（除夕）" do
      assert {:ok, %{year: 2023, month: 12, day: 30}} = L.to_lunar(2024, 2, 9)
    end

    test "闰月以负数表示：2023-03-22 → 2023 闰二月初一" do
      assert {:ok, %{year: 2023, month: -2, day: 1}} = L.to_lunar(2023, 3, 22)
    end

    test "节日对照：2026-06-19 = 五月初五（端午）、2026-02-17 = 正月初一（春节）" do
      assert {:ok, %{year: 2026, month: 5, day: 5}} = L.to_lunar(2026, 6, 19)
      assert {:ok, %{year: 2026, month: 1, day: 1}} = L.to_lunar(2026, 2, 17)
    end

    test "接受元组与字符串（LPC time 的两种输入形式）" do
      expected = L.to_lunar(1999, 12, 31)
      assert L.to_lunar({1999, 12, 31}) == expected
      assert L.to_lunar("1999-12-31") == expected
      assert L.to_lunar("1999 12 31") == expected
      assert L.format(elem(expected, 1)) == "1999-11-24"
    end

    test "日干支（非年干支）按 LPC `lunar()` 取字" do
      assert {:ok, l} = L.to_lunar(2024, 2, 10)
      assert L.ganzhi(l) == {"甲", "辰"}
    end

    test "错误码沿用 LPC：年份 1 / 月份 2 / 日期 3" do
      assert L.to_lunar(1936, 6, 15) == {:error, 1}
      assert L.to_lunar(2032, 6, 15) == {:error, 1}
      assert L.to_lunar(2026, 0, 15) == {:error, 2}
      assert L.to_lunar(2026, 13, 15) == {:error, 2}
      assert L.to_lunar(2026, 2, 29) == {:error, 3}
      assert L.to_lunar("not a date") == {:error, 1}
    end
  end

  describe "to_solar/3 —— CalConv Source=1" do
    test "公历→农历→公历 round-trip（含闰月与跨年边界）" do
      dates = [
        {2024, 2, 10},
        {2024, 2, 9},
        {2025, 1, 29},
        {2023, 3, 22},
        {2026, 2, 17},
        {2026, 6, 19},
        {1999, 12, 31},
        {2030, 12, 31}
      ]

      for {year, month, day} = solar <- dates do
        {:ok, lunar} = L.to_lunar(year, month, day)

        assert {:ok, %{year: ^year, month: ^month, day: ^day}} =
                 L.to_solar(lunar.year, lunar.month, lunar.day),
               "round-trip failed for #{inspect(solar)} / #{inspect(lunar)}"
      end
    end

    test "全表抽样 round-trip（1937–2031，每 7 日）" do
      failures =
        for year <- 1937..2031,
            month <- 1..12,
            day <- Enum.take_every(1..28, 7),
            {:ok, lunar} <- [L.to_lunar(year, month, day)],
            {:ok, back} <- [L.to_solar(lunar.year, lunar.month, lunar.day)],
            {back.year, back.month, back.day} != {year, month, day} do
          {year, month, day, lunar, back}
        end

      assert failures == []
    end

    test "非法农历月/日按 LPC 报错" do
      # 2024 无闰月 → 负月非法
      assert L.to_solar(2024, -2, 1) == {:error, 2}
      assert L.to_solar(2024, 13, 1) == {:error, 2}
      assert match?({:ok, _}, L.to_solar(1936, 1, 1))
      assert L.to_solar(2031, 1, 1) == {:error, 1}
    end
  end
end
