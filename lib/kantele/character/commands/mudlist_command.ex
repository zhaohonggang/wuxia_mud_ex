defmodule Kantele.Character.MudlistCommand do
  @moduledoc """
  LPC `cmds/usr/mudlist.c` 等价命令。

  列出跟本 Mud 取得联系的其他 Mud：`mudlist` / `mudlist sites` / `mudlist all` / `mudlist <MUD名>`。

  LPC 逻辑：
  1. 检查 DNS_MASTER 是否载入，未载入 → 提示网络精灵未载入
  2. 查询 mud_list = DNS_MASTER->query_muds()
  3. 无 arg：过滤 MUDLIB 相同的正式分站
  4. arg == "sites"：列出所有分站
  5. arg == "all"：列出所有 Mud
  6. 其他：按 MUD 名前缀过滤
  7. 输出表格：MUD名、中文名称、国际网路位址、端口、人数
  8. 调用 me->start_more(output) 分页显示

  EX 端：
  1. EX 暂无 DNS_MASTER / 网络精灵机制（LPC cmds/usr/mudlist.c），此处提供命令入口、
     帮助文本与占位输出，底层网络查询逻辑留待后续补齐
  2. 无需特殊权限（LPC 玩家命令）
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView

  @placeholder "EX 暂无 mudlist 网络查询机制（LPC cmds/usr/mudlist.c）。\n" <>
                 "本指令用于列出跟本 Mud 取得联系的其他 Mud。\n" <>
                 "指令格式：mudlist | sites | all | <MUD名>\n" <>
                 "底层网络查询逻辑留待后续补齐。\n"

  def run(conn, %{"arg" => arg}) do
    arg = String.trim(arg || "")

    text =
      cond do
        arg == "" ->
          @placeholder

        arg == "sites" ->
          @placeholder

        arg == "all" ->
          @placeholder

        true ->
          @placeholder
      end

    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end
end
