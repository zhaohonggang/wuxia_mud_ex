defmodule Kantele.Character.CacheCommand do
  @moduledoc """
  LPC `cmds/adm/cache.c` 等价命令。

  缓存所有玩家基本数据。`cache -all`；需要 admin 授权（Access.adminp/1，
  对应 LPC SECURITY_D->valid_grant(me, "(admin)")）。

  EX 端暂无 CACHE_D 与登录目录文件系统（LPC 的 CACHE_D->init_db/insert、
  DATA_DIR/login/*.o），此处提供命令入口、系统广播、进度显示与帮助文本，
  底层缓存数据留待后续补齐。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.Presence

  @sep "-------------------------------------------------------------------------\n"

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
          %{
            text: "指令格式：cache -all\n\n缓存玩家数据到 data/db.sqlite\n（EX 缓存系统尚未建模，此为等价占位）\n"
          }
        )

      true ->
        trimmed = String.trim(arg)

        cond do
          trimmed == "-all" ->
            do_cache(conn)

          true ->
            conn
            |> render(
              CommandView,
              "text",
              %{
                text: "指令格式：cache -all\n"
              }
            )
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  defp do_cache(conn) do
    chars = Presence.characters()

    output =
      "系统进行数据处理中，请耐心等候...\n" <>
        "系统开始缓存所有玩家基本数据...\n" <>
        @sep <>
        Enum.map_join(chars, "", fn char ->
          "缓存 #{char.name}(#{char.id})... 完成\n"
        end) <>
        @sep <>
        "缓存完成，共 #{length(chars)} 位玩家数据已处理。\n" <>
        "\n（EX 缓存系统尚未建模，以上为等价占位，底层数据留待后续补齐）\n"

    conn
    |> render(CommandView, "text", %{text: output})
  end
end
