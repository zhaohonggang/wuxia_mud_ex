defmodule Kantele.World.RoomActions.Huashan.Chufang.Serve do
  @moduledoc """
  华山厨房 `serve`（`#64`：`d/huashan/chufang.c::do_serve`）。

  - 非华山派弟子 → 「小师妹道：你不是华山派弟子，不能拿取食物。」
  - 背包或房间已有 `rice` → 「小师妹道：吃完了再拿，别浪费食物。」
  - 房间 state `ricewater` 默认 5（`reset()` 恢复 5），>0 时给 `huashan:rice` +
    `huashan:soup` 并减 1；否则播「嗨，吃的喝的都没了。」
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:chufang"
  @ricewater "ricewater"
  @default_ricewater 5

  @impl true
  def run(conn, %{verb: "do_serve", room_id: @room_id}) do
    character = Common.current(conn)
    family = (character.meta && character.meta.family) || %{}

    cond do
      Map.get(family, :name) != "华山派" ->
        Common.render(conn, "小师妹道：你不是华山派弟子，不能拿取食物。\n")

      carries_rice?(character) or room_has_rice?() ->
        Common.render(conn, "小师妹道：吃完了再拿，别浪费食物。\n")

      true ->
        remaining = room_ricewater()

        if remaining > 0 do
          Common.put_room_state(@room_id, @ricewater, remaining - 1)

          conn
          |> Common.vision(@room_id, "小师妹连声答应，给$N一碗黄米饭和一碗鲜菇汤。\n")
          |> Helpers.give_item("huashan:rice")
          |> Helpers.give_item("huashan:soup")
        else
          Common.vision(conn, @room_id, "小师妹对$N歉声道: 嗨，吃的喝的都没了。\n")
        end
    end
  end

  def run(_conn, _params), do: :not_handled

  defp room_ricewater do
    value = Common.get_room_state(@room_id, @ricewater)
    if is_integer(value), do: value, else: @default_ricewater
  end

  defp carries_rice?(character), do: Helpers.carries?(character, "rice")

  defp room_has_rice? do
    @room_id
    |> Kantele.World.Room.item_instances_by_id()
    |> Enum.any?(fn instance ->
      case Kantele.World.Room.load_item(instance) do
        %{name: name} when is_binary(name) -> name == "黄米饭"
        _ -> Map.get(instance, :item_id) == "huashan:rice"
      end
    end)
  end
end
