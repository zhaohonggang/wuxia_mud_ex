defmodule Kantele.World.RoomActions.Huashan.Jzroad5 do
  @moduledoc """
  中条山密林 `use fire` / `zuan`（`#64`：`d/huashan/jzroad5.c`）。

  `use fire` 需背包有火折（`present("fire", me)`），置玩家 temp `"marks/钻1" = 1`；
  `zuan` 凭该标记进 `huashan:jzroad6` 并清除标记，否则「你想往哪儿钻?!」。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:jzroad5"
  @mark "marks/钻1"
  @target "huashan:jzroad6"

  @impl true
  def run(conn, %{verb: "do_use", trailing: arg, room_id: @room_id}) do
    character = Common.current(conn)

    if String.trim(to_string(arg || "")) == "fire" and Helpers.carries?(character, "fire") do
      conn
      |> Common.render(
        "你点燃了火折，发现是一围大树，被削去树皮的树干上书“中条山”三字。\n" <>
          "侧边一个树洞，似乎可以钻(zuan)过去。\n"
      )
      |> Common.put_temp(@mark, 1)
    else
      :not_handled
    end
  end

  def run(conn, %{verb: "do_zuan", room_id: @room_id}) do
    character = Common.current(conn)

    if Common.truthy?(Map.get(Common.temp(character), @mark)) do
      conn
      |> Common.vision(@room_id, "$N侧身滋溜一下钻进树洞不见了。\n")
      |> Helpers.move_to(@target)
      |> Common.vision(@target, "$N从树里钻了出来。\n")
      |> Common.delete_temp(@mark)
    else
      Common.render(conn, "你想往哪儿钻?!\n")
    end
  end

  def run(_conn, _params), do: :not_handled
end
