defmodule Kantele.World.GameTime.TimeDescription do
  @moduledoc """
  LPC `cmds/usr/time.c` 与 `mudcore/system/daemons/time_d.c` 的时间/节日描述。

  - `game_description/1`、`real_description/1` 对应 `game_time_description("炎黄")` /
    `real_time_description()`（`time_description/3` 原式）；
  - `lunar_description/1` 对应 `time.c::lunar()`（黄帝历 + 月日 + 日干支 + 节日名）；
  - `upcoming/1` 对应 `time.c::prepare()`（未来 7 天节日预告）；
  - `uptime/1` 对应 `cmds/player/mudinfo.c::duration()`。

  字体/ANSI 颜色按项目约定去除；`week_period` 用 LPC 默认 style 0（星期日…星期六）。
  """

  alias Kantele.World.ChineseNumber
  alias Kantele.World.GameTime.Calendar
  alias Kantele.World.GameTime.Festivals
  alias Kantele.World.GameTime.LunarCalendar

  @week ~w(星期日 星期一 星期二 星期三 星期四 星期五 星期六)
  @epoch :calendar.datetime_to_gregorian_seconds({{1970, 1, 1}, {0, 0, 0}})

  def game_description(now \\ :os.system_time(:second)) do
    t = Calendar.localtime(now)
    date = Date.new!(t.year, t.month, t.day)
    weekday = rem(Date.day_of_week(date), 7)

    description("炎黄", %{
      year: t.year,
      month: t.month,
      day: t.day,
      weekday: weekday,
      hour: t.hour,
      minute: t.minute
    })
  end

  def real_description(now \\ :os.system_time(:second)) do
    t = Calendar.real_localtime(now)
    dt = Calendar.real_datetime(now)

    description("公元", %{
      year: t.year,
      month: t.month,
      day: t.day,
      weekday: t.weekday,
      hour: dt.hour,
      minute: dt.minute
    })
  end

  # LPC `time_description(title, t, style)`：LT_MON 为 0 基，1 月显示「元月」，
  # 年份为 1 时显示「元年」，其余走 chinese_number()。
  defp description(title, t) do
    year = if t.year == 1, do: "元", else: ChineseNumber.chinese(t.year)
    month = if t.month == 1, do: "元", else: ChineseNumber.chinese(t.month)

    "#{title}#{year}年，#{season(t.month)}，#{month}月#{ChineseNumber.chinese(t.day)}日，" <>
      "#{Enum.at(@week, t.weekday)}，#{hour_period(t.hour)}" <>
      "#{ChineseNumber.chinese(if(t.hour > 12, do: rem(t.hour, 12), else: t.hour))}时" <>
      "#{ChineseNumber.chinese(t.minute)}分"
  end

  defp season(month) when month in 3..5, do: "春"
  defp season(month) when month in 6..8, do: "夏"
  defp season(month) when month in 9..11, do: "秋"
  defp season(_month), do: "冬"

  defp hour_period(hour) when hour in 0..5, do: "凌晨"
  defp hour_period(hour) when hour in 6..11, do: "上午"
  defp hour_period(12), do: "中午"
  defp hour_period(hour) when hour in 13..18, do: "下午"
  defp hour_period(hour) when hour in 19..23, do: "晚上"
  defp hour_period(_), do: ""

  @doc """
  LPC `time.c::lunar(string arg)`：黄帝历年月日 + 日干支 + 当日农历节日。
  """
  def lunar_description(arg) when is_binary(arg),
    do: lunar_description(LunarCalendar.to_lunar(arg))

  def lunar_description({y, m, d}), do: lunar_description(LunarCalendar.to_lunar(y, m, d))

  def lunar_description({:ok, lunar}) do
    month =
      if lunar.month < 0 do
        "闰" <> ChineseNumber.chinese(-lunar.month)
      else
        ChineseNumber.chinese(lunar.month)
      end

    {gan, zhi} = LunarCalendar.ganzhi(lunar)

    "黄帝历#{ChineseNumber.chinese(2697 + lunar.year)}年#{month}月" <>
      "#{ChineseNumber.chinese(lunar.day)}日#{gan}#{zhi} " <>
      Enum.join(Festivals.lunar_names(lunar.month, lunar.day))
  end

  def lunar_description({:error, _}), do: ""

  @doc "LPC `time.c::prepare()`：未来 7 天（明天/后天/再过N天）的公历与农历节日预告"
  def upcoming(now \\ :os.system_time(:second)) do
    1..7
    |> Enum.flat_map(fn days ->
      date = Calendar.real_localtime(now + days * 86_400)
      prefix = prefix(days)

      solar = Festivals.solar_names(date.month, date.day)

      lunar =
        case LunarCalendar.to_lunar(date.year, date.month, date.day) do
          {:ok, l} -> Festivals.lunar_names(l.month, l.day)
          {:error, _} -> []
        end

      Enum.map(solar ++ lunar, fn name -> "#{prefix}#{name}\n" end)
    end)
    |> Enum.join()
  end

  defp prefix(1), do: "明天是"
  defp prefix(2), do: "后天是"
  defp prefix(days), do: "再过#{ChineseNumber.chinese(days)}天是"

  @doc "LPC `cmds/player/mudinfo.c::duration()`：系统运行时长"
  def uptime(now \\ :os.system_time(:second)) do
    seconds = max(now - start_unix(), 0)
    days = div(seconds, 86_400)
    hours = rem(div(seconds, 3_600), 24)
    minutes = rem(div(seconds, 60), 60)
    secs = rem(seconds, 60)

    if(days > 0, do: "#{days}天", else: "") <>
      if(hours > 0, do: "#{hours}小时", else: "") <>
      if(minutes > 0, do: "#{minutes}分", else: "") <> "#{secs}秒"
  end

  defp start_unix do
    {{y, mo, d}, {h, mi, s}} = :erlang.system_info(:start_time)
    :calendar.datetime_to_gregorian_seconds({{y, mo, d}, {h, mi, s}}) - @epoch
  rescue
    _ -> :os.system_time(:second)
  end
end
