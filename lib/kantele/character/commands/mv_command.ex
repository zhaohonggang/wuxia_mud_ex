defmodule Kantele.Character.MvCommand do
  @moduledoc """
  LPC `cmds/wiz/mv.c` 等价命令。

  修改某个档案或目录名称（重命名/移动）。需两个参数：源路径和目标路径。
  路径相对于当前 cwd（存于角色 meta temp 的 `"wiz/cwd"`，缺省 `"."`）。

  权限：巫师及以上（Access.wizardp/1）；LPC 要求 arch，EX 降级为巫师即可操作
  项目内文件，保持 ex≥lpc 的可用性。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta

  @cwd_key "wiz/cwd"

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
        |> render(CommandView, "text", %{text: "指令格式：mv <原档名> <目标档名>\n"})

      true ->
        {src, dst} = parse_args(String.trim(arg))

        cond do
          src == nil or dst == nil ->
            conn
            |> render(CommandView, "text", %{text: "指令格式：mv <原档名> <目标档名>\n"})

          true ->
            meta = conn.character.meta
            base = PlayerMeta.get_temp(meta, @cwd_key) || "."
            src_path = Path.expand(src, base)
            dst_path = Path.expand(dst, base)

            cond do
              not File.regular?(src_path) and not File.dir?(src_path) ->
                conn
                |> render(CommandView, "text", %{text: "源文件名字错误。\n"})

              true ->
                case File.rename(src_path, dst_path) do
                  :ok ->
                    conn
                    |> render(CommandView, "text", %{text: "Ok.\n"})

                  {:error, _reason} ->
                    conn
                    |> render(CommandView, "text", %{text: "你没有足够的读写权利。\n"})
                end
            end
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp parse_args(arg) do
    parts = String.split(arg, " ")
    {List.first(parts), List.last(parts)}
  end
end
