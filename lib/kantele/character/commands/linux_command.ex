defmodule Kantele.Character.LinuxCommand do
  @moduledoc """
  LPC `cmds/adm/linux.c` 等价命令。

  批量将档案中的 CRLF 行结束符转换为 Linux LF 格式。
  `linux`（使用当前工作目录）或 `linux <路径>`；
  LPC 源码中无显式权限检查，EX 侧保持一致，不加额外门控。

  EX 端暂无 LPC 风格的文件系统操作（read_file/write_file/file_size），
  此处提供命令入口、路径处理与帮助文本，底层转换逻辑留待后续补齐。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView

  def run(conn, %{"arg" => arg}) do
    cond do
      arg == nil or String.trim(arg) == "" ->
        conn
        |> render(
          CommandView,
          "text",
          %{
            text:
              "指令格式：linux <路径>\n" <>
                "批量档案转换中，请稍候...\n" <>
                "EX 暂无 linux 格式转换系统（LPC 的 CRLF→LF 档案转换），\n" <>
                "此为等价占位，底层逻辑留待后续补齐。\n"
          }
        )

      true ->
        path = String.trim(arg)
        normalized = if String.ends_with?(path, "/"), do: path, else: path <> "/"

        cond do
          File.dir?(normalized) ->
            conn
            |> render(
              CommandView,
              "text",
              %{
                text:
                  "批量档案转换中，请稍候...\n" <>
                    "开始转换目录#{normalized}下面的所有文件。\n" <>
                    "EX 暂无 linux 格式转换系统（LPC 的 CRLF→LF 档案转换），\n" <>
                    "此为等价占位，底层逻辑留待后续补齐。\n"
              }
            )

          true ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "没有#{path}这个目录！\n"}
            )
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
