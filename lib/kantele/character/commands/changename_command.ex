defmodule Kantele.Character.ChangenameCommand do
  @moduledoc """
  LPC `cmds/arch/changename.c` 等价命令。

  修改玩家中文名：`changename [-f] <玩家ID> <新名字>`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg：提示 "你要修改哪一个玩家的中文名字？\n"
  3. 解析 -f 强制标志
  4. arg 为 "<玩家ID> <新名字>"：find_player 定位玩家，LOGIN_D->check_legal_name 检查名字合法性，
     NAME_D->change_name 执行改名，输出结果
  5. 否则提示 "格式：changename [-f] <玩家ID> <新名字>\n"

  EX 端：
  1. EX 暂无 NAME_D / LOGIN_D 改名机制（LPC cmds/arch/changename.c），此处提供命令入口、
     权限门控与占位输出，底层改名逻辑留待后续补齐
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
        |> render(CommandView, "text", %{text: "你要修改哪一个玩家的中文名字？\n"})

      true ->
        parts = String.split(arg)

        cond do
          "-f" in parts ->
            conn
            |> render(CommandView, "text", %{
              text:
                "EX 暂无 changename 强制改名机制（LPC cmds/arch/changename.c）。\n" <>
                  "底层 NAME_D 逻辑留待后续补齐。\n"
            })

          length(parts) == 2 ->
            conn
            |> render(CommandView, "text", %{
              text:
                "EX 暂无 changename 改名机制（LPC cmds/arch/changename.c）。\n" <> "底层 NAME_D 逻辑留待后续补齐。\n"
            })

          true ->
            conn
            |> render(CommandView, "text", %{text: "格式：changename [-f] <玩家ID> <新名字>\n"})
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
