defmodule Kantele.Character.MkdirCommand do
  @moduledoc """
  LPC `cmds/wiz/mkdir.c` 等价命令。

  建立一个子目录。路径相对于当前 cwd（存于角色 meta temp 的 `"wiz/cwd"`，缺省 `"."`）。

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

      arg == nil or String.trim(arg) == "" ->
        conn
        |> render(CommandView, "text", %{text: "指令格式：mkdir <子目录名>\n"})

      true ->
        meta = conn.character.meta
        base = PlayerMeta.get_temp(meta, @cwd_key) || "."
        dir = Path.expand(String.trim(arg), base)

        cond do
          File.dir?(dir) ->
            conn
            |> render(CommandView, "text", %{text: "目录已存在。\n"})

          true ->
            case File.mkdir(dir) do
              :ok ->
                conn
                |> render(CommandView, "text", %{text: "Ok.\n"})

              {:error, reason} ->
                conn
                |> render(CommandView, "text", %{text: "你没有在这里建子目录的权利。\n"})
            end
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
