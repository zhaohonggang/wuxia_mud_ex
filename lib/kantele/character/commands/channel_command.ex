defmodule Kantele.Character.ChannelCommand do
  @moduledoc """
  公共频道命令（LPC `adm/daemons/channeld.c::do_channel()`）。

  LPC `channeld.c:300-302` 在**每个**频道动词前检查 `chblk_on`：

      if (me->query("chblk_on"))
          return notify_fail("你的频道被关闭了！\\n");

  EX 的玩家可见频道发布点只有 `general`（本模块）与 `waidi`
  （`WaidiCommand`）；房间 say/chat/emote 与私聊 tell/whisper 走别的通道，
  不受此门约束（与 LPC 的 `message("vision", ...)` 一致）。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.VoteRules

  def general(conn, params) do
    if VoteRules.channel_blocked?(conn.character) do
      conn
      |> render(CommandView, "text", %{text: "你的频道被关闭了！\n"})
      |> prompt(CommandView, "prompt", %{})
      |> assign(:prompt, false)
    else
      conn
      |> publish_message("general", params["text"], [], &publish_error/2)
      |> assign(:prompt, false)
    end
  end

  def publish_error(conn, _error), do: conn
end
