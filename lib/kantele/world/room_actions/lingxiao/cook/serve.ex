defmodule Kantele.World.RoomActions.Lingxiao.Cook.Serve do
  @moduledoc """
  `d/lingxiao/cook.c` 的 `do_serve`（`actions = { serve = "do_serve" }`）。

  LPC 原文：

      int do_serve()
      {
          object me = this_player();

          if (me->query("family/family_name") != "凌霄城")
              return notify_fail(CYN "凌霄弟子道：" NOR);

          if (present("rice", this_player()))
              return notify_fail("...");

          if (query("ricewater") > 0)
          {
              message_vision(CYN "凌霄弟子将热气腾腾的饭菜递到你手中，笑道：你慢用。\n" NOR, me);
              // give rice + soup
              add("ricewater", -1);
          }
          else
          {
              message_vision(CYN "凌霄弟子对$N歉声道：嗨，吃的喝的都没了。\n" NOR, me);
          }

          return 1;
      }

  - 非凌霄城门派 → notify_fail 被拒绝
  - 身上已有 rice → notify_fail（已有食物）
  - 房间 ricewater > 0 → 广播递送文案，发 lingxiao:rice + lingxiao:soup，ricewater -1
  - 否则 → 广播售罄文案
  """
  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @family "凌霄城"
  @rice "lingxiao:rice"
  @soup "lingxiao:soup"
  @ricewater_key "ricewater"
  @default_ricewater 5

  @deny_family "凌霄弟子道：你不是本派弟子，不能在这里取食。\n"
  @deny_has_rice "凌霄弟子道：你身上已有饭菜，吃完了再来吧。\n"
  @text_serve "凌霄弟子将热气腾腾的饭菜递到{npc}手中，笑道：你慢用。\n"
  @text_sold_out "凌霄弟子对{npc}歉声道：嗨，吃的喝的都没了。\n"

  @impl true
  def run(conn, %{verb: "serve", room_id: room_id}) do
    character = current(conn)

    cond do
      family_name(character) != @family ->
        Helpers.render_to_player(conn, @deny_family)

      Helpers.carries?(character, "rice") ->
        Helpers.render_to_player(conn, @deny_has_rice)

      true ->
        serve(conn, room_id, ricewater(conn, room_id))
    end
  end

  def run(conn, _params), do: conn

  defp serve(conn, room_id, remaining) when remaining > 0 do
    conn
    |> Helpers.broadcast_vision(room_id, @text_serve)
    |> Helpers.give_item(@rice)
    |> Helpers.give_item(@soup)
    |> then(fn c ->
      Room.put_state_by_id(room_id, @ricewater_key, remaining - 1)
      c
    end)
  end

  defp serve(conn, room_id, _remaining),
    do: Helpers.broadcast_vision(conn, room_id, @text_sold_out)

  defp ricewater(_conn, room_id) do
    case Room.get_state_by_id(room_id, @ricewater_key) do
      n when is_integer(n) -> n
      _ -> @default_ricewater
    end
  end

  defp family_name(character) do
    character.meta.env["family/family_name"] || character.meta.family
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
