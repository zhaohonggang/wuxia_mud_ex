defmodule Kantele.World.RoomActions.Foshan.Pmc.Look do
  @moduledoc """
  `d/foshan/pmc.c` 的 `do_look(string arg)`。

  LPC 原文：

      int do_look(string arg)
      {
          if (arg != "paizi" && arg != "board")
                  return 0;                      // 非看牌子/看板，放行默认 look

          if (arg == "paizi")
                  return HELP_CMD->main(me, "pm1");  // ← ex 中无 HELP_CMD 等价子系统
          else
                  return HELP_CMD->main(me, "pm2");  // ← 同上
      }

  移植要点：

  - `arg` 不在 `["paizi", "board"]` → 返回 `:not_handled`，交回全局 `look` 命令
    （等价 LPC `return 0`）。
  - `arg == "paizi"` / `arg == "board"` → LPC 调用 `HELP_CMD->main(me, "pm1|pm2")`，
    ex 中暂无等价帮助主题子系统，此处输出提示说明并记为差异
    （见 `foshan_comments.md`）。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @pm1 "[帮助主题 pm1 — HELP_CMD 查询，ex 中暂无等价子系统，待对接。]\n"
  @pm2 "[帮助主题 pm2 — HELP_CMD 查询，ex 中暂无等价子系统，待对接。]\n"

  @impl true
  def run(conn, %{room_id: _room_id, trailing: trailing}) do
    arg = String.trim(trailing || "")

    cond do
      arg == "paizi" ->
        Helpers.render_to_player(conn, @pm1)
        conn

      arg == "board" ->
        Helpers.render_to_player(conn, @pm2)
        conn

      true ->
        # LPC `return 0`：不拦截，放行全局 look
        :not_handled
    end
  end
end
