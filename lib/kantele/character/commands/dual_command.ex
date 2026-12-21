defmodule Kantele.Character.DualCommand do
  @moduledoc """
  LPC `cmds/arch/dual.c` 等价命令。

  执行一段代码：`dual [detail]`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. 无 arg → 提示缺少代码内容
  3. 有 arg → 调用 me->evaluate_shell(arg, flag) 执行代码
  4. flag 来自 env/dual_type，决定是否直接返回结果

  EX 端：
  1. EX 暂无 dual 代码执行机制（LPC cmds/arch/dual.c），此处提供命令入口、
     权限门控与占位输出，底层 evaluate_shell 逻辑留待后续补齐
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
          text: "EX 暂无 dual 代码执行机制（LPC cmds/arch/dual.c）。\n" <> "底层 evaluate_shell 逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
