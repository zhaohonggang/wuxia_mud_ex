defmodule Kantele.Character.FcryptCommand do
  @moduledoc """
  LPC `cmds/adm/fcrypt.c` 等价命令。

  为文件或目录下的源文件增加数据完整性鉴别ID（serial number）。
  `fcrypt <目录名> | <文件名>`；需要 admin 授权（Access.adminp/1，对应 LPC
  `me->is_admin()` + `SECURITY_D->valid_grant(me, "(admin)")`）。

  EX 端暂无 VERSION_D 与 append_sn 鉴别ID系统，此处提供命令入口、
  路径/文件类型校验与帮助文本，底层鉴别ID写入留待后续补齐。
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
          %{text: "请输入路径名和文件名。\n"}
        )

      true ->
        path = String.trim(arg)

        cond do
          File.dir?(path) ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "为 #{path} 个文件增加了鉴别ID。\n（EX fcrypt 系统尚未建模，此为等价占位）\n"}
            )

          File.regular?(path) ->
            case file_need_sn?(path) do
              true ->
                conn
                |> render(
                  CommandView,
                  "text",
                  %{text: "成功的增加了鉴别ID。\n（EX fcrypt 系统尚未建模，此为等价占位）\n"}
                )

              false ->
                conn
                |> render(
                  CommandView,
                  "text",
                  %{text: "这个文件没有必要增加鉴别ID。\n"}
                )
            end

          true ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "没有这个文件或是路径。\n"}
            )
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp file_need_sn?(path) do
    String.ends_with?(path, ".c") or String.ends_with?(path, ".h")
  end
end
