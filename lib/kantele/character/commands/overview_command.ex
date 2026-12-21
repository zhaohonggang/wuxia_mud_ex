defmodule Kantele.Character.OverviewCommand do
  @moduledoc """
  LPC `cmds/arch/overview.c` 等价命令。

  对象与内存统计：`overview <topic>`，支持 user / living / char / npc /
  combat / kill / hunt / heart beat / virtual / room / special room / equip /
  object 等主题。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 不同 topic 分别统计 users() / livings() / objects() 等对象数量与内存占用
  3. room topic 还可选删除空房间（env/delroom）

  EX 端：
  1. EX 暂无 overview 对象统计机制（LPC cmds/arch/overview.c），此处提供命令入口、
     权限门控与占位输出，底层对象计数 / 内存信息 / livings 遍历逻辑留待后续补齐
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
            "EX 暂无 overview 对象统计机制（LPC cmds/arch/overview.c）。\n" <>
              "底层对象计数 / 内存信息 / livings 遍历逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
