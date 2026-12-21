defmodule Kantele.Character.ConfigCommand do
  @moduledoc """
  LPC `cmds/arch/config.c` 等价命令。

  查看/设置运行中配置参数：`config [-r | -w] [配置项=值] [-d 配置项]`。

  LPC 逻辑：
  1. 权限：SECURITY_D->valid_grant(me, "(arch)")，即架构师及以上
  2. `-d key`：删除配置项
  3. `key=val`：设置配置项
  4. `-w`：将参数写回配置文件
  5. `-r`：重新读取运行中的配置
  6. 无 arg：显示运行中的全部配置参数；带 arg 时过滤匹配项

  EX 端：
  1. EX 暂无 config 配置读写机制（LPC cmds/arch/config.c），此处提供命令入口、
     权限门控与占位输出，底层 CONFIG_D / 运行中配置参数逻辑留待后续补齐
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
            "EX 暂无 config 配置读写机制（LPC cmds/arch/config.c）。\n" <> "底层 CONFIG_D / 运行中配置参数逻辑留待后续补齐。\n"
        })
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
