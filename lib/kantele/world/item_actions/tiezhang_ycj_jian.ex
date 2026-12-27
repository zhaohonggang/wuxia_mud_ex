defmodule Kantele.World.ItemActions.TiezhangYcjJian do
  @moduledoc """
  铁掌帮鱼肠剑（`tiezhang:ycj`）的 `do_jian`（`add_action("do_jian", "jian")`）。

  LPC 原文（`d/tiezhang/obj/ycj.c`）：

      int do_jian(string arg)
      {
              object me = this_player();
              if (!id(arg))
                      return 0;
              message_vision(
      HIR"$N轻轻地捡起鱼肠剑，突然从剑后射出一枚钢针，深深的刺入$N的体内。\\n"NOR, this_player());
              me->unconcious();
              me->move("/d/tiezhang/shanlu-6");
              return 1;
      }

  ## 移植要点

  - arg 不匹配 → `:not_handled`（LPC `return 0`）。
  - `message_vision(..., me)` 含行动者 → `Helpers.broadcast_vision/3`。
  - `me->unconcious()` → `RoomActions.Break.unconcious/1`（qi/jing 清零 + 晕倒）。
  - `me->move("/d/tiezhang/shanlu-6")` → `Helpers.move_to/2`（`tiezhang:shanlu_6`）。
  - 鱼肠剑本身留在原地（LPC 不 destruct、不移动物品）。
  """

  use Kantele.World.ItemAction

  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @vision "$N轻轻地捡起鱼肠剑，突然从剑后射出一枚钢针，深深的刺入$N的体内。\n"
  @target_room "tiezhang:shanlu_6"

  @impl true
  def run(conn, %{trailing: arg, item: item, room_id: room_id}) do
    if is_binary(arg) and String.trim(arg) != "" and Item.matches?(item, arg) do
      conn
      |> Helpers.broadcast_vision(room_id, @vision)
      |> Break.unconcious()
      |> Helpers.move_to(@target_room)
    else
      :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled
end
