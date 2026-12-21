defmodule Kantele.Character.Mudlist2Command do
  @moduledoc """
  LPC `cmds/usr/mudlist2.c` 等价命令。

  列出跟炎黄 Mud 取得联系中的其他 Mud（UDP 直连 DNS 服务器查询）：`mudlist2` / `mudlist2 -U`。

  LPC 逻辑：
  1. 创建 UDP socket 连接（MODE 2），绑定端口 7890
  2. 向 MUD_DNS（118.190.104.241:5567）发送 "mudlist" 查询
  3. 通过 read_callback 接收 JSON 消息，累加到 List
  4. arg == "-U"：重置 List 并重新查询（强制刷新）
  5. List 为空 → 提示 "MUDLIST更新中，请稍后查看"
  6. 输出表格：MUD名称、MUD地址、在线人数、驱动·版本
  7. 调用 me->start_more(output) 分页显示

  EX 端：
  1. EX 暂无 UDP socket / 网络查询机制（LPC cmds/usr/mudlist2.c），此处提供命令入口、
     帮助文本与占位输出，底层网络查询逻辑留待后续补齐
  2. 无需特殊权限（LPC 玩家命令）
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView

  @placeholder "EX 暂无 mudlist2 UDP 网络查询机制（LPC cmds/usr/mudlist2.c）。\n" <>
                 "本指令用于列出目前跟炎黄 Mud 取得联系中的其他 Mud。\n" <>
                 "指令格式：mudlist2 | -U\n" <>
                 "底层网络查询逻辑留待后续补齐。\n"

  def run(conn, %{"arg" => arg}) do
    arg = String.trim(arg || "")

    text =
      cond do
        arg == "" ->
          @placeholder

        arg == "-U" ->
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
