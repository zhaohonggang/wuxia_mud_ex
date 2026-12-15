defmodule Kantele.Character.WorldStatusCommand do
  @moduledoc """
  查询上一次世界加载的结果（时间/成功与否/原因/出错文件）。

  供管理员排查热更失败使用；世界从未加载过时也会明确提示。
  对应 LPC `cmds/adm/loadall.c` 的 admin 门控侧与 `cmds/usr/mudinfo.c` 的
  系统总览侧（系统总览由 `mudinfo` 命令单独承载，本命令聚焦加载状态）。

  权限：arch 及以上（Access.archwizp/1）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.WorldStatusView
  alias Kantele.World.Kickoff

  defp arch?(conn), do: Access.archwizp(conn.character)

  defp deny(conn) do
    conn
    |> render(Kantele.Character.CommandView, "text", %{text: "你没有巫师的权限。\n"})
  end

  def run(conn, _params) do
    cond do
      arch?(conn) ->
        render(conn, WorldStatusView, "display", %{last_load: Kickoff.status()})

      true ->
        deny(conn)
    end
  end
end
