defmodule Kantele.Character.CleartempCommand do
  @moduledoc """
  LPC `cmds/arch/cleartemp.c` 等价命令。

  清除暂存区中玩家临时档案：`cleartemp <玩家ID>`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg：显示帮助
  3. 有 arg（玩家ID）：构造 TEMP_DIR/login/<id[0]>/<id>.o 和 TEMP_DIR/user/<id[0]>/<id>.o 路径，
     rm 删除两个临时文件
  4. 删除成功：输出 "成功的清除暂存中玩家(<id>)的档案。\n"
  5. 删除失败：输出 "清除暂存区中玩家(<id>)的文件失败了。"

  EX 端：
  1. EX 暂无 TEMP_DIR 临时文件清理机制（LPC cmds/arch/cleartemp.c），此处提供命令入口、
     权限门控与占位输出，底层临时文件清理逻辑留待后续补齐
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
            "指令格式：cleartemp <玩家ID>\n" <>
              "这是清除暂存区中的玩家临时档案的命令，这些临时档案一般是使用 restore 命令从备份区恢复玩家数据时产生的。\n" <> "相关指令：restore\n"
        })

      true ->
        conn
        |> render(CommandView, "text", %{
          text:
            "EX 暂无 cleartemp 临时档案清理机制（LPC cmds/arch/cleartemp.c）。\n" <>
              "底层 TEMP_DIR/rm 逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
