defmodule Kantele.World.RoomActions.Xiakedao.Init do
  @moduledoc """
  侠客岛房间 `init()` 入口分支（经 `Kantele.World.RoomItemInit.on_enter/2` 分发）：

  - `midao8`：轻功 <= 80 踩中暗纽 → 扣 qi 50 / 伤 qi 50，滚落 `xiakedao:road3`。
  - `road8`：`lvl + random(lvl) <= 40` 踏空 → 扣 qi 50 / 伤 qi 50，滚落 `xiakedao:road5`。
  - `wangyun`：房间 state `caocount` 缺省播种 1（`d/xiakedao/wangyun.c::create`
    的 `set("caocount", 1)`，供 `do_take` 消费）。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Feature.Damage
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @fall_tell "你从山上滚了下来，只觉得浑身无处不疼，还受了几处伤。\n"
  @fall_others "只见%{name}从山上骨碌碌地滚了下来，躺在地上半天爬不起来！\n"

  def on_enter(conn, room_id) do
    cond do
      room_id == "xiakedao:midao8" -> midao8(conn, room_id)
      room_id == "xiakedao:road8" -> road8(conn, room_id)
      room_id == "xiakedao:wangyun" -> seed_caocount(conn, room_id)
      true -> conn
    end
  end

  # d/xiakedao/midao8.c::init
  defp midao8(conn, room_id) do
    character = Helpers.current(conn)
    stats = character.meta.stats || %Stats{}
    dodge = Stats.skill(stats, "dodge")

    if dodge <= 80 do
      fall(conn, room_id, character, "xiakedao:road3", "$N一不小心踩到地上的一个暗纽，... 啊...！\n")
    else
      conn
    end
  end

  # d/xiakedao/road8.c::init
  defp road8(conn, room_id) do
    character = Helpers.current(conn)
    stats = character.meta.stats || %Stats{}
    lvl = Stats.skill(stats, "dodge")
    roll = if lvl > 0, do: :rand.uniform(lvl) - 1, else: 0

    if lvl + roll <= 40 do
      fall(conn, room_id, character, "xiakedao:road5", "$N一不小心脚下踏了个空，... 啊...!\n")
    else
      conn
    end
  end

  defp fall(conn, room_id, character, target_room, vision) do
    {:ok, character} = Damage.receive_damage(character, :qi, 50)
    {:ok, character} = Damage.receive_wound(character, :qi, 50)
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(room_id, vision)
    |> Helpers.move_to(target_room)
    |> Helpers.render_to_player(@fall_tell)
    |> Helpers.broadcast_vision(
      target_room,
      String.replace(@fall_others, "%{name}", character.name),
      exclude_actor: true
    )
  end

  defp seed_caocount(conn, room_id) do
    if is_nil(Room.get_state_by_id(room_id, "caocount")) do
      Room.put_state_by_id(room_id, "caocount", 1)
    end

    conn
  end
end
