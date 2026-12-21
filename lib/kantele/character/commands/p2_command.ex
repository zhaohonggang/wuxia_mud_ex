defmodule Kantele.Character.P2Command do
  @moduledoc """
  LPC `cmds/arch/p2.c` 等价命令。

  整理玩家储存档，为玩家增加鉴别 ID（sec_id）。LPC 仅允许 id 为 "mudren" 的
  架构师执行。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 额外门控：me->query("id") == "mudren"，否则提示 "这是临时命令。\n"
  3. 遍历 DATA_DIR + "login/" 下的 *.o 存档，restore、make_body、restore，
     若无 sec_id 则 save 并计数

  EX 端：
  1. EX 暂无 p2 存档整理机制（LPC cmds/arch/p2.c），此处提供命令入口、
     权限门控与占位输出，底层存档遍历 / restore / save / sec_id 逻辑留待后续补齐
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
            "EX 暂无 p2 存档整理机制（LPC cmds/arch/p2.c）。\n" <>
              "底层存档遍历 / restore / save / sec_id 逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
