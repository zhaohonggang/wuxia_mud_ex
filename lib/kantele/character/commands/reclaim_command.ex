defmodule Kantele.Character.ReclaimCommand do
  @moduledoc """
  LPC `cmds/adm/reclaim.c` 等价命令。

  查阅所有对象，清除那些不应继续保存在内存中的对象。
  `reclaim`；需要 admin 授权（Access.adminp/1，对应 LPC
  SECURITY_D->valid_grant(me, "(admin)")）。

  EX 端暂无 LPC 的 reclaim_objects() 对象清理机制，此处提供命令入口、
  权限门控与帮助文本，底层清理逻辑留待后续补齐。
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

      true ->
        conn
        |> render(
          CommandView,
          "text",
          %{
            text:
              "Total 0 objects has been cleaned.\n" <>
                "EX 暂无 reclaim 对象清理机制（LPC 的 reclaim_objects()），\n" <>
                "此为等价占位，底层逻辑留待后续补齐。\n"
          }
        )
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
