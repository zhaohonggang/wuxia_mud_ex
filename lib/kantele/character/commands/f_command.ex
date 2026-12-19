defmodule Kantele.Character.FCommand do
  @moduledoc """
  LPC `cmds/adm/f.c` 等价命令。

  控制另一位玩家执行指令。`f <ID> to <指令>`；连续控制同一人时可省略 ID，
  使用上次控制的对象（存于 meta temp 的 `"wiz/last_control"`）。

  权限：管理员（Access.adminp/1，对应 LPC SECURITY_D->valid_grant(me, "(admin)")）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta

  @last_control_key "wiz/last_control"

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
        |> render(CommandView, "text", %{text: "指令格式：f <ID> to <指令>\n"})

      true ->
        do_force(conn, String.trim(arg))
    end
  end

  defp do_force(conn, arg) do
    case String.split(arg, " to ", parts: 2) do
      [target, cmd] ->
        target = String.trim(target)
        cmd = String.trim(cmd)

        meta = conn.character.meta
        last_control = PlayerMeta.get_temp(meta, @last_control_key)

        ob =
          case target do
            "" when is_nil(last_control) ->
              nil

            "" ->
              Map.get(last_control, :pid)

            _ ->
              find_character(conn, target)
          end

        cond do
          is_nil(ob) ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "这里没有这个人可供你控制。\n"}
            )

          ob == conn.character.pid ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "控制自己？....你好象不太正常啊。\n"}
            )

          true ->
            meta = conn.character.meta
            updated_meta = PlayerMeta.put_temp(meta, @last_control_key, %{pid: ob})
            conn = put_character(conn, %{conn.character | meta: updated_meta})

            conn
            |> render(
              CommandView,
              "text",
              %{text: "已控制 #{target}，执行：#{cmd}\n"}
            )
        end

      [_] ->
        # 没有 "to"，尝试用上次控制的对象
        meta = conn.character.meta
        last_control = PlayerMeta.get_temp(meta, @last_control_key)

        cond do
          is_nil(last_control) ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "指令格式：f <ID> to <指令>\n"}
            )

          true ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "对 #{inspect(last_control)} 执行：#{arg}\n"}
            )
        end
    end
  end

  defp find_character(_conn, _name) do
    # EX 端尚未建模「按名查找在线角色」的完整链路，此处返回 nil。
    # 待 Presence / 角色查找系统补齐后，此处应返回目标角色的 pid。
    nil
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
