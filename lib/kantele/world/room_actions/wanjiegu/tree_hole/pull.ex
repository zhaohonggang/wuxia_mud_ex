defmodule Kantele.World.RoomActions.Wanjiegu.TreeHole.Pull do
  @moduledoc """
  万劫谷树洞（`d/wanjiegu/tree_hole.c`）的 `do_pull`（`add_action("do_pull","pull")`）。

  拉 `大铁环`/`ring` 开 `enter`→`wanjiegu:tunnel1`（单向），10 秒后木板盖住洞口。

  LPC 原文：

      if( !arg ) return 0;
      if( arg != "大铁环" && arg != "ring" ) return 0;
      message_vision("$N用劲拉起大铁环，拎起一块木板，下面露出一洞.\\n", me);
      set("exits/enter", __DIR__ "tunnel1");
      call_out("close_passage", 10);
      // close_passage() → if(!query("exits/enter")) return; delete("exits/enter");
      //   message("vision","木板晃了晃，将下面的洞口盖住了.\\n", this_object());

  LPC 对无参/错词 `return 0`（静默），这里改为渲染「你要拉什么？」提示。`enter`
  为非标准方向键；开门由本 handler 负责，穿行（移动命令）不在本批范围（与其它
  动态出口批次一致）。

  ## 移植要点

  - 已改为委托 `Kantele.World.RoomActions.PullAction.run/2`，配置下沉到
    `data/world/wanjiegu.ucl` 房间 `wanjiegu:tree_hole` 的 `action_config.pull`。
  - LPC 无「已开」守卫，故 UCL 里不设 `already_open`。
  - `call_out("close_passage", 10)` 语义由 `DynamicExit.close_after/4` 的
    `timer_key` 互相顶掉实现。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.PullAction

  @impl true
  def run(conn, params), do: PullAction.run(conn, params)
end
