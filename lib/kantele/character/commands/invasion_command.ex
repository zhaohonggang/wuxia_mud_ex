defmodule Kantele.Character.InvasionCommand do
  @moduledoc """
  入侵战况查询命令 `invasion`（LPC `cmds/std/invasion.c`）。

  数据来自 `Kantele.World.Invasion.record/0` 的 24 行 `entries`，输出逐行对齐
  LPC 的编号 / 等级(title) / 姓名 / 状态 / 杀敌英雄五列与下次入侵倒计时。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.World.Invasion

  @turn_seconds 3_600
  @name_field_width 23

  def run(conn, _params) do
    record =
      case Map.get(conn.private || %{}, :invasion_record) do
        nil -> Invasion.record()
        injected -> injected
      end

    text = format(record, System.system_time(:second))

    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  @doc "纯格式化：便于测试注入 record 与当前时间，不依赖守护进程。"
  def format(%{exists: false}, _now), do: "现在没有入侵的外敌。\n"

  def format(record, now) do
    entries = Map.get(record, :entries, [])

    header =
      "{color foreground=\"white\"}目前抗击异族联军入侵战况：\n{/color}" <>
        "{color foreground=\"magenta\"}编号      等级         姓名                状态     杀敌英雄\n{/color}"

    rows = Enum.map_join(entries, "", &format_row/1)

    born_time = Map.get(record, :born_time)
    minutes = next_wave_minutes(born_time, now)

    footer =
      "{color foreground=\"cyan\"}目前距离下一次外敌入侵还有#{minutes}分钟。\n{/color}"

    header <> rows <> footer
  end

  defp format_row(entry) do
    number = Map.get(entry, :number, 0)
    title = Map.get(entry, :title) || ""
    name = Map.get(entry, :name) || ""
    exist? = !!Map.get(entry, :exist)
    killer = Map.get(entry, :killer)

    number_text =
      if number < 10 do
        " {color foreground=\"red\"}#{number}{/color}  "
      else
        "{color foreground=\"red\"}#{number}{/color}  "
      end

    # LPC: len = 23 - strwidth(name); space[0..len]（含端点，故 +1）。
    padding_count =
      @name_field_width
      |> Kernel.-(strwidth(name))
      |> max(0)
      |> Kernel.+(1)

    padding = String.duplicate(" ", padding_count)

    status =
      if exist? do
        "{color foreground=\"green\"}未死{/color}   "
      else
        "{color foreground=\"red\"}已死{/color}   "
      end

    killer_text =
      case killer do
        nil -> ""
        "" -> ""
        value -> "{color foreground=\"green\"}#{value}{/color}"
      end

    number_text <> title <> "  " <> name <> padding <> status <> killer_text <> "\n"
  end

  defp next_wave_minutes(nil, _now), do: 0

  defp next_wave_minutes(born_time, now) when is_integer(born_time) and is_integer(now) do
    max(0, div(@turn_seconds - now + born_time, 60))
  end

  # LPC strwidth：CJK 计 2 列，其余 1 列。
  defp strwidth(str) when is_binary(str) do
    String.graphemes(str)
    |> Enum.reduce(0, fn grapheme, acc ->
      [cp | _] = String.to_charlist(grapheme)
      acc + if(cp >= 0x2E80, do: 2, else: 1)
    end)
  end
end
