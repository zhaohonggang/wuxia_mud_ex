defmodule Kantele.World.AreaPattern do
  @moduledoc """
  LPC `areapatternd.c` + `/world/area_pattern/*.c` 的 EX 实现。

  LPC 在 daemon create 时扫描目录，把实现 `isAreaPattern()` 的文件收进列表；
  EX 不依赖外部 LPC 文件系统运行，改为把 30 个 pattern 的定义一次性转换成
  `data/area_patterns.json`（`scripts/generate_area_patterns.py`），编译期载入。

  随机性按 LPC 语义保留：

  - `getSample()` 类 pattern（草地/树林）：每格独立从样本池随机；
  - `getRandomColor()` 类 pattern：整张图共用一次随机底色；
  - `mist900_*` / `sea*` 类 pattern：按 LPC `setup()` 的权重分支逐格随机；
  - 固定 grid pattern 原样落盘（含 ANSI escape）。
  """

  @patterns_path Path.expand("../../../data/area_patterns.json", __DIR__)
  @external_resource @patterns_path
  @patterns @patterns_path |> File.read!() |> Jason.decode!() |> Map.fetch!("patterns")

  @ansi %{
    "NOR" => "\e[0m",
    "RED" => "\e[31m",
    "GRN" => "\e[32m",
    "YEL" => "\e[33m",
    "HIK" => "\e[1;30m",
    "HIR" => "\e[1;31m",
    "HIY" => "\e[1;33m",
    "BRED" => "\e[41m",
    "BBLU" => "\e[44m",
    "BYEL" => "\e[43m"
  }

  @sample_token "{{SAMPLE}}"
  @color_token "{{COLOR}}"

  @doc "LPC `getPatterns()`：按文件名排序后的全部 pattern。"
  def all, do: @patterns

  @doc "pattern 数量（LPC `sizeof(patterns)`）。"
  def count, do: length(@patterns)

  @doc "按 LPC 的下标取 pattern；越界返回 nil。"
  def get(index) when is_integer(index) and index >= 0, do: Enum.at(@patterns, index)
  def get(_), do: nil

  @doc "LPC `getName()`。"
  def name(index) do
    case get(index) do
      %{"name" => name} -> name
      _ -> nil
    end
  end

  @doc "LPC `listPatterns()` 的文本形态。"
  def list_text do
    [
      "編號  名稱\n",
      String.duplicate("=", 70) <> "\n",
      Enum.map_join(@patterns, "", fn pattern ->
        index = Enum.find_index(@patterns, &(&1 == pattern))
        path = "/world/area_pattern/#{pattern["file"]}.c"
        String.pad_leading("#{index}", 4) <> "  " <> pattern["name"] <> " " <> path <> "\n"
      end),
      String.duplicate("=", 70) <> "\n"
    ]
    |> IO.iodata_to_binary()
  end

  @doc "LPC `patternInfo(index)`：展示一次 `getMapStyle()` 的结果。"
  def info_text(index, random \\ &Kantele.World.AreaPattern.default_random/1)
      when is_function(random, 1) do
    case get(index) do
      nil ->
        ""

      pattern ->
        style = style_entries(index, random)

        [
          "編號  名稱\n",
          String.duplicate("=", 70) <> "\n",
          String.pad_leading("#{index}", 4) <>
            "  " <>
            pattern["name"] <>
            " /world/area_pattern/#{pattern["file"]}.c\n",
          String.duplicate("=", 70) <> "\n\n",
          Enum.map_join(style, "", fn {key, rows} ->
            [
              key <> ":\n",
              Enum.map_join(rows, "", fn row ->
                Enum.map_join(row, "", fn value ->
                  String.pad_leading(format_value(value), 2)
                end) <> "\n"
              end),
              "\n"
            ]
          end),
          String.duplicate("=", 70) <> "\n"
        ]
        |> IO.iodata_to_binary()
    end
  end

  @doc """
  LPC `patterns[index]->getMapStyle()`：返回 `%{"icon" => rows, ...}`。

  `random/1` 接收上限并返回 `0..max-1`，与 LPC `random(max)` 一致；测试中可注入
  固定值，生产默认用 `:rand`。
  """
  def style(index, random \\ &Kantele.World.AreaPattern.default_random/1)

  def style(index, random) when is_integer(index) and is_function(random, 1) do
    style_entries(index, random) |> Map.new()
  end

  def style(_, _), do: %{}

  @doc """
  与 `style/2` 同样的结果，但保留 LPC `keys(style)` 的迭代顺序。

  `setPattern()` 与 `patternInfo()` 都按该顺序逐项输出，Elixir map 不保序，
  所以显式返回 `{key, rows}` 列表。
  """
  def style_entries(index, random \\ &Kantele.World.AreaPattern.default_random/1)

  def style_entries(index, random) when is_integer(index) and is_function(random, 1) do
    case get(index) do
      nil ->
        []

      %{"generator" => generator, "style_keys" => keys} = pattern ->
        generated = generated_style(pattern, generator, random)

        Enum.map(keys, fn key -> {key, Map.fetch!(generated, key)} end)
    end
  end

  def style_entries(_, _), do: []

  @doc """
  LPC `setPattern(who, index)`：把 pattern 以当前格为原点写入 area。

  返回 `{:ok, updated_area, lines, style}`；`lines` 逐条对应 LPC 的
  `write("(%2d,%2d) %s -> %s\\n", ...)`，`style` 是本次实际使用的随机结果，
  供调用方刷新运行中的格 Room。越界格不会改数据，但仍会产生提示行，
  与 LPC `set_data()` 返回 0 后继续 write 的行为一致。
  """
  def apply_to_area(
        %Kantele.World.Area{} = area,
        index,
        x,
        y,
        random \\ &Kantele.World.AreaPattern.default_random/1
      )
      when is_integer(x) and is_integer(y) and is_function(random, 1) do
    style = style_entries(index, random)

    Enum.reduce(style, {:ok, area, []}, fn {key, rows}, {:ok, current, lines} ->
      Enum.with_index(rows)
      |> Enum.reduce({:ok, current, lines}, fn {row, dy}, {:ok, acc, acc_lines} ->
        Enum.with_index(row)
        |> Enum.reduce({:ok, acc, acc_lines}, fn {value, dx}, {:ok, updated, all_lines} ->
          px = x + dx
          py = y + dy
          line = "(#{px},#{py}) #{key} -> #{format_value(value)}\n"

          case Kantele.World.Area.set_data(updated, px, py, key, value) do
            {:ok, next} -> {:ok, next, [line | all_lines]}
            _ -> {:ok, updated, [line | all_lines]}
          end
        end)
      end)
    end)
    |> case do
      {:ok, updated, lines} -> {:ok, updated, Enum.reverse(lines), style}
      other -> other
    end
  end

  @doc "LPC `random(max)` 的 0-based 默认随机源。"
  def default_random(max) when is_integer(max) and max > 0, do: :rand.uniform(max) - 1

  @doc "把 pattern 数据值转成 LPC `\"\"+value` 的文本。"
  def format_value(value) when is_binary(value), do: value
  def format_value(value) when is_integer(value), do: Integer.to_string(value)
  def format_value(true), do: "1"
  def format_value(false), do: "0"
  def format_value(nil), do: ""
  def format_value(value), do: inspect(value)

  # ---- 数据型 pattern（静态 / getSample / getRandomColor） ----

  defp data_style(pattern, random) do
    styles = Map.get(pattern, "styles", %{})
    sample_pool = Map.get(pattern, "sample_pool", [])
    color_pool = Map.get(pattern, "color_pool", [])

    color =
      if color_pool != [] and style_has_token?(styles, @color_token) do
        Enum.at(color_pool, random.(length(color_pool)))
      end

    Map.new(styles, fn {key, rows} ->
      {key,
       Enum.map(rows, fn row ->
         Enum.map(row, fn value ->
           resolve_value(value, sample_pool, color, random)
         end)
       end)}
    end)
  end

  defp style_has_token?(styles, token) do
    Enum.any?(styles, fn {_key, rows} ->
      Enum.any?(rows, fn row ->
        Enum.any?(row, fn
          value when is_binary(value) -> String.contains?(value, token)
          _ -> false
        end)
      end)
    end)
  end

  defp resolve_value(value, sample_pool, color, random) when is_binary(value) do
    value =
      if sample_pool != [] and String.contains?(value, @sample_token) do
        String.replace(value, @sample_token, Enum.at(sample_pool, random.(length(sample_pool))))
      else
        value
      end

    if is_binary(color) and String.contains?(value, @color_token) do
      String.replace(value, @color_token, color)
    else
      value
    end
  end

  defp resolve_value(value, _sample_pool, _color, _random), do: value

  # ---- sea pattern：LPC setup() 的逐格随机 ----

  defp generated_style(_pattern, "sea_fixed", _random) do
    icon = a("BBLU") <> "～" <> a("NOR")

    %{
      "icon" => grid(48, 48, fn _x, _y -> icon end),
      "block" => grid(48, 48, fn _x, _y -> 1 end)
    }
  end

  defp generated_style(_pattern, "sea_reef", random) do
    water = a("BBLU") <> "  " <> a("NOR")
    reef = a("HIK") <> "礁" <> a("NOR")
    gaffing = a("BBLU") <> a("GRN") <> "￡" <> a("NOR")

    build_sea(50, 50, random, fn rnd ->
      cond do
        rnd >= 20 -> {water, 0, 0}
        rnd >= 10 -> {reef, 1, 0}
        true -> {gaffing, 0, 1}
      end
    end)
  end

  defp generated_style(_pattern, "sea_fishing", random) do
    water = a("BBLU") <> "  " <> a("NOR")
    gaffing = a("BBLU") <> a("GRN") <> "￡" <> a("NOR")
    stone = a("BBLU") <> a("YEL") <> "石" <> a("NOR")

    build_sea(50, 50, random, fn rnd ->
      cond do
        rnd >= 15 -> {water, 0, 0}
        rnd >= 5 -> {gaffing, 0, 1}
        true -> {stone, 1, 0}
      end
    end)
  end

  defp generated_style(pattern, "mist_hot", random), do: mist_style(pattern, :hot, random)
  defp generated_style(pattern, "mist_sand", random), do: mist_style(pattern, :sand, random)
  defp generated_style(pattern, "data", random), do: data_style(pattern, random)

  defp build_sea(width, height, random, fun) do
    cells =
      for _y <- 0..(height - 1), _x <- 0..(width - 1) do
        fun.(random.(100))
      end

    %{
      "icon" => cells |> Enum.map(fn {icon, _block, _gaffing} -> icon end) |> chunk_rows(width),
      "block" => cells |> Enum.map(fn {_icon, block, _gaffing} -> block end) |> chunk_rows(width),
      "gaffing" =>
        cells |> Enum.map(fn {_icon, _block, gaffing} -> gaffing end) |> chunk_rows(width)
    }
  end

  # ---- mist pattern：noChange 保留原格，其余按 LPC switch 权重生成 ----

  defp mist_style(pattern, variant, random) do
    base =
      pattern
      |> Map.get("styles", %{})
      |> Map.new(fn {key, rows} -> {key, crop(rows, 30, 30)} end)

    mask = pattern |> Map.get("fixed_mask", []) |> crop(30, 30)

    variants =
      case variant do
        :hot ->
          %{
            fog: a("HIR") <> "霧" <> a("NOR"),
            vent: a("RED") <> "∩" <> a("NOR"),
            rock: a("RED") <> a("BRED") <> "▲" <> a("NOR")
          }

        :sand ->
          %{
            fog: a("HIY") <> "塵" <> a("NOR"),
            vent: a("YEL") <> "∩" <> a("NOR"),
            rock: a("YEL") <> a("BYEL") <> "▲" <> a("NOR")
          }
      end

    default_icon = a("NOR") <> "  " <> a("NOR")

    generated =
      for y <- 0..29, x <- 0..29, into: %{} do
        fixed? = at(mask, x, y) == 1

        value =
          if fixed? do
            %{
              "icon" => at(base["icon"], x, y),
              "block" => at(base["block"], x, y),
              "terrainDamage" => at(base["terrainDamage"], x, y),
              "nonprompt_icon" => at(base["nonprompt_icon"], x, y),
              "check_robot" => at(base["check_robot"], x, y)
            }
          else
            case random.(100) do
              rnd when rnd <= 35 ->
                %{
                  "icon" => variants.fog,
                  "block" => 0,
                  "terrainDamage" => 1,
                  "nonprompt_icon" => 1,
                  "check_robot" => 0
                }

              rnd when rnd >= 50 and rnd <= 55 ->
                %{
                  "icon" => variants.vent,
                  "block" => 0,
                  "terrainDamage" => 0,
                  "nonprompt_icon" => 0,
                  "check_robot" => 1
                }

              rnd when rnd >= 79 ->
                %{
                  "icon" => variants.rock,
                  "block" => 1,
                  "terrainDamage" => 0,
                  "nonprompt_icon" => 0,
                  "check_robot" => 0
                }

              _ ->
                %{
                  "icon" => default_icon,
                  "block" => 0,
                  "terrainDamage" => 0,
                  "nonprompt_icon" => 0,
                  "check_robot" => 0
                }
            end
          end

        {{x, y}, value}
      end

    keys = ["icon", "block", "terrainDamage", "nonprompt_icon", "check_robot"]

    Map.new(keys, fn key ->
      {key,
       for y <- 0..29 do
         for x <- 0..29 do
           Map.fetch!(generated, {x, y}) |> Map.fetch!(key)
         end
       end}
    end)
  end

  # ---- helpers ----

  defp a(name), do: Map.fetch!(@ansi, name)

  defp grid(width, height, fun) do
    for y <- 0..(height - 1) do
      for x <- 0..(width - 1), do: fun.(x, y)
    end
  end

  defp chunk_rows(values, width), do: Enum.chunk_every(values, width)

  defp crop(rows, height, width) do
    rows
    |> Enum.take(height)
    |> Enum.map(fn row -> row |> Enum.take(width) |> pad_row(width) end)
    |> pad_rows(height, width)
  end

  defp pad_row(row, width), do: row ++ List.duplicate(nil, width - length(row))

  defp pad_rows(rows, height, width),
    do: rows ++ List.duplicate(List.duplicate(nil, width), height - length(rows))

  defp at(rows, x, y) do
    rows |> Enum.at(y, []) |> Enum.at(x)
  end
end
