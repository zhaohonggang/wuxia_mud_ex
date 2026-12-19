defmodule Kantele.Character.RinemoteCommand do
  @moduledoc """
  LPC `cmds/adm/rinemote.c` 等价命令。

  远程表情命令：向指定玩家或房间发送远程表情。`rinemote <目标> <表情>`；
  需要 admin 授权（Access.adminp/1，对应 LPC SECURITY_D->valid_grant(me, "(admin)")）。

  EX 端暂无 LPC 的远程表情广播机制，此处提供命令入口、权限门控与帮助文本，
  底层广播逻辑留待后续补齐。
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
              "指令格式：rinemote <目标> <表情>\n" <>
                "EX 暂无 rinemote 远程广播机制（LPC cmds/adm/rinemote.c），\n" <>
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
              "远程表情已发送至 #{arg}（EX 占位，底层广播逻辑留待后续补齐）。\n"
          }
        )
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
