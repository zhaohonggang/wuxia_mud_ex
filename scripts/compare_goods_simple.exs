# 对比 LPC 和 EX 端 NPC 货物（按文件名匹配）
# 用法：elixir scripts/compare_goods_simple.exs

defmodule CompareGoods do
  def run() do
    lpc = parse_lpc("lpc_goods.txt")
    ex = parse_ex("ex_goods.txt")

    IO.puts("LPC 带 goods 的 NPC: #{length(lpc)}")
    IO.puts("EX 带 goods 的 NPC: #{length(ex)}")

    # 按 EX 的 {zone, name} 建立索引
    ex_by_key =
      ex
      |> Enum.group_by(fn e -> {e.zone, e.name} end)

    {matched, missing_in_ex, mismatches} =
      Enum.reduce(lpc, {0, [], []}, fn l, {m, miss, mis} ->
        # LPC 文件名（不带路径和 .c）
        lpc_base =
          l.file
          |> String.split("/")
          |> List.last()
          |> String.replace_suffix(".c", "")

        key = {l.zone, lpc_base}
        ex_matches = Map.get(ex_by_key, key, [])

        if ex_matches == [] do
          {m, [l | miss], mis}
        else
          Enum.reduce(ex_matches, {m, miss, mis}, fn e, {m2, miss2, mis2} ->
            lpc_set = MapSet.new(normalize_lpc_goods(l.goods, l.zone))
            ex_set = MapSet.new(normalize_ex_goods(e.goods, e.zone))

            if lpc_set != ex_set do
              diff = %{
                lpc_name: l.name,
                lpc_zone: l.zone,
                lpc_file: l.file,
                ex_name: e.name,
                ex_zone: e.zone,
                ex_file: e.file,
                lpc_only: MapSet.to_list(MapSet.difference(lpc_set, ex_set)),
                ex_only: MapSet.to_list(MapSet.difference(ex_set, lpc_set))
              }
              {m2 + 1, miss2, [diff | mis2]}
            else
              {m2 + 1, miss2, mis2}
            end
          end)
        end
      end)

    IO.puts("\n匹配成功: #{matched}")
    IO.puts("LPC 有但 EX 无: #{length(missing_in_ex)}")
    IO.puts("货物不一致: #{length(mismatches)}")

    if missing_in_ex != [] do
      IO.puts("\n--- LPC 有但 EX 无的 NPC (#{length(missing_in_ex)}) ---")
      Enum.sort_by(missing_in_ex, & &1.file)
      |> Enum.each(fn m ->
        IO.puts("  #{m.file} (#{m.name}) [#{m.zone}]: #{Enum.join(m.goods, ", ")}")
      end)
    end

    if mismatches != [] do
      IO.puts("\n--- 货物不一致的 NPC (#{length(mismatches)}) ---")
      Enum.sort_by(mismatches, fn m -> m.lpc_file end)
      |> Enum.each(fn m ->
        IO.puts("\n  #{m.lpc_name} (#{m.lpc_zone})")
        IO.puts("    LPC: #{m.lpc_file}")
        IO.puts("    EX:  #{m.ex_zone}/#{m.ex_file} (#{m.ex_name})")
        if m.lpc_only != [] and length(m.lpc_only) > 0 do
          IO.puts("    LPC 独有 (#{length(m.lpc_only)}): #{Enum.join(m.lpc_only, ", ")}")
        end
        if m.ex_only != [] and length(m.ex_only) > 0 do
          IO.puts("    EX 独有 (#{length(m.ex_only)}): #{Enum.join(m.ex_only, ", ")}")
        end
      end)
    end
  end

  defp parse_lpc(path) do
    File.read!(path)
    |> String.split("\n")
    |> Enum.reject(&(&1 == ""))
    |> Enum.filter(fn line -> String.starts_with?(line, "LPC\t") end)
    |> Enum.map(fn line ->
      [_tag, _zone, file, name, goods_str] = String.split(line, "\t")
      # 修正 zone：LPC 路径 d/<zone>/npc/xxx.c → zone 是第二个组件
      zone = String.split(file, "/") |> Enum.at(1)
      goods = if goods_str == "" or is_nil(goods_str), do: [], else: String.split(goods_str, "|")
      %{
        zone: zone,
        file: file,
        name: name,
        goods: goods
      }
    end)
  end

  defp parse_ex(path) do
    File.read!(path)
    |> String.split("\n")
    |> Enum.reject(&(&1 == ""))
    |> Enum.filter(fn line -> String.starts_with?(line, "EX\t") end)
    |> Enum.map(fn line ->
      [_tag, zone, file, name, goods_str] = String.split(line, "\t")
      goods = if goods_str == "" or is_nil(goods_str), do: [], else: String.split(goods_str, "|")
      %{
        zone: zone,
        file: file,
        name: name,
        goods: goods
      }
    end)
  end

  defp normalize_lpc_goods(goods, _zone) do
    Enum.map(goods, fn g ->
      cond do
        String.starts_with?(g, "/clone/") ->
          g
          |> String.split("/")
          |> List.last()
          |> normalize_name()

        String.starts_with?(g, "/d/") ->
          g
          |> String.split("/")
          |> List.last()
          |> normalize_name()

        String.starts_with?(g, "__DIR__") ->
          case Regex.run(~r/__DIR__"([^"]+)"/, g) do
            nil -> g
            [_, inner] ->
              inner
              |> String.split("/")
              |> List.last()
              |> normalize_name()
          end

        true ->
          # 相对路径如 obj/stick, cloth/belt 等
          g
          |> String.split("/")
          |> List.last()
          |> normalize_name()
      end
    end)
  end

  defp normalize_ex_goods(goods, _zone) do
    Enum.map(goods, fn g ->
      case Regex.run(~r/items\.([^\.]+)\.id/, g) do
        nil -> g
        [_, item] -> normalize_name(item)
      end
    end)
  end

  defp normalize_name(name) do
    name
    |> String.replace_suffix(".c", "")
    |> String.replace("-", "_")
    |> String.downcase()
  end
end

CompareGoods.run()