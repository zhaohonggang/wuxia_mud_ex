defmodule Kantele.World.RoomActions.Foshan.PmRestroom.Look do
  @moduledoc """
  `d/foshan/pm_restroom.c` 的 `do_look(string arg)`。

  LPC 原文：

      int do_look(string arg)
      {
          if (arg != "paizi")
                  return 0;                      // 非看牌子，放行默认 look

          if (! query("exits/south"))
          {
                  write("现在尚未到拍卖店铺的时间。\n");
                  return 1;                      // 南门未开，提示并拦截
          }

          shop_record = SHOP_D->query_shop();    // ← ex 中无 SHOP_D 等价子系统
          // … 输出店铺拍卖底价表 …
          return 1;
      }

  移植要点：

  - `arg != "paizi"` → 返回 `:not_handled`，交回全局 `look` 命令（等价 LPC `return 0`）。
  - `arg == "paizi"` 且南门未开 → 输出「现在尚未到拍卖店铺的时间。」并拦截。
  - `arg == "paizi"` 且南门已开 → 应输出店铺拍卖底价表，依赖 `SHOP_D->query_shop()`，
    ex 中暂无等价子系统，此处输出提示说明并记为差异（见 `foshan_comments.md`）。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Helpers

  @not_yet "现在尚未到拍卖店铺的时间。\n"
  @auction_hint "[店铺拍卖底价表 — SHOP_D 查询，ex 中暂无等价子系统，待对接。]\n"

  @impl true
  def run(conn, %{room_id: room_id, trailing: trailing}) do
    arg = String.trim(trailing || "")

    cond do
      arg != "paizi" ->
        # LPC `return 0`：不拦截，放行全局 look
        :not_handled

      DynamicExit.open?(room_id, "south") ->
        # LPC 分支：SHOP_D 查询底价表，ex 中暂无对应子系统
        Helpers.render_to_player(conn, @auction_hint)
        conn

      true ->
        # LPC 分支：南门未开，提示并拦截
        Helpers.render_to_player(conn, @not_yet)
        conn
    end
  end
end
