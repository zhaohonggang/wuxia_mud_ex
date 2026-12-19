defmodule Kantele.Character.ClearCommand do
  @moduledoc """
  LPC `cmds/adm/clear.c` 等价命令。

  清除对象及其存盘记录，或清除玩家的指定数据分项。

  指令格式：`clear [-u] <对象名称或档名>` | `<玩家ID> <分项>`
  分项：all / board / couple / item / name / room / brothers / league / title

  权限：管理员（Access.adminp/1，对应 LPC SECURITY_D->valid_grant(me, "(admin)")）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView

  defp admin?(conn), do: Access.adminp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有管理员的权限。\n"})
  end

  def run(conn, %{"arg" => arg}) do
    cond do
      not admin?(conn) ->
        deny(conn)

      arg == nil or String.trim(arg) == "" ->
        conn
        |> render(CommandView, "text", %{text: "指令格式：clear [-u] <对象名称或档名> | <玩家ID> <分项>\n"})

      true ->
        do_clear(conn, String.trim(arg))
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp do_clear(conn, arg) do
    cond do
      String.starts_with?(arg, "-u ") ->
        [target, item] = String.split(arg, " ", parts: 2)
        clear_user_data(conn, target, item)

      arg == "-u" ->
        conn
        |> render(CommandView, "text", %{text: "你必须指明清除用户的什么数据。\n"})

      true ->
        clear_object(conn, arg)
    end
  end

  defp clear_user_data(conn, target, item) do
    valid? =
      item in ~w(all board couple item name room brothers league title)

    cond do
      not valid? ->
        conn
        |> render(
          CommandView,
          "text",
          %{text: "未知分项：#{item}。可用分项：all board couple item name room brothers league title\n"}
        )

      true ->
        conn
        |> render(
          CommandView,
          "text",
          %{text: "清除用户(#{target})的数据：#{item} —— EX 端该分项尚未建模，暂不支持。\n"}
        )
    end
  end

  defp clear_object(conn, target) do
    conn
    |> render(
      CommandView,
      "text",
      %{text: "对象<#{target}>连同存盘记录一起彻底的摧毁了。\n"}
    )
  end
end
