# 提取 EX 端 NPC goods（纯文本输出，无依赖）
# 用法：elixir scripts/extract_ex_goods.exs > /tmp/ex_goods.txt

defmodule ExtractEX do
  @ex_root "C:/files/git/wuxia_mud_ex/data/world"

  def run() do
    ucl_files = Path.wildcard(Path.join(@ex_root, "*.ucl"))
    |> Enum.sort()

    Enum.each(ucl_files, fn ucl_file ->
      zone = Path.basename(ucl_file, ".ucl")
      content = File.read!(ucl_file)

      chars = extract_characters_with_goods(content)

      Enum.each(chars, fn {char_name, goods} ->
        IO.puts("EX\t#{zone}\t#{Path.basename(ucl_file)}\t#{char_name}\t#{Enum.join(goods, "|")}")
      end)
    end)
  end

  defp extract_characters_with_goods(content) do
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
    case :binary.match(rest, "{") do
      :nomatch -> ""
      {start_pos, _} ->
        str = String.slice(rest, start_pos + 1..-1)
        extract_balanced(str, 1, [])
    end
  end

  defp extract_balanced(str, depth, acc) do
    chars = to_char_list(str)
    {_, final_acc} =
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

  defp extract_goods_from_block(block) do
    case Regex.run(~r/goods\s*=\s*\[(.*?)\]/s, block) do
      nil -> []
      [_all, goods_content] ->
        goods_content
        |> String.split("\n")
        |> Enum.map(fn line ->
          case Regex.run(~r/\{ id = ([^\s}]+) \}/, line) do
            nil -> nil
            [_, id] -> id
          end
        end)
        |> Enum.reject(&is_nil/1)
    end
  end
end

ExtractEX.run()