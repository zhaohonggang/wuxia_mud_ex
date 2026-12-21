defmodule Kantele.Character.DataCommand do
  @moduledoc """
  LPC `cmds/arch/data.c` 等价命令。

  查看对象的数据库与暂存数据：`data [-t|-d] <玩家|对象|here> [in 玩家或生物]`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. `-d`：仅显示永久变量
  3. `-t`：仅显示暂存变量
  4. 无 arg：查看自己的全部数据
  5. `data <target>`：查看指定对象的数据
  6. `data <item> in <owner>`：查看持有者身上的物品数据
  7. 通过 `start_more` 分页输出

  EX 端：
  1. EX 暂无 data 对象数据查询机制（LPC cmds/arch/data.c），此处提供命令入口、
     权限门控与占位输出，底层对象 dbase/temp_dbase 读取逻辑留待后续补齐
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
            "EX 暂无 data 对象数据查询机制（LPC cmds/arch/data.c）。\n" <>
              "底层对象 dbase/temp_dbase 读取逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
