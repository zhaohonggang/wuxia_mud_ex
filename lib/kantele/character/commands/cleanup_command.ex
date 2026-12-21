defmodule Kantele.Character.CleanupCommand do
  @moduledoc """
  LPC `cmds/arch/cleanup.c` 等价命令。

  清理对象：`cleanup <档名>`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg：提示 "指令格式：cleanup <档名>\n"
  3. 解析路径，children(str) 获取该档名的所有对象
  4. 调用 clean_up()，销毁无环境的 clone 对象
  5. 输出 "清除 N 个对象。\n"

  EX 端：
  1. EX 暂无 children/clean_up/destruct 对象清理机制（LPC cmds/arch/cleanup.c），此处提供命令入口、
     权限门控与占位输出，底层对象清理逻辑留待后续补齐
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
        |> render(CommandView, "text", %{text: "指令格式：cleanup <档名>\n"})

      true ->
        conn
        |> render(CommandView, "text", %{
          text:
            "EX 暂无 cleanup 对象清理机制（LPC cmds/arch/cleanup.c）。\n" <>
              "底层 children/clean_up/destruct 逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
