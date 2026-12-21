defmodule Kantele.Character.FindCommand do
  @moduledoc """
  LPC `cmds/arch/find.c` 等价命令。

  在目录中查找文件或内容：`find <文件名|内容> in <目录名|文件名> [-c]`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg → 提示 "指令格式：find <文件名|内容> in <目录名|文件名> [-c]\n"
  3. `<file> in <dir>`：在目录及子目录中查找文件名匹配的文件
  4. `<file> in <dir> -c`：在目录下查找包含指定内容的文件
  5. `<file> in <file>`：在指定文件中查找包含指定内容的行

  EX 端：
  1. EX 暂无 find 文件系统查找机制（LPC cmds/arch/find.c），此处提供命令入口、
     权限门控与占位输出，底层文件系统遍历 / 文件内容读取逻辑留待后续补齐
  2. 权限：架构师及以上（Access.archwizp/1）
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView

  defp arch?(conn), do: Access.archwizp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有架构师的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not arch?(conn) ->
        deny(conn)

      true ->
        conn
        |> render(CommandView, "text", %{
          text: "EX 暂无 find 文件系统查找机制（LPC cmds/arch/find.c）。\n" <> "底层文件系统遍历 / 文件内容读取逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
