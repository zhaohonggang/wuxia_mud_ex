defmodule Kantele.Character.CalloutsCommand do
  @moduledoc """
  LPC `cmds/arch/callouts.c` 等价命令。

  列出系统定时器：`callouts [<函数名称>]`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg：call_out_info() 列出所有定时器，输出表格（对象、函数、延迟时间、参数）
  3. 有 arg（函数名称）：过滤出该函数名的定时器
  4. 用 me->start_more(output) 分页显示

  EX 端：
  1. EX 暂无 call_out_info 等价机制（LPC cmds/arch/callouts.c），此处提供命令入口、
     权限门控与占位输出，底层定时器查询逻辑留待后续补齐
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

      arg == nil or String.trim(arg) == "" ->
        conn
        |> render(CommandView, "text", %{
          text:
            "EX 暂无 callouts 定时器列表机制（LPC cmds/arch/callouts.c）。\n" <>
              "底层 call_out_info 逻辑留待后续补齐。\n"
        })

      true ->
        conn
        |> render(CommandView, "text", %{
          text:
            "EX 暂无 callouts 定时器过滤机制（LPC cmds/arch/callouts.c）。\n" <>
              "底层 call_out_info 逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
