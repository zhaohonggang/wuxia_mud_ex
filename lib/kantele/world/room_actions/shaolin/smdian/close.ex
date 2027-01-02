defmodule Kantele.World.RoomActions.Shaolin.Smdian.Close do
  @moduledoc """
  `d/shaolin/smdian.c` 的 `do_close`（`add_action("do_close", "close")`）。
  
  **数据驱动化（试点）**：行为逻辑与全部文案都在世界数据 `data/world/*.ucl` 的
  `action_config.close`（房间 `shaolin:smdian`），由 `Kantele.World.RoomActions.CloseAction`
  读取执行；本模块只保留为注册表入口 / 兼容既有调用点，待调用方统一后清理。
  
  LPC 原文：
  
      int do_close(string arg)
      {
          if (!query("exits/south"))
              return notify_fail("大门已经是关着的了。\\n");
  
          if (!arg || (arg != "gate" && arg != "south"))
              return notify_fail("你要关什么？\\n");
  
          message_vision(CYN "$N" CYN "朝着僧兵点了点头。\\n" NOR, this_player());
  
          remove_call_out("close_gate");
          call_out("close_gate", 2);
  
          return 1;
      }
  
  关门是延迟 2 秒由 `close_gate` 完成的；`timer_key` 与 `Open` 共用
  `exit_timer:close_gate`，所以 `close` 会顶掉 `open` 的 10 秒定时器。
  """

  use Kantele.World.RoomAction

  @impl true
  def run(conn, params), do: Kantele.World.RoomActions.CloseAction.run(conn, params)
end
