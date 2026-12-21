defmodule Kantele.Character.CmdCommand do
  @moduledoc """
  LPC `cmds/arch/cmd.c` 等价命令。

  列出玩家命令频率：`cmd [threshold]`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg 或 arg 不是数字：threshold = 0
  3. 遍历 users()，输出 query_cmd_count() > threshold 的玩家 ID 和计数
  4. 格式：<玩家ID>    <计数>

  EX 端：
  1. EX 暂无 query_cmd_count 命令频率统计机制（LPC cmds/arch/cmd.c），此处提供命令入口、
     权限门控与占位输出，底层频率统计逻辑留待后续补齐
  2. 权限：架构师及以上（Access.archwizp/1）
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView

  defp arch?(conn), do: Access.archwizp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有架构师的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not arch?(conn) ->
        deny(conn)

      true ->
        conn
        |> render(CommandView, "text", %{
          text:
            "EX 暂无 cmd 命令频率统计机制（LPC cmds/arch/cmd.c）。\n" <> "底层 query_cmd_count/users 逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
