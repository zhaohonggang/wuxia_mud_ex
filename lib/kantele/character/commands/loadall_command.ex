defmodule Kantele.Character.LoadallCommand do
  @moduledoc """
  LPC `cmds/adm/loadall.c` 等价命令。

  递归遍历指定目录下的全部 `.ex` 源码文件，逐文件语法检查，
  用于查找所有可能的编译错误。默认遍历 `lib/`，也可指定子目录。

  权限：arch 及以上（Access.archwizp/1）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView

  @default_dir "lib/"
  @ext ".ex"

  defp arch?(conn), do: Access.archwizp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有巫师的权限。\n"})
  end

  def run(conn, params) do
    cond do
      not arch?(conn) ->
        deny(conn)

      true ->
        dir = @default_dir

        {text, _count} = loadall(dir, 0)

        conn
        |> render(CommandView, "text", %{text: text})
    end
  end

  # ---- 递归遍历与语法检查 ----

  defp loadall(dir, indent) do
    dir = ensure_trailing_slash(dir)

    case File.ls!(dir) do
      [] ->
        {spaces(indent) <> "check dir #{dir} is empty ^_^\n", 0}

      entries ->
        dir_text = spaces(indent) <> "check dir #{dir}\n"

        {text, files_count} =
          entries
          |> Enum.sort()
          |> Enum.map(fn entry ->
            full_path = Path.join(dir, entry)
            process_entry(full_path, indent + 2)
          end)
          |> Enum.reduce({[], 0}, fn {text, count}, {acc, total} ->
            {[text | acc], total + count}
          end)
          |> then(fn {parts, total} ->
            {Enum.reverse(parts) |> Enum.join(""), total}
          end)

        {dir_text <> text <> spaces(indent) <> "check dir #{dir} is ok ^_^\n", 1 + files_count}
    end
  end

  defp process_entry(full_path, indent) do
    stat = File.stat!(full_path)

    cond do
      stat.type == :directory ->
        entry = Path.basename(full_path)

        if entry in [".", ".."] do
          {"", 0}
        else
          loadall(full_path, indent)
        end

      stat.type == :regular ->
        if Path.extname(full_path) == @ext do
          check_file(full_path, indent)
        else
          {"", 0}
        end

      true ->
        {"", 0}
    end
  end

  defp check_file(path, indent) do
    try do
      content = File.read!(path)

      Code.string_to_quoted!(content)

      {spaces(indent) <> "  check : #{path} ok\n", 1}
    rescue
      exception ->
        {spaces(indent) <> "  check : #{path} FAIL (#{Exception.message(exception)})\n", 1}
    end
  end

  defp ensure_trailing_slash(dir) do
    dir = String.trim(dir)

    if String.ends_with?(dir, "/") do
      dir
    else
      dir <> "/"
    end
  end

  defp spaces(n) when is_integer(n) and n >= 0 do
    String.duplicate("  ", n)
  end
end
