defmodule Kantele.Character.KickoutCommand do
  @moduledoc """
  LPC `cmds/arch/kickout.c` 等价命令。

  踢出玩家：`kickout <某人>`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg → 提示 "你要踢谁？\n"
  3. 有 arg → 查找在线玩家对象，检查可见性、是否为玩家、非自踢、巫师等级门控
  4. 成功 → 记录日志、告知操作者、通过 rumor 频道广播、保存并销毁对象

  EX 端：
  1. EX 暂无 kickout 踢出玩家机制（LPC cmds/arch/kickout.c），此处提供命令入口、
     权限门控与占位输出，底层 在线角色踢出 / 频道广播逻辑留待后续补齐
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
            "EX 暂无 kickout 踢出玩家机制（LPC cmds/arch/kickout.c）。\n" <> "底层 在线角色踢出 / 频道广播逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
