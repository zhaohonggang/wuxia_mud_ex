defmodule Kantele.Character.AuthCommand do
  @moduledoc """
  LPC `cmds/adm/auth.c` 等价命令。

  查询或设置文件系统安全权限（读取/写入、许可/禁止、缺省/扩展）。
  `auth`；`auth read`；`auth write`；`auth <user>`；`auth <user> -clear`；
  `auth <user> <dir>`；`auth <user> <dir> <can_read|not_read|can_write|not_write|unknow>`。

  权限：管理员（Access.adminp/1，对应 LPC SECURITY_D->valid_grant(me, "(admin)")）。

  EX 端暂无完整 SECURITY_D 文件权限映射系统，此处提供命令入口与帮助文本，
  权限数据留待后续补齐。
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

      arg == nil or String.trim(arg) == "" ->
        conn
        |> render(
          CommandView,
          "text",
          %{
            text:
              "目前文件关于安全的配置信息(青色表示缺省配置)：\n" <>
                "-------------------------- 读取禁止 --------------------------\n" <>
                "没有限制。\n" <>
                "-------------------------- 读取许可 --------------------------\n" <>
                "没有限制。\n" <>
                "-------------------------- 写入禁止 --------------------------\n" <>
                "没有限制。\n" <>
                "-------------------------- 写入许可 --------------------------\n" <>
                "没有限制。\n" <>
                "\n指令格式：auth\n" <>
                "       auth read | write\n" <>
                "       auth <user> | <wizhood> -clear\n" <>
                "       auth <user> | <wizhood> [ <directory> [ can_read | not_read | can_write | not_write | unknow ] ]\n" <>
                "\n（EX 文件安全权限系统尚未建模，此为等价占位）\n"
          }
        )

      true ->
        parts = String.split(String.trim(arg), " ", trim: true)

        cond do
          hd(parts) in ["read", "write"] ->
            conn
            |> render(
              CommandView,
              "text",
              %{
                text:
                  "目前文件关于安全的配置信息中#{hd(parts)}的设置(青色表示缺省配置)：\n" <>
                    "-------------------------- #{hd(parts)}禁止 --------------------------\n" <>
                    "没有限制。\n" <>
                    "-------------------------- #{hd(parts)}许可 --------------------------\n" <>
                    "没有限制。\n" <>
                    "\n（EX 文件安全权限系统尚未建模，此为等价占位）\n"
              }
            )

          length(parts) == 1 ->
            user = hd(parts)

            conn
            |> render(
              CommandView,
              "text",
              %{
                text:
                  "目前关于#{user}的权限(青色表示缺省配置)：\n" <>
                    "-------------------------- 读取禁止 --------------------------\n" <>
                    "没有限制。\n" <>
                    "-------------------------- 读取许可 --------------------------\n" <>
                    "没有限制。\n" <>
                    "-------------------------- 写入禁止 --------------------------\n" <>
                    "没有限制。\n" <>
                    "-------------------------- 写入许可 --------------------------\n" <>
                    "没有限制。\n" <>
                    "\n（EX 文件安全权限系统尚未建模，此为等价占位）\n"
              }
            )

          length(parts) == 2 and hd(tl(parts)) == "-clear" ->
            user = hd(parts)

            conn
            |> render(
              CommandView,
              "text",
              %{
                text:
                  "清除了该用户#{user}所有的访问信息，采用缺省配置。\n" <>
                    "\n（EX 文件安全权限系统尚未建模，此为等价占位）\n"
              }
            )

          length(parts) == 2 ->
            user = hd(parts)
            dir = hd(tl(parts))

            conn
            |> render(
              CommandView,
              "text",
              %{
                text:
                  "#{user}对档案(#{dir})的权限：可读 禁止读取\n" <>
                    "可写\n" <>
                    "\n（EX 文件安全权限系统尚未建模，此为等价占位）\n"
              }
            )

          length(parts) >= 3 ->
            user = hd(parts)
            dir = hd(tl(parts))
            para = hd(tl(tl(parts)))

            cond do
              para in [
                "can_read",
                "not_read",
                "can_write",
                "not_write",
                "unknow",
                "none",
                "inherit",
                "default"
              ] ->
                conn
                |> render(
                  CommandView,
                  "text",
                  %{
                    text:
                      "成功的修改了 #{user} 对目录 #{dir} 的#{para}权限。\n" <>
                        "\n（EX 文件安全权限系统尚未建模，此为等价占位）\n"
                  }
                )

              true ->
                conn
                |> render(
                  CommandView,
                  "text",
                  %{
                    text: "权限参数必须为 can_read、not_read、can_write、not_write、unknow 中的一种。\n"
                  }
                )
            end

          true ->
            conn
            |> render(
              CommandView,
              "text",
              %{
                text:
                  "指令格式：auth <user> | <wizhood> [ <directory> [ can_read | not_read | can_write | not_write | unknow ] ]\n"
              }
            )
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
