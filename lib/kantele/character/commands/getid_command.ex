defmodule Kantele.Character.GetidCommand do
  @moduledoc """
  LPC `cmds/arch/getid.c` 等价命令。

  根据 IP 查找玩家 ID：`getid <ip>`。

  LPC 逻辑：
  1. 权限：架构师及以上（wiz_level 检查）
  2. 无 arg → 提示 "指令格式：getid (player's ip)\n"
  3. 有 arg → 遍历登录档案，查找 last_from 匹配指定 IP 的玩家，输出 id/name
  4. 未找到 → 输出 "不存在这个使用者.\n"

  EX 端：
  1. EX 暂无 getid 按 IP 查找玩家机制（LPC cmds/arch/getid.c），此处提供命令入口、
     权限门控与占位输出，底层登录档案遍历 / last_from 匹配逻辑留待后续补齐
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
            "EX 暂无 getid 按 IP 查找玩家机制（LPC cmds/arch/getid.c）。\n" <>
              "底层登录档案遍历 / last_from 匹配逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
