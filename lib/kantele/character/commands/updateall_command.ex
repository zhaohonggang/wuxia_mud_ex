defmodule Kantele.Character.UpdateallCommand do
  @moduledoc """
  LPC `cmds/adm/updateall.c` 等价命令。

  批量更新指定路径下全部档案：`updateall <路径名> [1]`；
  需要 admin 授权（Access.adminp/1，对应 LPC SECURITY_D->valid_grant(me, "(admin)")）。
  尾随标志 `1` 表示编译遇到错误不中止。

  EX 端暂无 LPC 的批量文件编译机制（find_object/destruct/call_other 等），此处提供命令入口、
  权限门控与帮助文本，底层编译逻辑留待后续补齐。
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
              "你要重新编译那个路径下档案？\n" <>
                "指令格式：updateall <路径名> [1]\n" <>
                "EX 暂无 updateall 批量编译机制（LPC cmds/adm/updateall.c），\n" <>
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
              "开始更新 #{arg} 下的全部档案（EX 占位，底层编译逻辑留待后续补齐）。\n"
          }
        )
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
