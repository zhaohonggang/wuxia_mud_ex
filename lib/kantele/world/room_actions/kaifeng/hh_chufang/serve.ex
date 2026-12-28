defmodule Kantele.World.RoomActions.Kaifeng.HhChufang.Serve do
  @moduledoc """
  `d/kaifeng/hh_chufang.c::do_serve`（`add_action("do_serve", "serve")`）。

  LPC 原文要点（逐条对齐）：
  - `me->query("family/family_name") != "红花会"` →
    `notify_fail("红花弟子道：你又不是红花会的，走开。\\n")`。
  - `present("rice", this_player())` →
    `notify_fail("吃完了再拿，别浪费食物。\\n")`（查的是**玩家背包**）。
  - `present("soup", this_object())` → 同一句拒绝（查的是**房间地上**）。
  - `query("ricewater") > 0`（`create()` 置 5）→ 广播「红花弟子将热气腾腾的饭菜递到$N手中，笑道：你慢用。\\n」，
    发 `kaifeng:rice` 与 `kaifeng:soup` 各一件，`add("ricewater", -1)`。
  - 否则广播「红花弟子对$N歉声道：嗨，吃的喝的都没了。\\n」。

  `ricewater` 初值 5 对应 LPC `create()` 的 `set("ricewater", 5)`；运行期由
  `Kantele.World.Room.get_state_by_id/2` / `put_state_by_id/3` 读写房间 state。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @rice "kaifeng:rice"
  @soup "kaifeng:soup"
  @ricewater_key "ricewater"
  @default_ricewater 5

  @deny_family "红花弟子道：你又不是红花会的，走开。\n"
  @deny_waste "吃完了再拿，别浪费食物。\n"
  @text_serve "红花弟子将热气腾腾的饭菜递到{npc}手中，笑道：你慢用。\n"
  @text_sold_out "红花弟子对{npc}歉声道：嗨，吃的喝的都没了。\n"

  @impl true
  def run(conn, %{verb: "serve", room_id: room_id}) do
    character = current(conn)

    cond do
      NpcHelpers.family_name(character) != "红花会" ->
        Helpers.render_to_player(conn, @deny_family)

      NpcHelpers.carries?(character, "rice") ->
        Helpers.render_to_player(conn, @deny_waste)

      room_soup?(conn, room_id) ->
        Helpers.render_to_player(conn, @deny_waste)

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

  defp ricewater(conn, room_id) do
    case Map.get(conn.private || %{}, :hh_chufang_ricewater) do
      n when is_integer(n) ->
        n

      _ ->
        case Room.get_state_by_id(room_id, @ricewater_key) do
          n when is_integer(n) -> n
          _ -> @default_ricewater
        end
    end
  end

  # 测试注入钩子：房间地上是否已有汤（对应 LPC present("soup", environment())）。
  # 未注入时落回真实房间物品判定。
  defp room_soup?(conn, room_id) do
    case Map.get(conn.private || %{}, :hh_chufang_room_soup) do
      bool when is_boolean(bool) -> bool
      _ -> NpcHelpers.room_has_item?(room_id, "soup")
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
