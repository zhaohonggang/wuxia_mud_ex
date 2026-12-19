defmodule Kantele.Character.CheckuserCommand do
  @moduledoc """
  LPC `cmds/adm/checkuser.c` 等价命令。

  查询使用者的某些状态（距上次保存时间）。`checkuser`（检查自己）或
  `checkuser <user>`；需要 admin 授权（Access.adminp/1，对应 LPC
  SECURITY_D->valid_grant(me, "(admin)")）。

  EX 端暂无 last_save 字段与按名查找在线角色的链路（LPC 的 find_player/
  find_living），此处提供命令入口、按名匹配在线角色（通过
  Presence.characters() 遍历）、帮助文本，底层保存时间数据留待后续补齐。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.Presence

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
        do_checkuser(conn, conn.character)

      true ->
        target = find_target(String.trim(arg))

        cond do
          is_nil(target) ->
            conn
            |> render(
              CommandView,
              "text",
              %{text: "你要检查那一位使用者？\n"}
            )

          true ->
            do_checkuser(conn, target)
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp find_target(name) do
    chars = Presence.characters()

    Enum.find(chars, fn char ->
      String.downcase(char.name || "") == String.downcase(name) or
        String.downcase(char.id || "") == String.downcase(name)
    end)
  end

  defp do_checkuser(conn, target) do
    # EX 暂无 last_save 字段，输出占位说明；LPC 侧显示距上次保存时间。
    conn
    |> render(
      CommandView,
      "text",
      %{
        text:
          "#{target.name}(#{target.id}) 的状态：\n" <>
            "  上次保存时间：EX 暂无 last_save 字段，留待后续补齐。\n" <>
            "  在线状态：在线\n" <>
            "\n（EX 检查用户状态系统尚未建模，此为等价占位）\n"
      }
    )
  end
end
