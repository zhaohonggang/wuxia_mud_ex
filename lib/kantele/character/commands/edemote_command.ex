defmodule Kantele.Character.EdemoteCommand do
  @moduledoc """
  LPC `cmds/imm/edemote.c` 等价命令。

  编辑、删除或查看表情动词：`edemote [-d|-p] <emote>`。

  LPC 逻辑：
  1. 权限：持有 "emote editor" 或 SECURITY_D->valid_grant(me, "(immortal)")，即仙人及以上
  2. 只有版本发布站点才能使用
  3. 无 arg → "你要编辑什么 emote？"
  4. `-d <emote>`：EMOTE_D->delete_emote(arg)，输出 "删除 emote：<emote>\n"
  5. `-p <emote>`：EMOTE_D->query_emote(arg)，列出 7 项消息字段
  6. 普通 `<emote>`：交互式编辑 7 项消息（myself/others/myself_self/others_self/myself_target/target/others_target），以 "." 或 "x" 结束每项
  7. 编辑结束：EMOTE_D->set_emote(pattern, emote)，输出 "Emote 编辑结束。\n"

  EX 端：
  1. EX 暂无 EMOTE_D 表情系统（LPC cmds/imm/edemote.c），此处提供命令入口、
     权限门控与占位输出，底层表情编辑逻辑留待后续补齐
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
        |> render(CommandView, "text", %{text: "你要编辑什么 emote？\n"})

      true ->
        parts = String.split(arg)

        cond do
          hd(parts) == "-d" ->
            conn
            |> render(CommandView, "text", %{
              text: "EX 暂无 edemote 表情删除机制（LPC cmds/imm/edemote.c）。\n" <> "底层 EMOTE_D 逻辑留待后续补齐。\n"
            })

          hd(parts) == "-p" ->
            conn
            |> render(CommandView, "text", %{
              text: "EX 暂无 edemote 表情查看机制（LPC cmds/imm/edemote.c）。\n" <> "底层 EMOTE_D 逻辑留待后续补齐。\n"
            })

          true ->
            conn
            |> render(CommandView, "text", %{
              text: "EX 暂无 edemote 表情编辑机制（LPC cmds/imm/edemote.c）。\n" <> "底层 EMOTE_D 逻辑留待后续补齐。\n"
            })
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
