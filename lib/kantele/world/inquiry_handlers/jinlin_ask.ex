defmodule Kantele.World.InquiryHandlers.JinlinAsk do
  @moduledoc """
  鲁班五行童子金临 `d/room/npc/jinlin.c::accept_ask`。

  LPC 原文：

      int accept_ask(object who, string topic) {
              message_vision("$N半答不理的说：有啥事问我师傅去，别烦我。\\n",
                             this_object());
              return 1;
      }

  任意话题均回同一句房间广播（忽略 topic，不扣物品）。UCL 端
  `characters.jinlin.inquiries` 用空串键 `""` 命中任意非空 ask 关键词，
  绑定 `{ kind = "jinlin_ask" }`。
  """

  alias Kantele.World.RoomActions.Helpers

  @vision "$N半答不理的说：有啥事问我师傅去，别烦我。\n"

  def run(conn, _config, data) when is_map(data) do
    character = current(conn)

    if Map.get(data, :asker_id) == character.id do
      Helpers.broadcast_vision(conn, character.room_id, @vision)
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
