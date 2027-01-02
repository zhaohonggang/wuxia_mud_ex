defmodule Kantele.Character.ChklogCommand do
  @moduledoc """
  LPC `cmds/adm/chklog.c` 等价命令。

  自动注释掉源文件中未使用的变量，修正 #include 路径，记录到
  /log/var.log。`chklog [logfile]`；无参数默认检查 log/log；
  需要 admin 授权（Access.adminp/1）。

  EX 端暂无 LPC 风格的 /log 目录与 mudos/fluffos 编译日志系统，
  此处提供命令入口、参数处理与帮助文本，底层日志检查/修复
  逻辑留待后续补齐。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView

  @default_logfile "log/log"
  @var_logfile "log/var.log"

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
        logfile =
          if arg == nil or String.trim(arg) == "", do: @default_logfile, else: String.trim(arg)

        cond do
          File.regular?(logfile) ->
            conn
            |> render(
              CommandView,
              "text",
              %{
                text:
                  "开始检查日志文件：#{logfile}\n" <>
                    "EX 暂无 chklog 日志检查/自动修复系统（LPC 的未使用变量注释与 #include 路径修正），\n" <>
                    "此为等价占位，底层逻辑留待后续补齐。\n" <>
                    "\n指令格式：chklog [logfile]\n" <>
                    "没有 logfile，则 logfile 默认为 log/log\n" <>
                    "修改记录默认写入 #{@var_logfile}\n"
              }
            )

          true ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "#{logfile}文件不存在。\n"}
            )
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
