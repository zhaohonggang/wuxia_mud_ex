defmodule Kantele.Character.PwdCommand do
  @moduledoc """
  LPC `cmds/wiz/pwd.c` 等价命令。

  显示当前工作目录 (cwd) 和工作档案 (cwf)。
  cwd 存于角色 meta temp 的 `"wiz/cwd"`，缺省为项目根 `"."`；cwf 缺省为 `nil`。

  权限：巫师及以上（Access.wizardp/1）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta

  @cwd_key "wiz/cwd"
  @cwf_key "wiz/cwf"

  defp wizard?(conn), do: Access.wizardp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: "你没有巫师的权限。\n"})
  end

  def run(conn, _params) do
    cond do
      not wizard?(conn) ->
        deny(conn)

      true ->
        meta = conn.character.meta
        cwd = PlayerMeta.get_temp(meta, @cwd_key) || "."
        cwf = PlayerMeta.get_temp(meta, @cwf_key)

        text =
          if cwf do
            "Cwd: #{cwd}\nCwf: #{cwf}\n"
          else
            "Cwd: #{cwd}\n"
          end

        conn
        |> render(CommandView, "text", %{text: text})
    end
  end
end
