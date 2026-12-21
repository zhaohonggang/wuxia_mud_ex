defmodule Kantele.Character.WhichCommand do
  @moduledoc """
  LPC `cmds/arch/which.c` 等价命令。

  查找命令定义：`which <命令名>`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 查找指定命令的定义位置/文件

  EX 端：
  1. EX 暂无 which 命令查找机制（LPC cmds/arch/which.c），此处提供命令入口、
     权限门控与占位输出，底层命令查找逻辑留待后续补齐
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

  def run(conn, %{"arg" => _arg}) do
    cond do
      not arch?(conn) ->
        deny(conn)

      true ->
        conn
        |> render(CommandView, "text", %{
          text:
            "EX 暂无 which 命令查找机制（LPC cmds/arch/which.c）。\n" <> "底层命令查找逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
