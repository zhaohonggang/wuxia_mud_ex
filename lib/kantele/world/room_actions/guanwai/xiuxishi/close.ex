defmodule Kantele.World.RoomActions.Guanwai.Xiuxishi.Close do
  @moduledoc """
  `d/guanwai/xiuxishi.c` 的 `do_close`（与 `Open` 成对，双向门手动关闭）。
  
  **数据驱动化（试点）**：行为逻辑与全部文案都在世界数据 `data/world/*.ucl` 的
  `action_config.close`（房间 `guanwai:xiuxishi`），由 `Kantele.World.RoomActions.CloseAction`
  读取执行；本模块只保留为注册表入口 / 兼容既有调用点，待调用方统一后清理。
  
  LPC 原文：
  
      int do_close(string arg)
      {
              object room;
  
              if(!( room = find_object(__DIR__"jingxiu")) )
                      room = load_object(__DIR__"jingxiu");
  
              if (!arg || (arg != "men" && arg != "door"))
                      return notify_fail("你要关什么？\\n");
  
              if (!query("exits/north"))
                      return notify_fail("门已经是关着的了。\\n");
  
              message_vision("$N轻手轻脚的把门关上了。\\n", this_player());
              delete("exits/north");
  
              if(objectp(room))
              {
                      room->delete("exits/south");
                      message("vision", "门被人从里面关上了了。\\n", room);
              }
  
              return 1;
      }
  
  移植要点（含 LPC 笔误「关上了了」逐字保留、不取消 `open` 的定时器等）见
  `CloseAction` 表项注释与 `test/kantele/world/room_actions_close_test.exs`。
  """

  use Kantele.World.RoomAction

  @impl true
  def run(conn, params), do: Kantele.World.RoomActions.CloseAction.run(conn, params)
end
