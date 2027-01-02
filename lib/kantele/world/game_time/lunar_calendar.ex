defmodule Kantele.World.GameTime.LunarCalendar do
  @moduledoc """
  农历换算（LPC `cmds/usr/time.c` 的 `LunarCal` / `SolarDays` / `CalConv()` / `to_lunar()`）。
  
  表逐字提取自 LPC 源码：96 行 × 17 整数，覆盖公历年 `@first_year..@last_year`
  （1936–2031）。每行前四项为 `[春节前天数, 闰月号(0 无闰), 星期偏移, 干支偏移]`，
  后 13 项为农历月长减 29（0 → 29 天，1 → 30 天）。
  
  ## 口径
  
  - `to_lunar/3` 对应 LPC `CalConv()` Source=0，年份限制 1937–2031（与 LPC
    `to_lunar()` 一致）；负数月份表示闰月，如 `-2` = 闰二月。
  - `to_solar/3` 对应 Source=1，年份限制 1936–2030。
  - 错误码沿用 LPC：`1` 年份越界、`2` 月/闰月非法、`3` 日期越界。
  - `weekday` 为 LPC 表推算值（非 C `tm_wday`）；`gan` / `zhi` 为 LPC `lunar()`
    打印的**日干支**下标（不是年干支），可用 `ganzhi/1` 取汉字。
  
  ## 已知边界
  
  LPC `CalConv()` 在 `SolarYear == 1936` 且日期早于春节时会越界访问
  `LunarCal[-1]`（未定义行为）；EX 的公开入口按 `to_lunar()` 的年范围挡住。
  `to_solar/3` 若算出 2032 年（LPC 同样越界）返回 `{:error, 1}`。
  """

  @first_year 1936
  @last_year 2031

  @solar_cal [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
  @solar_days %{
    0 => [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334, 365, 396],
    1 => [0, 31, 60, 91, 121, 152, 182, 213, 244, 274, 305, 335, 366, 397]
  }
  @gan ~w(甲 乙 丙 丁 戊 己 庚 辛 壬 癸)
  @zhi ~w(子 丑 寅 卯 辰 巳 午 未 申 酉 戌 亥)

  # LPC `nosave mixed LunarCal = ({ ... });` 原样（行尾注释为公历年）
  @lunar_cal [
    # 1936
    [23, 3, 2, 17, 1, 0, 0, 1, 0, 0, 1, 1, 0, 1, 1, 1, 0],
    # 1937
    [41, 0, 4, 23, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 1, 0, 1],
    # 1938
    [30, 7, 5, 28, 1, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1],
    # 1939
    [49, 0, 6, 33, 1, 1, 0, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1],
    # 1940
    [38, 0, 0, 38, 1, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1],
    # 1941
    [26, 6, 2, 44, 1, 1, 0, 1, 1, 0, 1, 0, 0, 1, 0, 1, 0],
    # 1942
    [45, 0, 3, 49, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0],
    # 1943
    [35, 0, 4, 54, 0, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1],
    # 1944
    [24, 4, 5, 59, 1, 0, 1, 0, 1, 0, 1, 0, 1, 1, 0, 1, 1],
    # 1945
    [43, 0, 0, 5, 0, 0, 1, 0, 0, 1, 0, 1, 1, 1, 0, 1, 1],
    # 1946
    [32, 0, 1, 10, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1, 1],
    # 1947
    [21, 2, 2, 15, 1, 1, 0, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1],
    # 1948
    [40, 0, 3, 20, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1],
    # 1949
    [28, 7, 5, 26, 1, 0, 1, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1],
    # 1950
    [47, 0, 6, 31, 0, 1, 1, 0, 1, 1, 0, 0, 1, 0, 1, 0, 1],
    # 1951
    [36, 0, 0, 36, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0],
    # 1952
    [26, 5, 1, 41, 0, 1, 0, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1],
    # 1953
    [44, 0, 3, 47, 0, 1, 0, 0, 1, 1, 0, 1, 1, 0, 1, 0, 1],
    # 1954
    [33, 0, 4, 52, 1, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1, 1, 0],
    # 1955
    [23, 3, 5, 57, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1, 1],
    # 1956
    [42, 0, 6, 2, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1, 1],
    # 1957
    [30, 8, 1, 8, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 0],
    # 1958
    [48, 0, 2, 13, 1, 1, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 0],
    # 1959
    [38, 0, 3, 18, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1],
    # 1960
    [27, 6, 4, 23, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0],
    # 1961
    [45, 0, 6, 29, 1, 0, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0],
    # 1962
    [35, 0, 0, 34, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1, 1, 0, 1],
    # 1963
    [24, 4, 1, 39, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1, 1, 0],
    # 1964
    [43, 0, 2, 44, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1, 1, 0],
    # 1965
    [32, 0, 4, 50, 0, 1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0, 1],
    # 1966
    [20, 3, 5, 55, 1, 1, 1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0],
    # 1967
    [39, 0, 6, 0, 1, 1, 0, 1, 1, 0, 0, 1, 0, 1, 0, 1, 0],
    # 1968
    [29, 7, 0, 5, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 1],
    # 1969
    [47, 0, 2, 11, 0, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1],
    # 1970
    [36, 0, 3, 16, 1, 0, 0, 1, 0, 1, 1, 0, 1, 1, 0, 1, 0],
    # 1971
    [26, 5, 4, 21, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1, 1, 0, 1],
    # 1972
    [45, 0, 5, 26, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1, 0, 1, 1],
    # 1973
    [33, 0, 0, 32, 1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0, 1, 1],
    # 1974
    [22, 4, 1, 37, 1, 1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0, 1],
    # 1975
    [41, 0, 2, 42, 1, 1, 0, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1],
    # 1976
    [30, 8, 3, 47, 1, 1, 0, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1],
    # 1977
    [48, 0, 5, 53, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 0, 1],
    # 1978
    [37, 0, 6, 58, 1, 0, 1, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1],
    # 1979
    [27, 6, 0, 3, 1, 0, 0, 1, 0, 1, 1, 0, 1, 1, 0, 1, 0],
    # 1980
    [46, 0, 1, 8, 1, 0, 0, 1, 0, 1, 0, 1, 1, 0, 1, 1, 0],
    # 1981
    [35, 0, 3, 14, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0, 1, 1, 1],
    # 1982
    [24, 4, 4, 19, 1, 0, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 1],
    # 1983
    [43, 0, 5, 24, 1, 0, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 1],
    # 1984
    [32, 10, 6, 29, 1, 0, 1, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1],
    # 1985
    [50, 0, 1, 35, 0, 1, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0],
    # 1986
    [39, 0, 2, 40, 0, 1, 1, 0, 1, 1, 0, 1, 0, 1, 0, 0, 1],
    # 1987
    [28, 6, 3, 45, 1, 0, 1, 0, 1, 1, 0, 1, 1, 0, 1, 0, 0],
    # 1988
    [47, 0, 4, 50, 1, 0, 1, 0, 1, 0, 1, 1, 0, 1, 1, 0, 1],
    # 1989
    [36, 0, 6, 56, 1, 0, 0, 1, 0, 0, 1, 1, 0, 1, 1, 1, 0],
    # 1990
    [26, 5, 0, 1, 0, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 1, 1],
    # 1991
    [45, 0, 1, 6, 0, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 1, 0],
    # 1992
    [34, 0, 2, 11, 0, 1, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 0],
    # 1993
    [22, 3, 4, 17, 0, 1, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0],
    # 1994
    [40, 0, 5, 22, 1, 1, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0],
    # 1995
    [30, 8, 6, 27, 0, 1, 1, 0, 1, 0, 1, 1, 0, 0, 1, 0, 1],
    # 1996
    [49, 0, 0, 32, 0, 1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 0, 1],
    # 1997
    [37, 0, 2, 38, 1, 0, 1, 0, 1, 0, 1, 1, 0, 1, 1, 0, 1],
    # 1998
    [27, 5, 3, 43, 1, 0, 0, 1, 0, 0, 1, 1, 0, 1, 1, 0, 1],
    # 1999
    [46, 0, 4, 48, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 1, 0, 1],
    # 2000
    [35, 0, 5, 53, 1, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1],
    # 2001
    [23, 4, 0, 59, 1, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1],
    # 2002
    [42, 0, 1, 4, 1, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1],
    # 2003
    [31, 0, 2, 9, 1, 1, 0, 1, 1, 0, 1, 0, 0, 1, 0, 1, 0],
    # 2004
    [21, 2, 3, 14, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 1],
    # 2005
    [39, 0, 5, 20, 0, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1],
    # 2006
    [28, 7, 6, 25, 1, 0, 1, 0, 1, 0, 1, 0, 1, 1, 0, 1, 1],
    # 2007
    [48, 0, 0, 30, 0, 0, 1, 0, 0, 1, 0, 1, 1, 1, 0, 1, 1],
    # 2008
    [37, 0, 1, 35, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1, 1],
    # 2009
    [25, 5, 3, 41, 1, 1, 0, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1],
    # 2010
    [44, 0, 4, 46, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1],
    # 2011
    [33, 0, 5, 51, 1, 0, 1, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1],
    # 2012
    [22, 4, 6, 56, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0],
    # 2013
    [40, 0, 1, 2, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0],
    # 2014
    [30, 9, 2, 7, 0, 1, 0, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1],
    # 2015
    [49, 0, 3, 12, 0, 1, 0, 0, 1, 0, 1, 1, 1, 0, 1, 0, 1],
    # 2016
    [38, 0, 4, 17, 1, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1, 1, 0],
    # 2017
    [27, 6, 6, 23, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1, 1],
    # 2018
    [46, 0, 0, 28, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1, 0],
    # 2019
    [35, 0, 1, 33, 0, 1, 1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0],
    # 2020
    [24, 4, 2, 38, 0, 1, 1, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1],
    # 2021
    [42, 0, 4, 44, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1],
    # 2022
    [31, 0, 5, 49, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0],
    # 2023
    [21, 2, 6, 54, 0, 1, 0, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1],
    # 2024
    [40, 0, 0, 59, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1, 1, 0, 1],
    # 2025
    [28, 6, 2, 5, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1, 1, 0],
    # 2026
    [47, 0, 3, 10, 1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 1, 0, 1],
    # 2027
    [36, 0, 4, 15, 1, 1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0, 1],
    # 2028
    [25, 5, 5, 20, 1, 1, 1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0],
    # 2029
    [43, 0, 0, 26, 1, 1, 0, 1, 0, 1, 0, 1, 0, 0, 1, 0, 1],
    # 2030
    [32, 0, 1, 31, 1, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 0],
    # 2031
    [22, 3, 2, 36, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0]
  ]

  def first_year(), do: @first_year
  def last_year(), do: @last_year

  @doc "LPC `LunarCal` 表（96 行，供审计/测试核对）"
  def lunar_cal(), do: @lunar_cal

  @doc "LPC `GetLeap(year)`：400 整除 / 100 不整除 / 4 整除，返回 1 或 0（用作 `SolarDays` 下标）"
  def leap_index(year) when is_integer(year) do
    cond do
      rem(year, 400) == 0 -> 1
      rem(year, 100) == 0 -> 0
      rem(year, 4) == 0 -> 1
      true -> 0
    end
  end

  def leap_year?(year), do: leap_index(year) == 1

  @doc """
  公历 → 农历（LPC `to_lunar("YYYY MM DD")` / `CalConv()` Source=0）。
  
  接受 `{year, month, day}`、`"YYYY-MM-DD"` 或 `"YYYY MM DD"`，返回
  `{:ok, %{year: 农历年, month: 农历月, day: 农历日, weekday: 表算星期,
  gan: 天干下标, zhi: 地支下标}}`；错误返回 `{:error, code}`（code 见 moduledoc）。
  """
  def to_lunar({year, month, day}), do: to_lunar(year, month, day)

  def to_lunar(binary) when is_binary(binary) do
    case Regex.run(~r/(\d+)\D+(\d+)\D+(\d+)/, binary) do
      [_, y, m, d] -> to_lunar(String.to_integer(y), String.to_integer(m), String.to_integer(d))
      _ -> {:error, 1}
    end
  end

  def to_lunar(year, month, day)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    cond do
      year <= @first_year or year > @last_year ->
        {:error, 1}

      month < 1 or month > 12 ->
        {:error, 2}

      true ->
        leap = leap_index(year)
        max_day = if month == 2, do: 28 + leap, else: Enum.at(@solar_cal, month - 1)

        if day < 1 or day > max_day do
          {:error, 3}
        else
          solar_to_lunar(year, month, day, leap)
        end
    end
  end

  @doc "LPC `sprintf(%d-%d-%d, LunarYear, LunarMonth, LunarDate)` 的字符串形式（闰月为负）"
  def format(%{year: year, month: month, day: day}), do: "#{year}-#{month}-#{day}"

  @doc "干支汉字（LPC `sym_tian[Gan]` / `sym_di[Zhi]`）"
  def ganzhi(%{gan: gan, zhi: zhi}), do: {Enum.at(@gan, gan), Enum.at(@zhi, zhi)}

  @doc """
  农历 → 公历（LPC `CalConv()` Source=1）。
  
  返回 `{:ok, %{year:, month:, day:, weekday:, gan:, zhi:}}` 或 `{:error, code}`。
  """
  def to_solar(lunar_year, lunar_month, lunar_day)
      when is_integer(lunar_year) and is_integer(lunar_month) and is_integer(lunar_day) do
    cond do
      lunar_year < @first_year or lunar_year >= @last_year ->
        {:error, 1}

      true ->
        row = Enum.at(@lunar_cal, lunar_year - @first_year)
        im = Enum.at(row, 1)

        valid_month? =
          if lunar_month < 0 do
            im != 0 and lunar_month == -im
          else
            lunar_month >= 1 and lunar_month <= 12
          end

        if not valid_month? do
          {:error, 2}
        else
          ordinal =
            cond do
              im != 0 and lunar_month > im -> lunar_month + 1
              im != 0 and lunar_month == -im -> im + 1
              true -> lunar_month
            end

          lm = ordinal - 1
          month_len = Enum.at(row, lm + 4) + 29

          if lunar_day > month_len do
            {:error, 3}
          else
            lunar_to_solar(lunar_year, lunar_day, lm, row)
          end
        end
    end
  end

  # ---- CalConv Source=0 ----

  defp solar_to_lunar(year, month, day, leap) do
    y_idx = year - @first_year
    row = Enum.at(@lunar_cal, y_idx)
    sm = month - 1
    acc = Enum.at(solar_days(leap), sm) + day

    # LPC 这两行在跨春节回退前计算，按原样保留（用原 solar year 的 row）
    weekday = rem(acc + Enum.at(row, 2), 7)
    kc = acc + Enum.at(row, 3)

    {y_idx, lunar_year, acc} =
      if acc <= Enum.at(row, 0) do
        ly = year - 1
        {ly - @first_year, ly, Enum.at(solar_days(leap_index(ly)), sm + 12) + day}
      else
        {y_idx, year, acc}
      end

    row = Enum.at(@lunar_cal, y_idx)

    case locate_month(row, acc) do
      {:ok, ordinal, lunar_date} ->
        im = Enum.at(row, 1)
        lunar_month = adjust_leap_month(ordinal, im)

        {:ok,
         %{
           year: lunar_year,
           month: lunar_month,
           day: lunar_date,
           weekday: weekday,
           gan: rem(kc, 10),
           zhi: rem(kc, 12)
         }}

      :error ->
        {:error, 3}
    end
  end

  # LPC: l1 = LunarCal[y][0]; for (i=0;i<13;i++) { l2 = l1+LunarCal[y][i+4]+29; if (acc<=l2) break; l1=l2; }
  defp locate_month(row, acc) do
    {ordinal, lunar_date} =
      Enum.reduce_while(0..12, {nil, nil, Enum.at(row, 0)}, fn i, {_, _, l1} ->
        l2 = l1 + Enum.at(row, i + 4) + 29

        if acc <= l2 do
          {:halt, {i + 1, acc - l1}}
        else
          {:cont, {nil, nil, l2}}
        end
      end)

    if ordinal, do: {:ok, ordinal, lunar_date}, else: :error
  end

  # LPC: im = LunarCal[y][1]; if (im && month > im) { month--; if (month == im) month = -im; }
  #      if (month > 12) month -= 12;
  defp adjust_leap_month(ordinal, im) do
    month =
      if im != 0 and ordinal > im do
        if ordinal - 1 == im, do: -im, else: ordinal - 1
      else
        ordinal
      end

    if month > 12, do: month - 12, else: month
  end

  # ---- CalConv Source=1 ----

  defp lunar_to_solar(lunar_year, lunar_day, lm, row) do
    month_days =
      if lm <= 0 do
        0
      else
        Enum.reduce(0..(lm - 1), 0, fn i, acc -> acc + Enum.at(row, i + 4) + 29 end)
      end

    leap = leap_index(lunar_year)
    days = solar_days(leap)
    acc = Enum.at(row, 0) + month_days + lunar_day

    case Enum.find(13..0, fn i -> acc > Enum.at(days, i) end) do
      nil ->
        {:error, 3}

      i ->
        solar_date = acc - Enum.at(days, i)
        solar_year = if i <= 11, do: lunar_year, else: lunar_year + 1
        solar_month = if i <= 11, do: i + 1, else: i - 11

        if solar_year > @last_year do
          {:error, 1}
        else
          solar_leap = leap_index(solar_year)
          acc2 = Enum.at(solar_days(solar_leap), solar_month - 1) + solar_date
          row2 = Enum.at(@lunar_cal, solar_year - @first_year)

          {:ok,
           %{
             year: solar_year,
             month: solar_month,
             day: solar_date,
             weekday: rem(acc2 + Enum.at(row2, 2), 7),
             gan: rem(acc2 + Enum.at(row2, 3), 10),
             zhi: rem(acc2 + Enum.at(row2, 3), 12)
           }}
        end
    end
  end

  defp solar_days(0), do: Map.fetch!(@solar_days, 0)
  defp solar_days(1), do: Map.fetch!(@solar_days, 1)
end
