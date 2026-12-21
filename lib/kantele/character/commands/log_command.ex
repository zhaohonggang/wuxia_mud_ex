defmodule Kantele.Character.LogCommand do
  @moduledoc """
  LPC `cmds/arch/log.c` 等价命令。

  记录玩家日志：`log <player> | ?`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg → 提示 "请你指明一个玩家。\n"
  3. `?`：查询当前记录日志的情况（EXAMINE_D->query("log_by") + 在线记录中玩家）
  4. `<player>`：调用 EXAMINE_D->start_log_player(arg, me->query("id")) 开始记录
  5. 权限门控：巫师等级不足、admin 需 is_admin 等检查

  EX 端：
  1. EX 暂无 log 玩家日志记录机制（LPC cmds/arch/log.c），此处提供命令入口、
     权限门控与占位输出，底层 EXAMINE_D / 日志记录逻辑留待后续补齐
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

  def run(conn, %{"arg" => _arg}) do
    cond do
      not arch?(conn) ->
        deny(conn)

      true ->
        conn
        |> render(CommandView, "text", %{
          text:
            "EX 暂无 log 玩家日志记录机制（LPC cmds/arch/log.c）。\n" <> "底层 EXAMINE_D / 日志记录逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
