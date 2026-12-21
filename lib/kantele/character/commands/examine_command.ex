defmodule Kantele.Character.ExamineCommand do
  @moduledoc """
  LPC `cmds/arch/examine.c` 等价命令。

  检查玩家数据是否正常：`examine [-u] <玩家ID> | -all`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg → 提示 "指令格式：examine [-u] <玩家ID> | -all\n"
  3. `-u <玩家ID>`：检查并尝试复制离线玩家
  4. `<玩家ID>`：检查指定玩家数据
  5. `-all`：检查所有玩家数据
  6. 判断依据：金钱>20000两；经验1M以内金钱>=1000两；平均经验速度>120/分；14岁金钱>100两

  EX 端：
  1. EX 暂无 examine 玩家数据检查机制（LPC cmds/arch/examine.c），此处提供命令入口、
     权限门控与占位输出，底层 LOGIN_D / MONEY_D / 玩家档案读取逻辑留待后续补齐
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
            "EX 暂无 examine 玩家数据检查机制（LPC cmds/arch/examine.c）。\n" <>
              "底层 LOGIN_D / MONEY_D / 玩家档案读取逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
