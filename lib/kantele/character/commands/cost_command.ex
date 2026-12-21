defmodule Kantele.Character.CostCommand do
  @moduledoc """
  LPC `cmds/wiz/cost.c` 等价命令。

  测量另一条指令执行所需的代价：`cost <指令> [<参数> ....]`。

  LPC 逻辑：
  1. 检查 SECURITY_D->valid_grant(me, "(wizard)")，无巫师权限 → 拒绝
  2. 无 arg → 提示指令格式
  3. 有 arg：记录 eval_cost()，force_me 执行 arg，再记录 eval_cost()，差值即消耗
  4. 输出 "Eval cost：<n> 单位\n"

  EX 端：
  1. EX 暂无 eval_cost 机制（LPC cmds/wiz/cost.c），此处提供命令入口、
     权限门控与占位输出，底层代价测量逻辑留待后续补齐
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
        |> render(CommandView, "text", %{text: "指令格式：cost <指令> [<参数> ....]\n"})

      true ->
        conn
        |> render(CommandView, "text", %{
          text: "EX 暂无 cost 代价测量机制（LPC cmds/wiz/cost.c）。\n" <> "底层 eval_cost 逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
