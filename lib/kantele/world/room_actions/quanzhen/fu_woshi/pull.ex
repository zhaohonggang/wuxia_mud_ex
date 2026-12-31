defmodule Kantele.World.RoomActions.Quanzhen.FuWoshi.Pull do
  @moduledoc """
  全真侯员外卧室（`d/quanc/fu-woshi.c`）的 `do_pull`（`add_action("do_pull","pull")`）。

  拉 `drawer` 开 `down`→`quanc:fu-midao`（单向），5 秒后床板合上封住洞口。

  LPC 原文：

      if (! arg || arg != "drawer") return notify_fail("你要拉开什么？\\n");
      message_vision("$N把抽屉拉开...现出一个黑黝黝的洞口。\\n", me);
      set("exits/down", __DIR__"fu-midao");
      remove_call_out("close");
      call_out("close", 5, this_object());
      // close(room) → message("vision", "床板又合了起来...", room); room->delete("exits/down");

  ## 移植要点

  - 已改为委托 `Kantele.World.RoomActions.PullAction.run/2`，配置下沉到
    `data/world/quanzhen.ucl` 房间 `quanc:fu_woshi` 的 `action_config.pull`。
  - LPC 无「已开」守卫，故 UCL 里不设 `already_open`。
  - `remove_call_out("close")` 语义由 `DynamicExit.close_after/4` 的
    `timer_key` 互相顶掉实现。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.PullAction

  @impl true
  def run(conn, params), do: PullAction.run(conn, params)
end
