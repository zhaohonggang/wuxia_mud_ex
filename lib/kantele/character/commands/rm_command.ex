defmodule Kantele.Character.RmCommand do
  @moduledoc """
  LPC `cmds/wiz/rm.c` 等价命令。

  删除某个档案或目录。`-R` 参数可递归删除非空目录（仅管理员）。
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
        |> render(CommandView, "text", %{text: "指令格式：rm [-R] 档案名\n"})

      true ->
        {recursive, target} = parse_arg(String.trim(arg))

        cond do
          recursive and not admin?(conn) ->
            conn
            |> render(CommandView, "text", %{text: "只有管理员才能使用 -R 参数。\n"})

          true ->
            meta = conn.character.meta
            base = PlayerMeta.get_temp(meta, @cwd_key) || "."
            path = Path.expand(target, base)

            rm_path(conn, path, recursive)
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp parse_arg(arg) do
    case String.split(arg, " ", parts: 2) do
      ["-R", rest] -> {true, rest}
      _ -> {false, arg}
    end
  end

  defp rm_path(conn, path, recursive) do
    cond do
      not File.exists?(path) ->
        conn
        |> render(CommandView, "text", %{text: "没有这个文件。\n"})

      recursive ->
        case File.rm_rf(path) do
          :ok ->
            conn
            |> render(CommandView, "text", %{text: "删除目录(#{path})。\n"})

          {:error, _reason} ->
            conn
            |> render(CommandView, "text", %{text: "你没有删除该目录的权限。\n"})
        end

      true ->
        case File.rm(path) do
          :ok ->
            conn
            |> render(CommandView, "text", %{text: "成功的删除了文件(#{path})。\n"})

          {:error, :eisdir} ->
            conn
            |> render(CommandView, "text", %{text: "请使用 -R 参数删除目录。\n"})

          {:error, _reason} ->
            conn
            |> render(CommandView, "text", %{text: "你没有删除该文件的权限。\n"})
        end
    end
  end
end
