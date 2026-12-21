defmodule Kantele.Character.BoardCommand do
  @moduledoc """
  LPC `cmds/arch/board.c` 等价命令。

  留言板管理：`board` / `board <n>`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg：读取 /clone/board/ 目录下所有留言板，列出编号和名称，提示 "用 board n 去看你想看的留言板。\n"
  3. 有 arg（数字 n）：跳转到第 n 个留言板的位置

  EX 端：
  1. EX 暂无 /clone/board/ 留言板系统（LPC cmds/arch/board.c），此处提供命令入口、
     权限门控与占位输出，底层留言板逻辑留待后续补齐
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
        |> render(CommandView, "text", %{
          text: "EX 暂无 board 留言板列表机制（LPC cmds/arch/board.c）。\n" <> "底层留言板逻辑留待后续补齐。\n"
        })

      true ->
        conn
        |> render(CommandView, "text", %{
          text: "EX 暂无 board 跳转留言板机制（LPC cmds/arch/board.c）。\n" <> "底层留言板逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
