defmodule Kantele.World.RoomActions.Foshan.PmRestroom.Close do
  @moduledoc """
  `d/foshan/pm_restroom.c` 的 `do_close`（管理员关门，与 `Open` 成对）。
  
  **数据驱动化（试点）**：行为逻辑与全部文案都在世界数据 `data/world/*.ucl` 的
  `action_config.close`（房间 `foshan:pm_restroom`），由 `Kantele.World.RoomActions.CloseAction`
  读取执行；本模块只保留为注册表入口 / 兼容既有调用点，待调用方统一后清理。
  
  LPC 原文：
  
      int do_close()
      {
              object me = this_player();
  
              if (! query("exits/south"))
                      return notify_fail("门已经是关着的了。\\n");
  
              delete("exits/south");
              message_vision(WHT "$N" WHT "顺手一带，将通向拍卖后厅的"
                             "小门关上了。\\n" NOR, me);
              return 1;
      }
  
  与 `Open` 同样只对 `wiz_level >= 3` 生效；普通玩家返回 `:not_handled`，交回全局
  `CloseCommand`。
  """

  use Kantele.World.RoomAction

  @impl true
  def run(conn, params), do: Kantele.World.RoomActions.CloseAction.run(conn, params)
end
