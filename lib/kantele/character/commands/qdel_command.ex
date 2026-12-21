defmodule Kantele.Character.QdelCommand do
  @moduledoc """
  LPC `cmds/arch/qdel.c` 等价命令。

  清除系统中某一个任务或全部任务：`qdel all | <任务名称>`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg：提示 "你要清除什么任务？\n"
  3. `all`：销毁 QUEST_D->query("information") 中的全部任务对象
  4. 具体任务名：查找对应任务对象并 destruct，否则提示不存在

  EX 端：
  1. EX 暂无 qdel 任务清除机制（LPC cmds/arch/qdel.c），此处提供命令入口、
     权限门控与占位输出，底层 QUEST_D / 任务对象查找 / 销毁逻辑留待后续补齐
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
            "EX 暂无 qdel 任务清除机制（LPC cmds/arch/qdel.c）。\n" <> "底层 QUEST_D / 任务对象查找 / 销毁逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
