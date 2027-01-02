defmodule Kantele.World.RoomActions.Lingxiao.Gate.Close do
  @moduledoc """
  `d/lingxiao/gate.c` 的 `do_close`（`add_action("do_close", "close")`）。
  
  **数据驱动化（试点）**：行为逻辑与全部文案都在世界数据 `data/world/*.ucl` 的
  `action_config.close`（房间 `lingxiao:gate`），由 `Kantele.World.RoomActions.CloseAction`
  读取执行；本模块只保留为注册表入口 / 兼容既有调用点，待调用方统一后清理。
  
  LPC 原文：
  
      int do_close(string arg)
      {
              if (! query("exits/south"))
                      return notify_fail("吊桥已经是关着的了。\\n");
  
              if (!arg || (arg != "bridge" && arg != "south"))
                      return notify_fail("你要关什么？\\n");
  
              message_vision(HIY "$N" HIY "朝凌霄弟子招了一下手，几位弟子点了点"
                             "头，上前将吊桥吊了上去。\\n" NOR, this_player());
  
              remove_call_out("close_bridge");
              call_out("close_bridge", 2);
  
              return 1;
      }
  
  关桥是延迟 2 秒由 `close_bridge` 完成的；`timer_key` 与 `Open` 共用
  `exit_timer:close_bridge`，所以 `close` 会顶掉 `open` 的 10 秒定时器。
  """

  use Kantele.World.RoomAction

  @impl true
  def run(conn, params), do: Kantele.World.RoomActions.CloseAction.run(conn, params)
end
