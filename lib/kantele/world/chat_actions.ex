defmodule Kantele.World.ChatActions do
  @moduledoc """
  LPC `set("chat_msg", ({ (: this_object(), "func" :) ... }))` 中闭包动作的派发器。

  静态 `chats` 只是字符串台词池，闭包动作（说话 + `command("up"/"down"/"go ...")`）
  此前在转换时被丢弃。UCL 顶层新增 `chat_actions = [ { kind = "..." } ]`，
  与 `chats` 合并进同一个 `ChatAction` 台词池随机选取；命中 map 时由本模块
  在 **NPC 进程** 内执行，从而能读房间出口、广播台词并投递 `npc/goto` 自移。

  | `kind` | LPC 原型 |
  |---|---|
  | `"saodi_my_move"` | `d/shaolin/npc/saodi-seng.c::my_move` |
  | `"xingzhe_random_move"` | `d/shaolin/npc/xingzhe.c::random_move` |
  """

  def run(conn, %{"kind" => kind}) when is_binary(kind) do
    case kind do
      "saodi_my_move" -> Kantele.World.ChatActions.Shaolin.saodi_my_move(conn)
      "xingzhe_random_move" -> Kantele.World.ChatActions.Shaolin.xingzhe_random_move(conn)
      _ -> conn
    end
  end

  def run(conn, _action), do: conn
end
