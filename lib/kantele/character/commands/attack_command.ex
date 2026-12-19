defmodule Kantele.Character.AttackCommand do
  @moduledoc """
  攻击命令：`attack <动物>`

  对应 LPC cmds/std/attack.c。原版当前已关闭（write「该指令暂时关闭！」后直接返回）。
  保留该占位以维持与 LPC 命令表的一一对应。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView

  def run(conn, _params) do
    conn
    |> render(CommandView, "text", %{text: "该指令暂时关闭！\n"})
    |> prompt(CommandView, "prompt", %{})
  end
end
