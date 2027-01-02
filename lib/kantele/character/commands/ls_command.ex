defmodule Kantele.Character.LsCommand do
  @moduledoc """
  LPC `cmds/wiz/ls.c` 等价命令。

  列出目录下的子目录及文件，支持 `-l` 详细模式。不带路径时列出当前 cwd。
  cwd 存于角色 meta temp 的 `"wiz/cwd"`，缺省为项目根 `"."`。

  权限：巫师及以上（Access.wizardp/1）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta

  @cwd_key "wiz/cwd"

  defp wizard?(conn), do: Access.wizardp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有巫师的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not wizard?(conn) ->
        deny(conn)

      true ->
        {opt_l, target} = parse_arg(arg || "")

        meta = conn.character.meta
        base = PlayerMeta.get_temp(meta, @cwd_key) || "."
        dir = if target == "", do: base, else: target
        resolved = Path.expand(dir, base)

        list_dir(conn, resolved, opt_l)
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  # ---- 参数解析：可选 -l 与路径 ----

  defp parse_arg(arg) do
    cond do
      String.contains?(arg, "-l") ->
        {true, String.replace(arg, "-l", "") |> String.trim()}

      true ->
        {false, String.trim(arg)}
    end
  end

  # ---- 目录列表 ----

  defp list_dir(conn, resolved, opt_l) do
    cond do
      not File.dir?(resolved) ->
        conn
        |> render(CommandView, "text", %{text: "没有这个目录(#{resolved})。\n"})

      true ->
        entries =
          File.ls!(resolved)
          |> Enum.sort()

        {text, _} = build_list(resolved, entries, opt_l)

        conn
        |> render(CommandView, "text", %{text: text})
    end
  end

  defp build_list(_dir, [], _opt_l) do
    {"目录是空的。\n", 0}
  end

  defp build_list(dir, entries, false) do
    text = "目录：#{dir}\n"
    {text <> Enum.join(entries, "  ") <> "\n", length(entries)}
  end

  defp build_list(dir, entries, true) do
    lines =
      entries
      |> Enum.map(fn entry ->
        full = Path.join(dir, entry)
        stat = File.stat!(full)
        size = if stat.type == :directory, do: "<dir>", else: Integer.to_string(stat.size)
        {{y, mo, d}, {h, mi, s}} = stat.mtime
        modified = "#{y}-#{mo}-#{d} #{h}:#{mi}:#{s}"
        "  #{entry}  #{size}  --------  #{modified}\n"
      end)
      |> Enum.join()

    {"目录：#{dir}\n  NAME            SIZE     LOADING   MODIFIED TIME\n" <> lines, length(entries)}
  end
end
