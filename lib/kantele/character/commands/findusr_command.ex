defmodule Kantele.Character.FindusrCommand do
  @moduledoc """
  LPC `cmds/arch/findusr.c` 等价命令。

  查找内存中的玩家对象：`findusr <某人>`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg → 提示 "argument error!\n"
  3. 有 arg → 调用 find_player(arg) 查找在线玩家对象，显示 uid/euid；若有 link_ob 也显示
  4. 未找到 → 输出 "咦... 没有这个人呀?\n"

  EX 端：
  1. EX 暂无 findusr 在线玩家对象查找机制（LPC cmds/arch/findusr.c），此处提供命令入口、
     权限门控与占位输出，底层 Presence / 在线角色对象查找逻辑留待后续补齐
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
          text:
            "EX 暂无 findusr 在线玩家对象查找机制（LPC cmds/arch/findusr.c）。\n" <>
              "底层 Presence / 在线角色对象查找逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
