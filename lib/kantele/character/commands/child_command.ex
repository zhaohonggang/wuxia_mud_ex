defmodule Kantele.Character.ChildCommand do
  @moduledoc """
  LPC `cmds/arch/child.c` 等价命令。

  列出文档对象和所有副本：`child [filename]`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg：使用 me->query("cwf")（当前文件），无则提示 "你要查看哪个文件？\n"
  3. 解析路径，确保以 .c 结尾
  4. children(str) 列出该文件的所有派生对象，输出编号、文件名、名字、ID、位置
  5. 无派生对象：输出 "没有找到任何派生对象。\n"

  EX 端：
  1. EX 暂无 children 克隆对象查询机制（LPC cmds/arch/child.c），此处提供命令入口、
     权限门控与占位输出，底层派生对象逻辑留待后续补齐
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

      arg == nil or String.trim(arg) == "" ->
        conn
        |> render(CommandView, "text", %{text: "你要查看哪个文件？\n"})

      true ->
        conn
        |> render(CommandView, "text", %{
          text: "EX 暂无 child 派生对象查询机制（LPC cmds/arch/child.c）。\n" <> "底层 children 逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
