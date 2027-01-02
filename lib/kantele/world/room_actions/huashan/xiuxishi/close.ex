defmodule Kantele.World.RoomActions.Huashan.Xiuxishi.Close do
  @moduledoc """
  `d/huashan/xiuxishi.c` 的 `do_close`（与 `Open` 成对，双向门手动关闭）。
  
  **数据驱动化（试点）**：行为逻辑与全部文案都在世界数据 `data/world/*.ucl` 的
  `action_config.close`（房间 `huashan:xiuxishi`），由 `Kantele.World.RoomActions.CloseAction`
  读取执行；本模块只保留为注册表入口 / 兼容既有调用点，待调用方统一后清理。
  
  LPC 原文：
  
      int do_close(string arg)
      {
          object room;
  
          if (!arg || (arg != "men" && arg != "door"))
              return notify_fail("你要关什么？\\n");
  
          if (!query("exits/west"))
              return notify_fail("门已经是关着的了。\\n");
  
          message_vision("$N一伸手，把门关上了。\\n", this_player());
  
          if(!( room = find_object(__DIR__"xiaolu2")) )
              room = load_object(__DIR__"xiaolu2");
  
          if(objectp(room))
          {
                      message("vision", "门被人从里面关上了。\\n", room);
              delete("exits/west");
              room->delete("exits/east");
          }
  
          return 1;
      }
  """

  use Kantele.World.RoomAction

  @impl true
  def run(conn, params), do: Kantele.World.RoomActions.CloseAction.run(conn, params)
end
