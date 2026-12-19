defmodule Kantele.Character.CdCommand do
  @moduledoc """
  LPC `cmds/wiz/cd.c` 等价命令。

  将当前参考目录 (cwd) 移至指定子目录；不带参数时回到玩家工作目录。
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
        target = String.trim(arg || "")

        dir =
          if target == "" do
            "."
          else
            target
          end

        resolved = Path.expand(dir, File.cwd!())

        cond do
          not File.dir?(resolved) ->
            conn
            |> render(CommandView, "text", %{text: "没有这个目录。\n"})

          true ->
            meta =
              conn.character.meta
              |> PlayerMeta.put_temp(@cwd_key, resolved)

            new_conn =
              put_character(conn, %{conn.character | meta: meta})

            new_conn
            |> render(CommandView, "text", %{text: "当前目录变更为：#{resolved}\n"})
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
