defmodule Kantele.World.RoomActions.Huashan.Shanhongpb do
  @moduledoc """
  山洪瀑布 `cross` / `jump stone`（`#64`：`d/huashan/shanhongpb.c`）。

  - `jump stone`：忙/战斗拒绝；`dodge < 240` 拒绝；否则进 `huashan:stone`。
  - `cross`：`dex/2 + random(dex) < 22` 摔进水中（衣衫湿透文案），
    否则穿过瀑布进 `huashan:shandong`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:shanhongpb"

  @impl true
  def run(conn, %{verb: "do_jump", trailing: arg, room_id: @room_id}) do
    character = Common.current(conn)

    cond do
      Common.busy_or_fighting?(character) ->
        Common.render(conn, "你忙完了再说吧！\n")

      String.trim(to_string(arg || "")) != "stone" ->
        Common.render(conn, "你要往哪儿跳？\n")

      Common.skill(character, "dodge") < 240 ->
        Common.render(conn, "你看了看，觉得自己轻功修为有限，不敢贸然跳下。\n")

      true ->
        conn
        |> Common.vision(@room_id, "$N纵身跳下瀑布 ……\n")
        |> Helpers.move_to("huashan:stone")
    end
  end

  def run(conn, %{verb: "do_cross", room_id: @room_id}) do
    character = Common.current(conn)
    dex = Common.dex(character)
    roll = div(dex, 2) + if(dex > 0, do: :rand.uniform(dex) - 1, else: 0)

    if roll < 22 do
      conn
      |> Common.vision(@room_id, "$N望了望奔腾的瀑布，突然一跃，试图穿过瀑布，结果“扑通”一下摔进了水中。\n")
      |> Common.render("你身上的衣服湿透了！\n")
    else
      conn
      |> Common.vision(@room_id, "$N望了望奔腾的瀑布，突然一跃，穿过了瀑布。\n")
      |> Helpers.move_to("huashan:shandong")
    end
  end

  def run(_conn, _params), do: :not_handled
end
