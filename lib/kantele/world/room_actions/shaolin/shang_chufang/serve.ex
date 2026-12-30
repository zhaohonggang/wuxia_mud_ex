defmodule Kantele.World.RoomActions.Shaolin.ShangChufang.Serve do
  @moduledoc """
  `d/shaolin/shang_chufang.c` 的 `do_serve`（商家堡后院厨房领饭）。

  与 `Kantele.World.NpcActions.Serve`（梅庄/郭府厨师）**不是同一函数**：
  本房是 `add_action("do_serve", "serve")` 的房间 handler，判定「商家堡弟子」
  与房间 `ricewater` 余量（初值 5），发 `shaolin:food` + `shaolin:soup`
  各一份并 `add("ricewater", -1)`；余量为 0 时播「吃的喝的都没了」。

  LPC 的 `present("soup", this_object())` 检查本房地面是否已有汤（防止重复
  领），ex 以房间 item_instances 匹配 `"soup"` 等价实现。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Item
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support

  @ricewater_key "ricewater"
  @default_ricewater 5

  @not_family "厨师大眼一瞪，说道：你又不是商家堡的，吃白食啊？\n"
  @already "厨师眉头一皱，说道：吃完了再拿，别浪费食物。\n"
  @served "厨师将热气腾腾的饭菜递到你手中，笑道：你慢用。\n"
  @empty_vision "厨师对$N歉声道：嗨，吃的喝的都没了。\n"

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = Support.current(conn)
    family = Map.get(character.meta || %{}, :family) || %{}

    cond do
      Map.get(family, :name) != "商家堡" ->
          Helpers.render_to_player(conn, @not_family)

      Helpers.carries?(character, "tangcu liji") or soup_in_room?(room_id) ->
          Helpers.render_to_player(conn, @already)

      ricewater(room_id) > 0 ->
          Room.put_state_by_id(room_id, @ricewater_key, ricewater(room_id) - 1)

          conn
          |> Helpers.give_item("shaolin:food")
          |> Helpers.give_item("shaolin:soup")
          |> Helpers.broadcast_vision(room_id, @served)

      true ->
          Helpers.broadcast_vision(conn, room_id, @empty_vision)
    end
  end

  defp ricewater(room_id) do
    case Room.get_state_by_id(room_id, @ricewater_key) do
      n when is_integer(n) -> n
      _ -> @default_ricewater
    end
  end

  defp soup_in_room?(room_id) do
    Enum.any?(Room.item_instances_by_id(room_id), fn inst ->
      Item.matches?(Item.instance_item(inst), "soup")
    end)
  end
end
