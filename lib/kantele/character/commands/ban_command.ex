defmodule Kantele.Character.BanCommand do
  @moduledoc """
  LPC `cmds/arch/ban.c` 等价命令。

  IP 封禁管理：`ban` / `ban + <site>` / `ban - <site>`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg：BAN_D->print()，列出所有被封禁的 site
  3. `+ site`：验证 site 为 IP 地址或 C 类网段(?.?.?.*)，BAN_D->add_site(site)，输出 "Ok.\n"
  4. `- site`：BAN_D->remove_site(site)
  5. 其他：提示 "指令格式：ban [+|- site]\n"

  EX 端：
  1. EX 暂无 BAN_D 封禁系统（LPC cmds/arch/ban.c），此处提供命令入口、
     权限门控与占位输出，底层封禁逻辑留待后续补齐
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
          text: "EX 暂无 ban 封禁列表机制（LPC cmds/arch/ban.c）。\n" <> "底层 BAN_D 逻辑留待后续补齐。\n"
        })

      true ->
        parts = String.split(arg)

        cond do
          hd(parts) == "+" ->
            conn
            |> render(CommandView, "text", %{
              text: "EX 暂无 ban 添加封禁机制（LPC cmds/arch/ban.c）。\n" <> "底层 BAN_D 逻辑留待后续补齐。\n"
            })

          hd(parts) == "-" ->
            conn
            |> render(CommandView, "text", %{
              text: "EX 暂无 ban 移除封禁机制（LPC cmds/arch/ban.c）。\n" <> "底层 BAN_D 逻辑留待后续补齐。\n"
            })

          true ->
            conn
            |> render(CommandView, "text", %{text: "指令格式：ban [+|- site]\n"})
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
