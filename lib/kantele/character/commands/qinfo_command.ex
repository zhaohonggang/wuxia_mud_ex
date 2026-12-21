defmodule Kantele.Character.QinfoCommand do
  @moduledoc """
  LPC `cmds/arch/qinfo.c` 等价命令。

  查询系统中某一任务或全部任务的信息：`qinfo <任务名称> | all`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg：提示 "你要查询什么任务？\n"
  3. `all`：列出 QUEST_D->query("information") 中全部任务信息
  4. 具体任务名：查找对应任务并显示详细信息，否则提示不存在

  EX 端：
  1. EX 暂无 qinfo 任务信息查询机制（LPC cmds/arch/qinfo.c），此处提供命令入口、
     权限门控与占位输出，底层 QUEST_D / 任务对象查询逻辑留待后续补齐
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
            "EX 暂无 qinfo 任务信息查询机制（LPC cmds/arch/qinfo.c）。\n" <> "底层 QUEST_D / 任务对象查询逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
