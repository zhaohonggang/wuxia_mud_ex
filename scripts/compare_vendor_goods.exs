# 比较 LPC 和 EX 端 NPC 货物
# 用法：mix run --no-start scripts/compare_vendor_goods.exs

defmodule VendorGoodsCompare do
  @lpc_root "C:/files/git/mud"
  @ex_root "C:/files/git/wuxia_mud_ex/data/world"

  def run() do
    IO.puts("=== 读取 LPC 端 vendor_goods ===")
    lpc = collect_lpc_goods()
    IO.puts("LPC 带 vendor_goods 的 NPC 文件数：#{length(lpc)}")

    IO.puts("\n=== 读取 EX 端 goods ===")
    ex = collect_ex_goods()
    IO.puts("EX 带 goods 的 NPC 数量：#{length(ex)}")

    IO.puts("\n=== 比较结果 ===")
    compare(lpc, ex)
  end

  # ---- LPC 端 ----

  def collect_lpc_goods() do
    files = File.read!("/tmp/lpc_vendor_files.txt")
    |> String.split("\n")
    |> Enum.reject(&(&1 == ""))

    Enum.map(files, fn rel ->
      f = Path.join(@lpc_root, rel)
      content = File.read!(f)
      name = extract_lpc_name(content)
      goods = extract_lpc_vendor_goods(content)
      zone = String.split(rel, "/") |> hd()
      %{
        file: rel,
        zone: zone,
        name: name,
        goods: goods
      }
    end)
    |> Enum.sort_by(& &1.file)
  end

  defp extract_lpc_name(content) do
    case Regex.run(~r/set_name\("([^"]+)"/, content) do
      nil -> "unknown"
      [_, name] -> name
    end
  end

  defp extract_lpc_vendor_goods(content) do
    case Regex.run(~r/vendor_goods\s*\(\s*\{/, content) do
      nil -> []
      _ ->
        rest = content
        |> String.split("vendor_goods", parts: 2)
        |> Enum.at(1)
        |> String.split("{", parts: 2)
        |> Enum.at(1)

        extract_balanced(rest, 1, "")
        |> extract_quoted_paths()
    end
  end

  defp extract_balanced(str, depth, acc) do
    chars = to_char_list(str)
    {final_depth, final_acc} =
      Enum.reduce(chars, {depth, acc}, fn c, {d, a} ->
        cond do
          d == 0 -> {d, a}
          c == ?{ -> {d + 1, a ++ [c]}
          c == ?} -> {d - 1, a ++ [c]}
          true -> {d, a ++ [c]}
        end
      end)

    List.to_string(final_acc)
  end

  defp extract_quoted_paths(block) do
    block
    |> String.split("\n")
    |> Enum.map(fn line ->
      case Regex.run(~r/"([^"]+)"/, line) do
        nil -> nil
        [_, path] -> path
      end
    end)
    |> Enum.reject(&is_nil/1)
  end

  # ---- EX 端 ----

  def collect_ex_goods() do
    ucl_files = Path.wildcard(Path.join(@ex_root, "*.ucl"))

    Enum.map(ucl_files, fn ucl_file ->
      zone = Path.basename(ucl_file, ".ucl")
      content = File.read!(ucl_file)

      chars = extract_ucl_characters_with_goods(content)

      Enum.map(chars, fn {char_name, goods} ->
        %{
          zone: zone,
          file: Path.basename(ucl_file),
          name: char_name,
          goods: goods
        }
      end)
    end)
    |> List.flatten()
    |> Enum.filter(fn e -> length(e.goods) > 0 end)
    |> Enum.sort_by(& &1.zone)
  end

  defp extract_ucl_characters_with_goods(content) do
    parts = String.split(content, "characters \"", parts: 2000)
    Enum.drop(parts, 1)
    |> Enum.flat_map(fn part ->
      [char_name, rest] = String.split(part, "\"", parts: 2)
      block = extract_char_block(rest)
      goods = extract_goods_from_block(block)
      if length(goods) > 0 do
        [{char_name, goods}]
      else
        []
      end
    end)
  end

  defp extract_char_block(rest) do
    {start_pos, _} = :binary.match(rest, "{")
    str = String.slice(rest, start_pos + 1..-1)
    extract_balanced(str, 1, "")
  end

  defp extract_goods_from_block(block) do
    case Regex.run(~r/goods\s*=\s*\[(.*?)\]/s, block) do
      nil -> []
      [_all, goods_content] ->
        goods_content
        |> String.split("\n")
        |> Enum.map(fn line ->
          case Regex.run(~r/\{ id = "([^"]+)" \}/, line) do
            nil -> nil
            [_, id] -> id
          end
        end)
        |> Enum.reject(&is_nil/1)
    end
  end

  # ---- 比较 ----

  def compare(lpc, ex) do
    ex_index = Enum.group_by(ex, fn e -> {e.zone, e.name} end)

    missing_in_ex = []
    mismatches = []
    matched = 0

    Enum.each(lpc, fn lpc_npc ->
      key = {lpc_npc.zone, lpc_npc.name}
      ex_matches = Map.get(ex_index, key, [])

      if ex_matches == [] do
        name_matches = Enum.filter(ex, fn e -> e.name == lpc_npc.name end)
        if name_matches == [] do
          missing_in_ex = [lpc_npc | missing_in_ex]
        else
          matched = matched + 1
          Enum.each(name_matches, fn ex_npc ->
            diff = goods_diff(lpc_npc, ex_npc)
            if diff != nil do
              mismatches = [diff | mismatches]
            end
          end)
        end
      else
        matched = matched + 1
        Enum.each(ex_matches, fn ex_npc ->
          diff = goods_diff(lpc_npc, ex_npc)
          if diff != nil do
            mismatches = [diff | mismatches]
          end
        end)
      end
    end)

    IO.puts("匹配成功的 NPC：#{matched}")
    IO.puts("LPC 有但 EX 无的 NPC：#{length(missing_in_ex)}")
    IO.puts("货物不一致的 NPC：#{length(mismatches)}")

    if missing_in_ex != [] do
      IO.puts("\n--- LPC 有但 EX 无的 NPC (#{length(missing_in_ex)}) ---")
      Enum.sort_by(missing_in_ex, & &1.file)
      |> Enum.each(fn n ->
        IO.puts("  #{n.file} (#{n.name}) [#{n.zone}]: #{Enum.join(n.goods, ", ")}")
      end)
    end

    if mismatches != [] do
      IO.puts("\n--- 货物不一致的 NPC (#{length(mismatches)}) ---")
      Enum.sort_by(mismatches, fn m -> m.lpc_file end)
      |> Enum.each(fn m ->
        IO.puts("\n  LPC: #{m.lpc_file} (#{m.lpc_name}) [#{m.lpc_zone}]")
        IO.puts("  EX:  #{m.ex_zone}/#{m.ex_file} (#{m.ex_name})")
        if m.lpc_only != [] and length(m.lpc_only) > 0 do
          IO.puts("    LPC 独有 (#{length(m.lpc_only)}): #{Enum.join(m.lpc_only, ", ")}")
        end
        if m.ex_only != [] and length(m.ex_only) > 0 do
          IO.puts("    EX 独有 (#{length(m.ex_only)}): #{Enum.join(m.ex_only, ", ")}")
        end
      end)
    end
  end

  defp goods_diff(lpc_npc, ex_npc) do
    lpc_set = MapSet.new(lpc_npc.goods)
    ex_set = MapSet.new(ex_npc.goods)

    if lpc_set != ex_set do
      %{
        lpc_file: lpc_npc.file,
        lpc_zone: lpc_npc.zone,
        lpc_name: lpc_npc.name,
        ex_zone: ex_npc.zone,
        ex_file: ex_npc.file,
        ex_name: ex_npc.name,
        lpc_only: MapSet.to_list(MapSet.difference(lpc_set, ex_set)),
        ex_only: MapSet.to_list(MapSet.difference(ex_set, lpc_set))
      }
    else
      nil
    end
  end
end

VendorGoodsCompare.run()