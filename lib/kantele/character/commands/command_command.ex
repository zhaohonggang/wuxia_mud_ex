defmodule Kantele.Character.CommandCommand do
  @moduledoc """
  LPC `cmds/chat/command.c` 等价命令。

  强制执行指令：`command <指令>`；
  需要 admin 授权（Access.adminp/1，对应 LPC SECURITY_D->valid_grant(me, "(admin)")，
  LPC 源码中实际要求 is_root(previous_object())，EX 端用 admin 作为最高权限等价）。

  EX 端暂无 LPC 的强制执行机制（force_me 等），此处提供命令入口、
  权限门控与帮助文本，底层执行逻辑留待后续补齐。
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
              "指令格式：command <指令>\n" <>
                "EX 暂无 command 强制执行机制（LPC cmds/chat/command.c），\n" <>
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
              "强制执行 #{arg}（EX 占位，底层执行逻辑留待后续补齐）。\n"
          }
        )
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
