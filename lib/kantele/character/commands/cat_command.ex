defmodule Kantele.Character.CatCommand do
  @moduledoc """
  LPC `cmds/wiz/cat.c` 等价命令。

  查阅指定文件的内容。文件路径相对于当前 cwd（存于角色 meta temp 的 `"wiz/cwd"`，缺省 `"."`）。

  权限：巫师及以上（Access.wizardp/1）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta

  @cwd_key "wiz/cwd"
  @max_bytes 32_000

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
        |> render(CommandView, "text", %{text: "指令格式：cat <档案名>\n"})

      true ->
        meta = conn.character.meta
        base = PlayerMeta.get_temp(meta, @cwd_key) || "."
        file = Path.expand(String.trim(arg), base)

        cond do
          not File.regular?(file) ->
            conn
            |> render(CommandView, "text", %{text: "没有这个档案。\n"})

          File.stat!(file).size > @max_bytes ->
            conn
            |> render(CommandView, "text", %{text: "文件太长，请用 more 指令查看。\n"})

          true ->
            content = File.read!(file)

            conn
            |> render(CommandView, "text", %{text: content})
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
