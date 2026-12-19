defmodule Kantele.Character.SpCommand do
  @moduledoc """
  LPC `cmds/adm/sp.c` 等价命令。

  查询或设置站点使用权限。无参数列出当前权限；
  `sp <类别> <info>` 设置，info 为 `0` 或 `clear` 表示取消。

  EX 端暂无站点权限系统（LPC 的 SECURITY_D->query_site_privilege /
  set_site_privilege），此处提供命令入口与帮助文本，权限数据留待后续补齐。

  权限：管理员（Access.adminp/1，对应 LPC SECURITY_D->valid_grant(me, "(admin)")）。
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
          %{text: "目前该站点没有赋予任何使用权限。\n指令格式：sp <class> <info>\n（info 为 0 或 clear 表示取消该类权限）\n"}
        )

      true ->
        [item, desc] = String.split(String.trim(arg), " ", parts: 2)

        cond do
          desc in [nil, "0", "clear"] ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "清除了 #{item} 方面的权限信息。（EX 站点权限系统尚未建模，此为等价占位）\n"}
            )

          true ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "Ok.\n（EX 站点权限系统尚未建模，此为等价占位）\n"}
            )
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
