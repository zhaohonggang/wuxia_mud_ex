defmodule Kantele.World.RoomActions.Hengyang.CaveFireInit do
  @moduledoc """
  衡阳水莲洞三间房 `init()` 的「随身带火折」分支（经 `RoomItemInit.on_enter/2` 进入）：

  - `d/hengyang/zigai1.c::init()`：带 `fire` → 开 `west`→`hengyang:zigai4`
    （LPC 同时改 long；UCL 已固化点火后的长描述）。
  - `d/hengyang/zigai2.c::init()`：带 `fire` → 开 `north`→`hengyang:zigai3`
    （UCL 另已有 `up`→`zigai3`，本分支补 LPC 原方向名）。
  - `d/hengyang/zigai4.c::init()`：带 `fire` → 置玩家临时标记 `marks/点`；
    不带则删除该标记（对应 `use fire` / `zou` 的入门豁免）。

  LPC 三处均无定时关闭，由房间 `reset()` 回收；这里同样只开不关。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Helpers

  @mark_key "marks/点"

  def on_enter(conn, room_id) do
    char = Helpers.current(conn)

    if Helpers.carries?(char, "fire") do
      case room_id do
        "hengyang:zigai1" ->
          DynamicExit.open(conn, room_id, "west", "hengyang:zigai4", "")

        "hengyang:zigai2" ->
          DynamicExit.open(conn, room_id, "north", "hengyang:zigai3", "")

        "hengyang:zigai4" ->
          set_mark(conn, char)

        _ ->
          conn
      end
    else
      if room_id == "hengyang:zigai4", do: delete_mark(conn, char), else: conn
    end
  end

  defp set_mark(conn, char) do
    meta = PlayerMeta.put_temp(char.meta || %PlayerMeta{}, @mark_key, 1)
    put_character(conn, %{char | meta: meta})
  end

  defp delete_mark(conn, char) do
    meta = PlayerMeta.delete_temp(char.meta || %PlayerMeta{}, @mark_key)
    put_character(conn, %{char | meta: meta})
  end
end
