defmodule Kantele.World.RoomActions.Quanzhen.Diziju.Pull do
  @moduledoc """
  全真弟子居（`d/quanzhen/diziju.c`）的 `do_pull`（`add_action("do_pull","pull")`）。

  拉 `cabinet` 开 `down`→`quanzhen:mishi`（单向），8 秒后柜子合上挡住入口。

  LPC 原文：

      if (! arg || arg != "cabinet") return notify_fail("你要拉开什么？\\n");
      message_vision("$N使劲把柜子拉开，现出一个洞口...\\n", me);
      set("exits/down", __DIR__"mishi");
      remove_call_out("close");
      call_out("close", 8, this_object());
      // close(room) → message("vision", "柜子又吱吱地回到原地...", room); room->delete("exits/down");

  ## 移植要点

  - 已改为委托 `Kantele.World.RoomActions.PullAction.run/2`，配置下沉到
    `data/world/quanzhen.ucl` 房间 `quanzhen:diziju` 的 `action_config.pull`。
  - LPC 无「已开」守卫，故 UCL 里不设 `already_open`。
  - `remove_call_out("close")` 语义由 `DynamicExit.close_after/4` 的
    `timer_key` 互相顶掉实现（重复拉同一柜子走「已开」分支，
    不会重复登记定时器）。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.PullAction

  @impl true
  def run(conn, params), do: PullAction.run(conn, params)
end
