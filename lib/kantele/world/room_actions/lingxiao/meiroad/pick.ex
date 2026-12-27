defmodule Kantele.World.RoomActions.Lingxiao.Meiroad.Pick do
  @moduledoc """
  `d/lingxiao/meiroad1.c` / `meiroad2.c` / `meiroad3.c` / `qianyuan.c` 的 `do_pick`
  （`actions = { pick = "do_pick" }`）。

  LPC 原文：

      int do_pick(string arg)
      {
          object me = this_player();
          object ob;

          if (arg == "mei hua" || arg == "meihua")
          {
              ob = new(__DIR__"obj/meihua");
              ob->move(me);
              message_vision("$N从路旁的树上摘了一朵" + ob->query("name") + "。\n", me);
          }

          return 1;
      }

  - arg == "mei hua" 或 "meihua" → 广播摘花文案（按房间不同梅色）
  - 其它参数 → 静默放行（不拦截全局 `pick`，因为 pick 不是全局命令）
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @flowers %{
    "lingxiao:meiroad1" => "白梅",
    "lingxiao:meiroad2" => "红梅",
    "lingxiao:meiroad3" => "绿梅",
    "lingxiao:qianyuan" => "墨梅"
  }

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg)

    cond do
      arg in ["mei hua", "meihua"] ->
        flower = Map.get(@flowers, room_id, "梅花")
        Helpers.broadcast_vision(conn, room_id, "{npc}从路旁的树上摘了一朵#{flower}。\n")

      true ->
        conn
    end
  end

end
