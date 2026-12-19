defmodule Kantele.Character.GuileiCommand do
  @moduledoc """
  LPC `cmds/adm/guilei.c` 等价命令。

  对指定路径下的房间/NPC/物品文件进行属性归类。
  `guilei <路径> <room|npc|obj>`；需要 admin 授权（Access.adminp/1，
  对应 LPC SECURITY_D->valid_grant(me, "(admin)")）。

  EX 端暂无 LPC 风格的文件系统与 /log/static 归类日志，此处提供
  命令入口、参数校验与帮助文本，底层归类逻辑留待后续补齐。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView

  @valid_types ["room", "npc", "obj"]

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
        |> render(
          CommandView,
          "text",
          %{text: "格式：guilei <路径> room|npc|obj\n"}
        )

      true ->
        parts = String.split(String.trim(arg), " ", parts: 2)

        if length(parts) == 2 do
          [dir, type] = parts
          do_guilei(conn, dir, type)
        else
          conn
          |> render(
            CommandView,
            "text",
            %{text: "格式：guilei <路径> room|npc|obj\n"}
          )
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp do_guilei(conn, dir, type) do
    cond do
      not (type in @valid_types) ->
        conn
        |> render(
          CommandView,
          "text",
          %{text: "格式：guilei <路径> room|npc|obj\n"}
        )

      not File.dir?(dir) ->
        conn
        |> render(
          CommandView,
          "text",
          %{text: "没有#{dir}这个路径。\n"}
        )

      true ->
        normalized = if String.ends_with?(dir, "/"), do: dir, else: dir <> "/"
        conn
        |> render(
          CommandView,
          "text",
          %{
            text:
              "整理归类#{type_name(type)}档案中，请稍候...\n" <>
                "开始检查目录#{normalized}下面的所有文件。\n" <>
                "EX 暂无 guilei 归类系统（LPC 的房间/NPC/物品属性归类到 /log/static/），\n" <>
                "此为等价占位，底层逻辑留待后续补齐。\n"
          }
        )
    end
  end

  defp type_name("room"), do: "房间"
  defp type_name("npc"), do: "NPC"
  defp type_name("obj"), do: "物品"
end
