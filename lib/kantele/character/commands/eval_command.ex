defmodule Kantele.Character.EvalCommand do
  @moduledoc """
  LPC `cmds/adm/eval.c` 等价命令。

  求值一段代码并打印结果。LPC 版将参数写入临时档案并作为 LPC 函数求值；
  EX 端为 Elixir 端口，等价于对传入的 Elixir 表达式求值。

  权限：巫师及以上（Access.wizardp/1）。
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
        |> render(CommandView, "text", %{text: "指令格式：eval <代码>\n"})

      true ->
        code = String.trim(arg)

        try do
          {result, _bindings} = Code.eval_string(code)

          conn
          |> render(CommandView, "text", %{text: "Result = #{inspect(result)}\n"})
        rescue
          e ->
            conn
            |> render(CommandView, "text", %{text: "eval 错误：#{Exception.message(e)}\n"})
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
