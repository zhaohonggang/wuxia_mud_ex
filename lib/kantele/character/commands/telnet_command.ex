defmodule Kantele.Character.TelnetCommand do
  @moduledoc """
  LPC `cmds/adm/telnet.c` 等价命令。

  连接另一服务器：`telnet <MUD> | <主机地址> [<目的端口>]`；
  需要 admin 授权（Access.adminp/1，对应 LPC SECURITY_D->valid_grant(me, "(admin)")）。

  EX 端暂无 LPC 的 telnet 网络连接机制（/shadow/telnet、DNS_MASTER 查询等），此处提供命令入口、
  权限门控与帮助文本，底层连接逻辑留待后续补齐。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView

  defp admin?(conn), do: Access.adminp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有管理员的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not admin?(conn) ->
        deny(conn)

      arg == "" ->
        conn
        |> render(
          CommandView,
          "text",
          %{
            text:
              "你要连接哪里？\n" <>
                "指令格式：telnet <MUD> | <主机地址> [<目的端口>]\n" <>
                "EX 暂无 telnet 连接机制（LPC cmds/adm/telnet.c），\n" <>
                "此为等价占位，底层逻辑留待后续补齐。\n"
          }
        )

      true ->
        conn
        |> render(
          CommandView,
          "text",
          %{
            text:
              "尝试连接 #{arg}（EX 占位，底层 telnet 连接逻辑留待后续补齐）。\n"
          }
        )
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
