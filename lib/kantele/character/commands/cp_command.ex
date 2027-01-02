defmodule Kantele.Character.CpCommand do
  @moduledoc """
  LPC `cmds/wiz/cp.c` 等价命令。

  复制源文件/目录到目标路径。`-R` 参数可递归复制目录（仅管理员）。
  路径相对于当前 cwd（存于角色 meta temp 的 `"wiz/cwd"`，缺省 `"."`）。

  权限：巫师及以上（Access.wizardp/1）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta

  @cwd_key "wiz/cwd"

  defp wizard?(conn), do: Access.wizardp(conn.character)
  defp admin?(conn), do: Access.adminp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有巫师的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not wizard?(conn) ->
        deny(conn)

      arg == nil or String.trim(arg) == "" ->
        conn
        |> render(CommandView, "text", %{text: "指令格式：cp [-R] <文件|路径名> <目的文件|目的路径名>\n"})

      true ->
        {recursive, src, dst} = parse_args(String.trim(arg))

        cond do
          recursive and not admin?(conn) ->
            conn
            |> render(CommandView, "text", %{text: "只有管理员才能使用 -R 参数。\n"})

          src == nil or dst == nil ->
            conn
            |> render(CommandView, "text", %{text: "格式错误！\n指令格式：cp [-R] <文件|路径名> <目的文件|目的路径名>\n"})

          true ->
            meta = conn.character.meta
            base = PlayerMeta.get_temp(meta, @cwd_key) || "."
            src_path = Path.expand(src, base)
            dst_path = Path.expand(dst, base)

            cp_path(conn, src_path, dst_path, recursive)
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp parse_args(arg) do
    parts = String.split(arg, " ")

    case parts do
      ["-R", src, dst] -> {true, src, dst}
      [src, dst] -> {false, src, dst}
      _ -> {false, nil, nil}
    end
  end

  defp cp_path(conn, src_path, dst_path, recursive) do
    cond do
      not File.exists?(src_path) ->
        conn
        |> render(CommandView, "text", %{text: "没有这个(#{src_path})文件或目录，无法复制。\n"})

      recursive ->
        case File.cp_r(src_path, dst_path) do
          :ok ->
            conn
            |> render(CommandView, "text", %{text: "Ok.\n"})

          {:error, _reason} ->
            conn
            |> render(CommandView, "text", %{text: "你没有足够的读写权利。\n"})
        end

      true ->
        # 如果目标是目录，将源文件复制进目录
        actual_dst =
          if File.dir?(dst_path) do
            src_name = Path.basename(src_path)
            Path.join([dst_path, src_name])
          else
            dst_path
          end

        case File.cp(src_path, actual_dst, preserve: false) do
          :ok ->
            conn
            |> render(CommandView, "text", %{text: "Ok.\n"})

          {:error, _reason} ->
            conn
            |> render(CommandView, "text", %{text: "你没有足够的读写权利。\n"})
        end
    end
  end
end
