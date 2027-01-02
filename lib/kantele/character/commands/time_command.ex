defmodule Kantele.Character.TimeCommand do
  @moduledoc """
  时间命令：`time`

  对应 LPC `cmds/usr/time.c::main()`：

  - 无参：MUD 运行时长 + 游戏时间 + 北京时间 + 今日公历节日 +
    黄帝历（农历年月日、日干支、当日农历节日）+ 未来 7 天节日预告；
  - `time YYYY-MM-DD`（或 `time YYYY MM DD`）：换算该日黄帝历。

  现实墙钟口径走 `Kantele.World.GameTime.Calendar.real_localtime/1`（UTC+8），
  农历换算走 `Kantele.World.GameTime.LunarCalendar`（LPC `CalConv()` 表逐字移植）。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.World.GameTime.Calendar
  alias Kantele.World.GameTime.Festivals
  alias Kantele.World.GameTime.LunarCalendar
  alias Kantele.World.GameTime.TimeDescription

  def run(conn, params) do
    arg = params |> Map.get("arg", "") |> to_string() |> String.trim()
    now = Map.get(params, :now, :os.system_time(:second))

    text =
      if arg == "" do
        full_text(now)
      else
        "换算的日期 #{TimeDescription.lunar_description(arg)}\n"
      end

    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp full_text(now) do
    name = Application.get_env(:kalevala, :mud_name, "江湖")
    today = Calendar.real_localtime(now)

    solar_names = Festivals.solar_names(today.month, today.day)

    "#{name}已运行：#{TimeDescription.uptime(now)}\n" <>
      "现在 游戏 时间是：#{TimeDescription.game_description(now)}\n" <>
      "现在 北京 时间是：#{TimeDescription.real_description(now)} " <>
      Enum.join(solar_names) <>
      "\n" <>
      "现在 农历 日期是：#{lunar_today(now)}\n" <>
      TimeDescription.upcoming(now)
  end

  defp lunar_today(now) do
    t = Calendar.real_localtime(now)

    case LunarCalendar.to_lunar(t.year, t.month, t.day) do
      {:ok, lunar} -> TimeDescription.lunar_description({:ok, lunar})
      {:error, _} -> ""
    end
  end
end
