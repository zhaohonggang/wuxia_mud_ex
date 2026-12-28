defmodule Kantele.World.RoomActions.Mingjiao.Gudi5.Zhuo do
  @moduledoc """
  `d/mingjiao/gudi5.c::do_zhuo`：深潭捉大白鱼。

  - 参数非 `fish` / `大白鱼` → `notify_fail("你要干什么？\\n")`
  - 房间标记 `not_fish` → 鱼已受惊，不可再捉
  - `combat_exp < 100000` → 滑脱、置 `not_fish`
  - 否则 → 给 `mingjiao:fish`、置 `not_fish`
  """
  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @deny "你要干什么？\n"
  @scared "潭中的白鱼已经受惊，全部游至潭底，没法再捉了。\n"
  @try "\n$N静静地伏在岸边，见一条白鱼游至身前，猛然一掌击落。\n"
  @slip "潭中的大白鱼顿时跳起，你忙伸手去抓，虽然碰到了鱼身，却一滑滑脱了。\n\n"
  @caught "潭中的大白鱼顿时跳起，$N连忙伸手抓住，一把把它攥在手心。\n\n"
  @not_fish_key "not_fish"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg)

    if arg not in ["fish", "大白鱼"] do
      Helpers.render_to_player(conn, @deny)
    else
      case Room.get_state_by_id(room_id, @not_fish_key) do
        nil ->
          attempt(conn, room_id)

        false ->
          attempt(conn, room_id)

        _ ->
          Helpers.broadcast_vision(conn, room_id, @scared)
      end
    end
  end

  defp attempt(conn, room_id) do
    conn = Helpers.broadcast_vision(conn, room_id, @try)
    character = Helpers.current(conn)
    stats = character.meta.stats || %{}
    exp = Map.get(stats, :combat_exp) || Map.get(stats, "combat_exp") || 0

    conn =
      if exp < 100_000 do
        Helpers.broadcast_vision(conn, room_id, @slip)
      else
        conn
        |> Helpers.give_item("mingjiao:fish")
        |> Helpers.broadcast_vision(room_id, @caught)
      end

    Room.put_state_by_id(room_id, @not_fish_key, 1)
    conn
  end
end
