defmodule Kantele.World.RoomActions.Huashan.Init do
  @moduledoc """
  华山区房间 `init()` / `create()` 分支（`#64`，经 `RoomItemInit.on_enter/2` 分发）：

  - 巡山标记：LPC `chaopath2.c` / `lianhua.c` / `shaluo.c` / `siguoya.c` /
    `xiuxishi.c` / `yuntai.c` 的 `init()` 在 `me->query_temp("xunshan")` 为真时
    写 `xunshan/<room>`；本引擎同时兼容 `xunshan/start`（岳不群 `do_xunshan`
    实际设置的键），供巡山任务追踪；
  - `huashan:x`：`create()` 中 `find_object("/clone/lonely/book/dugubook")` 且
    1/5 概率置于石室；以房间 state `dugubook_seeded` 保证只掷一次，
    并经 `SingletonItems.claim/1` 保持全服唯一。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.World.{Room, SingletonItems}
  alias Kantele.World.RoomActions.Huashan.Common

  @xunshan_rooms %{
    "huashan:chaopath2" => "chaoyang",
    "huashan:lianhua" => "lianhua",
    "huashan:shaluo" => "shaluo",
    "huashan:siguoya" => "siguo",
    "huashan:xiuxishi" => "yunu",
    "huashan:yuntai" => "yuntai"
  }

  @dugubook "clone_lib:dugubook"

  def on_enter(conn, room_id) do
    conn = maybe_xunshan_mark(conn, room_id)
    maybe_seed_dugubook(conn, room_id)
  end

  defp maybe_xunshan_mark(conn, room_id) do
    case Map.get(@xunshan_rooms, room_id) do
      nil ->
        conn

      suffix ->
        character = Common.current(conn)
        temp = Common.temp(character)

        if Common.truthy?(Map.get(temp, "xunshan")) or
             Common.truthy?(Map.get(temp, "xunshan/start")) do
          meta = PlayerMeta.put_temp(character.meta, "xunshan/" <> suffix, 1)
          put_character(conn, %{character | meta: meta})
        else
          conn
        end
    end
  end

  defp maybe_seed_dugubook(conn, "huashan:x") do
    if is_nil(Room.get_state_by_id("huashan:x", "dugubook_seeded")) do
      Room.put_state_by_id("huashan:x", "dugubook_seeded", 1)

      if :rand.uniform(5) == 1 and SingletonItems.claim(@dugubook) == :ok do
        Common.spawn_room_item("huashan:x", @dugubook)
      end
    end

    conn
  end

  defp maybe_seed_dugubook(conn, _room_id), do: conn
end
