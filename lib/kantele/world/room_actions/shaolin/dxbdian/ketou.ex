defmodule Kantele.World.RoomActions.Shaolin.Dxbdian.Ketou do
  @moduledoc """
  `d/shaolin/dxbdian.c` 的 `do_ketou`（`add_action("do_ketou", "ketou")`）。

  LPC 原文要点：

  - 进房 `init()` 置 `temp["ketou_times"] = 50`（由
    `Kantele.World.RoomActions.Shaolin.Init` 落地）；离房时 `valid_leave` 清除。
  - `jing < 30` → `notify_fail("突然你感到一阵恍惚，看来再难以继续磕头。\n")`
  - `ketou_times == 0` → 广播「磕头磕得晕了过去」、重置 `random(50)`、昏厥
  - 否则 `add_temp("ketou_times", -1)` + 跪拜广播
  - `random(100) == 37` 且身上无 `silk` 且房间 `book_count >= 1`：
    房间 `book_count - 1`、生成 `book-silk` 落入本房、私发薄绢掉落的提示
  - `force` 在 30..100 且身上有 `silk`：扣 `jing` 20、`improve_skill("force",
    1 + random(con))`、`random(5)==0` 提示佛祖点拨

  `book_count` 缺省按 1（LPC `set("book_count", 1)`），UCL 亦显式播种。
  """

  use Kantele.World.RoomAction

  alias Kantele.Feature.Damage
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support

  @silk_item "clone_lib:book_silk"
  @book_count_key "book_count"

  @tired "突然你感到一阵恍惚，看来再难以继续磕头。\n"
  @faint_vision "\n$N磕头磕得晕了过去。\n"
  @kowtow_vision "$N虔诚地跪下来，在如来佛祖面前磕头。\n"
  @drop_text "\n突然你面前「啪」地一声掉下一束羊皮线穿起来的薄绢。\n"
  @hint_text "冥冥之中，你似乎觉得佛祖在点拨你在内功方面的疑难。\n"

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = Support.current(conn)

    if (Map.get(character.meta.vitals, :jing, 0) || 0) < 30 do
      Helpers.render_to_player(conn, @tired)
    else
      times = Support.temp_int(character, "ketou_times")

      if times == 0 do
        conn
        |> Helpers.broadcast_vision(room_id, @faint_vision)
        |> tmp_reset_and_faint(character)
      else
        kowtow(conn, room_id, character, times - 1)
      end
    end
  end

  defp tmp_reset_and_faint(conn, character) do
    character = Support.put_temp(character, "ketou_times", Support.random(50))

    conn
    |> Support.save(character)
    |> Support.unconcious()
  end

  defp kowtow(conn, room_id, character, times_left) do
    character = Support.put_temp(character, "ketou_times", times_left)
    conn = conn |> Support.save(character) |> Helpers.broadcast_vision(room_id, @kowtow_vision)

    if Support.random(100) == 37 and not Helpers.carries?(character, "silk") and
         book_count(room_id) >= 1 do
      Room.put_state_by_id(room_id, @book_count_key, book_count(room_id) - 1)
      drop_silk(room_id)
      conn = Helpers.render_to_player(conn, @drop_text)
      force_kowtow(conn, room_id, character)
    else
      force_kowtow(conn, room_id, character)
    end
  end

  defp force_kowtow(conn, _room_id, character) do
    force = Support.skill(character, "force")

    if force >= 30 and force <= 100 and Helpers.carries?(character, "silk") do
      add = 1 + Support.random(Support.attr(character, :con))

      stats =
        case Damage.receive_damage(character, "jing", 20) do
          {:ok, damaged} -> damaged.meta.stats
          _ -> character.meta.stats
        end

      stats = Support.improve(stats, "force", add)
      character = %{character | meta: %{character.meta | stats: stats}}
      conn = Support.save(conn, character)

      if Support.random(5) == 0, do: Helpers.render_to_player(conn, @hint_text), else: conn
    else
      conn
    end
  end

  defp drop_silk(room_id) do
    instance = %Kalevala.World.Item.Instance{
      id: Kalevala.World.Item.Instance.generate_id(),
      item_id: @silk_item,
      created_at: DateTime.utc_now()
    }

    Room.add_item(room_id, instance)
  end

  defp book_count(room_id) do
    case Room.get_state_by_id(room_id, @book_count_key) do
      n when is_integer(n) -> n
      _ -> 1
    end
  end
end
