# 提取 LPC 端 vendor_goods（纯文本输出，无依赖）
# 用法：elixir scripts/extract_lpc_goods.exs > /tmp/lpc_goods.txt

defmodule ExtractLPC do
  @lpc_root "C:/files/git/mud"

  def run() do
    files = File.read!("lpc_vendor_files.txt")
    |> String.split("\n")
    |> Enum.reject(&(&1 == ""))

    Enum.each(files, fn rel ->
      f = Path.join(@lpc_root, rel)
      content = File.read!(f)
      name = extract_name(content)
      goods = extract_goods(content)
      zone = String.split(rel, "/") |> hd()
      IO.puts("LPC\t#{zone}\t#{rel}\t#{name}\t#{Enum.join(goods, "|")}")
    end)
  end

  defp extract_name(content) do
    case Regex.run(~r/set_name\("([^"]+)"/, content) do
      nil -> "unknown"
      [_, name] -> name
    end
  end

  defp extract_goods(content) do
    case Regex.run(~r/vendor_goods.*\(\s*\{/, content) do
      nil -> []
      _ ->
        rest = content
        |> String.split("vendor_goods", parts: 2)
        |> Enum.at(1)
        |> String.split("{", parts: 2)
        |> Enum.at(1)

        balanced = extract_balanced(rest, 1, [])
        extract_paths(balanced)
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

  defp extract_paths(block) do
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
end

ExtractLPC.run()