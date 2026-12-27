defmodule Kantele.World.RoomActions.Taohua.Chufang do
  @moduledoc """
  桃花岛厨房 `d/taohua/chufang.c::do_serve`（`add_action("do_serve", "serve")`）：

  ```c
  if (me->query("family/family_name") != "桃花岛")
          return notify_fail("程英微笑着说道：对不起，你不是岛上的弟子，我不能供饭。\\n");
  if (present("gao", this_player()))
          return notify_fail("程英笑着对你说道：喂！你吃完了再拿呀，可别浪费食物。\\n");
  if (present("zuixian cha", this_object()))
          return notify_fail("程英笑着对你说道：喂！你吃完了再拿呀，可别浪费食物。\\n");
  if (query("ricewater") > 0) {
          message_vision("程英将热气腾腾的饭菜递到$N手中，笑道：你慢用。\\n", me);
          food = new("/d/taohua/obj/gao");
          water = new("/d/taohua/obj/cha");
          food->move(me); water->move(me);
          add("ricewater", -1);
  } else
          message_vision("程英对$N歉声道：对不起，吃的喝的都没了。\\n", me);
  return 1;
  ```

  `create()` 的 `set("ricewater", 5)` 由 `taohua.ucl` 的 `rooms.chufang.state`
  初值承载，运行期读/写 `Room.get_state_by_id/2` 与 `Room.put_state_by_id/3`。
  与 `d/guiyun/chufang.c` 的差异：这里检查玩家背包是否还有 `gao`、
  房间地上是否还有 `zuixian cha`，发的是 `taohua:gao` + `taohua:cha`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Item, as: ItemDef
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.MoveStone

  @family "桃花岛"
  @ricewater_key "ricewater"
  @ricewater_init 5
  @gao "gao"
  @cha "zuixian cha"
  @food_item "taohua:gao"
  @water_item "taohua:cha"

  @not_member "程英微笑着说道：对不起，你不是岛上的弟子，我不能供饭。\n"
  @not_finished "程英笑着对你说道：喂！你吃完了再拿呀，可别浪费食物。\n"
  @serve_vision "程英将热气腾腾的饭菜递到$N手中，笑道：你慢用。\n"
  @empty_vision "程英对$N歉声道：对不起，吃的喝的都没了。\n"

  @impl true
  def run(conn, %{verb: "serve", room_id: room_id}) do
    character = current(conn)

    cond do
      MoveStone.family_name(character) != @family ->
        Helpers.render_to_player(conn, @not_member)

      Helpers.carries?(character, @gao) ->
        Helpers.render_to_player(conn, @not_finished)

      room_has_cha?(room_id) ->
        Helpers.render_to_player(conn, @not_finished)

      true ->
        remaining = ricewater(room_id)

        if remaining > 0 do
          conn
          |> Helpers.broadcast_vision(room_id, @serve_vision)
          |> Helpers.give_item(@food_item)
          |> Helpers.give_item(@water_item)
          |> then(fn c ->
            Room.put_state_by_id(room_id, @ricewater_key, remaining - 1)
            c
          end)
        else
          Helpers.broadcast_vision(conn, room_id, @empty_vision)
        end
    end
  end

  def run(conn, _params), do: conn

  @doc "厨房 `ricewater` 余量（UCL 初值 5，运行期读房间 state）。"
  def ricewater(room_id) do
    case Room.get_state_by_id(room_id, @ricewater_key) do
      n when is_integer(n) -> n
      _ -> @ricewater_init
    end
  end

  @doc "供纯决策/单测使用的门派与持物判定。"
  def eligible?(character, room_has_cha? \\ false) do
    MoveStone.family_name(character) == @family and
      not Helpers.carries?(character, @gao) and
      not room_has_cha?
  end

  defp room_has_cha?(room_id) do
    room_id
    |> Room.item_instances_by_id()
    |> Enum.any?(fn inst -> ItemDef.matches?(ItemDef.instance_item(inst), @cha) end)
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
