defmodule Kantele.Character.CpemoteCommand do
  @moduledoc """
  LPC `cmds/imm/cpemote.c` 等价命令。

  复制表情动词：`cpemote <from> <to>`。

  LPC 逻辑：
  1. 权限：持有 "emote editor" 或 SECURITY_D->valid_grant(me, "(immortal)")，即仙人及以上
  2. 只有版本发布站点才能使用
  3. 需要两个参数 from 和 to，否则显示帮助
  4. 查询 EMOTE_D->query_emote(from)，不存在 → 报错
  5. 若 EMOTE_D->query_emote(to) 已存在 → 报错不能覆盖
  6. 复制 from 的表情映射到 to，EMOTE_D->set_emote(to, toemote)
  7. 输出 "表情动词(from)复制到了(to)。\n"

  EX 端：
  1. EX 暂无 EMOTE_D 表情系统（LPC cmds/imm/cpemote.c），此处提供命令入口、
     权限门控与占位输出，底层表情复制逻辑留待后续补齐
  2. 权限：巫师及以上（Access.wizardp/1）
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView

  defp wizard?(conn), do: Access.wizardp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有巫师的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not wizard?(conn) ->
        deny(conn)

      arg == nil or String.trim(arg) == "" ->
        conn
        |> render(CommandView, "text", %{
          text: "指令格式：cpemote <from> <to>\n" <> "这个命令将原名为 <from> 的表情动词复制成为名字为 <to> 的新表情动词。\n"
        })

      true ->
        parts = String.split(arg)

        cond do
          length(parts) != 2 ->
            conn
            |> render(CommandView, "text", %{text: "指令格式：cpemote <from> <to>\n"})

          true ->
            conn
            |> render(CommandView, "text", %{
              text: "EX 暂无 cpemote 表情复制机制（LPC cmds/imm/cpemote.c）。\n" <> "底层 EMOTE_D 逻辑留待后续补齐。\n"
            })
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
