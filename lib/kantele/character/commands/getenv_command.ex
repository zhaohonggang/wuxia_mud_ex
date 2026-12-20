defmodule Kantele.Character.GetenvCommand do
  @moduledoc """
  LPC `cmds/chat/getenv.c` 等价命令。

  查看当前角色的环境变量；`getenv`；无需特殊权限。

  LPC 逻辑：
  1. 调用 `MESSAGE_D->send_env(info[USER])` 向玩家发送其环境变量

  EX 端：
  1. 从 `character.meta.env` 读取环境变量映射（%{key => value}）
  2. 若为空，提示未设置任何环境变量
  3. 若非空，逐条列出 key=value
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView

  @no_env "您目前没有设置任何环境变量。\n"
  @env_header "您目前的环境变量：\n"

  def run(conn, _params) do
    character = conn.character
    env = character.meta.env || %{}

    cond do
      map_size(env) == 0 ->
        deny(conn, @no_env)

      true ->
        lines =
          env
          |> Enum.sort_by(fn {k, _v} -> k end)
          |> Enum.map(fn {k, v} -> "  #{k} = #{v}\n" end)

        conn
        |> render(CommandView, "text", %{text: @env_header <> Enum.join(lines)})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  defp deny(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
