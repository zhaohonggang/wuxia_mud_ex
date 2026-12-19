defmodule Kantele.Character.DumpCommand do
  @moduledoc """
  LPC `cmds/adm/dump.c` 等价命令。

  Dump 所有对象的 stats 到根目录名为 OBJ_DUMP 的文件。`dump`；
  LPC 源码中无显式权限检查（仅注释 `should be admin cmd?`），EX 侧
  保持一致，不加额外门控。

  EX 端暂无 LPC 的 dumpallobj()/OBJ_DUMP 文件系统，此处提供命令入口、
  基于 Presence.characters() 的对象等价列表与帮助文本，底层 dump
  逻辑留待后续补齐。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Presence

  @obj_dump "OBJ_DUMP"

  def run(conn, %{"arg" => arg}) do
    cond do
      arg != nil and String.trim(arg) != "" ->
        conn
        |> render(
          CommandView,
          "text",
          %{text: "指令格式：dump\n\nDump 所有对象的 stats 到根目录名为 OBJ_DUMP 的文件。\n（EX dump 系统尚未建模，此为等价占位）\n"}
        )

      true ->
        do_dump(conn)
    end
  end

  def run(conn, %{}) do
    do_dump(conn)
  end

  defp do_dump(conn) do
    chars = Presence.characters()

    lines =
      Enum.map_join(chars, "", fn char ->
        "#{char.id}\t#{char.name}\t#{char.room_id || ""}\n"
      end)

    output =
      "dumpallobj() 执行中，将所有对象 stats dump 到 #{@obj_dump}...\n" <>
        lines <>
        "dump all obj to #{@obj_dump}...ok\n" <>
        "\n（EX dump 系统尚未建模，以上对象列表基于 Presence.characters() 等价，底层文件写入留待后续补齐）\n"

    conn
    |> render(CommandView, "text", %{text: output})
  end
end
