defmodule Kantele.Character.EfunCommand do
  @moduledoc """
  LPC `cmds/test/efun.c` 等价命令。

  efun 测试：`efun`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 执行 efun 测试操作

  EX 端：
  1. EX 暂无 efun 测试机制（LPC cmds/test/efun.c），此处提供命令入口、
     权限门控与占位输出，底层 efun 测试逻辑留待后续补齐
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
            "EX 暂无 efun 测试机制（LPC cmds/test/efun.c）。\n" <> "底层 efun 测试逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
