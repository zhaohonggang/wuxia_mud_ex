defmodule Kantele.Character.MoreCommand do
  @moduledoc """
  LPC `cmds/wiz/more.c` 等价命令。

  分页方式查阅文件内容（EX 暂简化为一次性输出全文，与 `cat` 等价）。
  文件路径相对于当前 cwd（存于角色 meta temp 的 `"wiz/cwd"`，缺省 `"."`）。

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
        |> render(CommandView, "text", %{text: "指令格式：more <档案名>\n"})

      true ->
        meta = conn.character.meta
        base = PlayerMeta.get_temp(meta, @cwd_key) || "."
        file = Path.expand(String.trim(arg), base)

        cond do
          not File.regular?(file) ->
            conn
            |> render(CommandView, "text", %{text: "没有这个档案。\n"})

          true ->
            content = File.read!(file)

            conn
            |> render(CommandView, "text", %{text: content})
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
