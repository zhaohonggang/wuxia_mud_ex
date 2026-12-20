defmodule Kantele.Character.EditCommand do
  @moduledoc """
  LPC `cmds/wiz/edit.c` 等价命令。

  在线编辑档案：`edit <档名>, edit here`；
  需要巫师授权（Access.wizardp/1，对应 LPC SECURITY_D->valid_grant(me, "(wizard)")）。

  EX 端暂无 LPC 的在线编辑器机制（edit_file/in_edit/log_file 等），此处提供命令入口、
  权限门控与帮助文本，底层编辑逻辑留待后续补齐。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView

  defp wizard?(conn), do: Access.wizardp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有巫师的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not wizard?(conn) ->
        deny(conn)

      arg == "" ->
        conn
        |> render(
          CommandView,
          "text",
          %{
            text:
              "指令格式：edit <档名>, edit here\n" <>
                "EX 暂无 edit 在线编辑机制（LPC cmds/wiz/edit.c），\n" <>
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
              "开始编辑 #{arg}（EX 占位，底层编辑器逻辑留待后续补齐）。\n"
          }
        )
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
