defmodule Kantele.Character.WizardCommand do
  @moduledoc """
  LPC `cmds/wiz/wizard.c` 等价命令。

  开启/关闭巫师模式：`wizard`；
  需要巫师授权（Access.wizardp/1，对应 LPC SECURITY_D->valid_grant(me, "(wizard)")）。
  若当前已是巫师则关闭，否则开启（EX 暂无巫师模式状态持久化，此处为占位）。

  EX 端暂无 LPC 的巫师模式切换机制（disable_wizard/enable_wizard 等），此处提供命令入口、
  权限门控与帮助文本，底层逻辑留待后续补齐。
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

      true ->
        conn
        |> render(
          CommandView,
          "text",
          %{
            text:
              "巫师模式切换（EX 占位，底层巫师模式状态持久化留待后续补齐）。\n"
          }
        )
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
