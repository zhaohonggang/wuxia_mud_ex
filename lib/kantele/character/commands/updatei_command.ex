defmodule Kantele.Character.UpdateiCommand do
  @moduledoc """
  LPC `cmds/adm/updatei.c` 等价命令。

  更新某个档案和所有继承该档案的对象：`updatei <档案名> [-c] [-d] [-f]`；
  需要 admin 授权（Access.adminp/1，对应 LPC SECURITY_D->valid_grant(me, "(admin)")）。
  -c 编译所有继承对象；-d 详细模式；-f 强制编译超过 1024 个文件。

  EX 端暂无 LPC 的档案编译与继承对象更新机制（load_object/inherit_list/destruct 等），此处提供命令入口、
  权限门控与帮助文本，底层更新逻辑留待后续补齐。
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
              "你必须指明想编辑的继承的根档案路径名。\n" <>
                "指令格式：updatei <档案名> [-c] [-d] [-f]\n" <>
                "EX 暂无 updatei 档案编译机制（LPC cmds/adm/updatei.c），\n" <>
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
              "开始更新 #{arg} 及其继承对象（EX 占位，底层编译逻辑留待后续补齐）。\n"
          }
        )
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
