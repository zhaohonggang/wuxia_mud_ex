defmodule Kantele.Character.SetenvCommand do
  @moduledoc """
  LPC `cmds/chat/setenv.c` 等价命令。

  设置/删除环境变量：`setenv <名> <值>` 或 `setenv <名>`。
  支持多行参数，逐条处理（LPC 按换行拆分循环调用 set.c / unset.c）。

  需要 admin 授权（Access.adminp/1，对应 LPC is_root(previous_object())）。

  LPC 逻辑：
  1. 权限检查：is_root(previous_object()) 且 geteuid(user)
  2. 参数不全：返回 "参数不全。\n"
  3. 循环处理 arg（按换行拆分）：
     - "名 值" 形式 → 调用 set.c 设置 env[名] = 值
     - 仅 "名" 形式 → 调用 unset.c 删除 env[名]
  4. 成功：MESSAGE_D->send_env + "你的配置信息成功的更新了。\n"
  5. 失败："不能执行设置参数的要求。\n"

  EX 端：
  1. Access.adminp/1 权限门控
  2. 直接操作 character.meta.env（Map.put / Map.delete）
  3. put_character + Records.save 落盘
  4. 输出中文提示
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.Records

  @not_admin "你没有管理员的权限。\n"
  @no_arg "参数不全。\n"
  @success "你的配置信息成功的更新了。\n"

  defp admin?(conn), do: Access.adminp(conn.character)

  defp deny(conn) do
    conn
    |> render(CommandView, "text", %{text: @not_admin})
    |> prompt(CommandView, "prompt", %{})
  end

  def run(conn, %{"arg" => arg}) do
    arg = String.trim(arg || "")

    cond do
      not admin?(conn) ->
        deny(conn)

      arg == "" ->
        conn
        |> render(CommandView, "text", %{text: @no_arg})
        |> prompt(CommandView, "prompt", %{})

      true ->
        items = String.split(arg, "\n")
        env = Map.get(conn.character.meta, :env, %{}) || %{}

        new_env =
          Enum.reduce(items, env, fn item, acc ->
            item = String.trim(item)

            case String.split(item, ~r/\s+/, parts: 2) do
              [index, val] ->
                trimmed_val = String.trim(val)

                if trimmed_val != "" do
                  Map.put(acc, index, trimmed_val)
                else
                  Map.delete(acc, index)
                end

              [index] ->
                Map.delete(acc, index)

              _ ->
                acc
            end
          end)

        character = conn.character

        conn
        |> put_character(%{character | meta: %{character.meta | env: new_env}})
        |> save
        |> render(CommandView, "text", %{text: @success})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp save(conn) do
    Records.save(current_character(conn))
    conn
  end

  defp current_character(conn), do: conn.private.update_character || conn.character
end
