defmodule Kantele.World.RoomActions.Xiakedao.Chashi.Sit do
  @moduledoc """
  侠客岛茶室（`d/xiakedao/chashi.c`）的 `do_sit`（`add_action("do_sit", "sit")`）。

  LPC 原文：

      int do_sit(string arg)
      {
              if (! arg || (arg != "chair"))
                      return notify_fail("你要坐什么上面？\\n");

              if (this_player()->query_temp("marks/sit"))
                      return notify_fail("你已经有了个座位了。\\n");

              this_player()->set_temp("marks/sit", 1);
              return notify_fail("你找了个空位座下，等着上茶。\\n");
      }

  三条分支都是 `notify_fail`（恒 `return 1` 拦截，不落全局 `sit`），故 handler
  恒返回更新后的 `conn`。`marks/sit` 记在玩家 `meta.temp`（会话级临时标记，
  与 LPC `set_temp` 同语义）；离开茶室时由 `Xiakedao.Vetoes` 清除（对应 LPC
  `valid_leave` 的 `delete_temp("marks/sit")`）。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActions.Helpers

  @what "你要坐什么上面？\n"
  @seated "你已经有了个座位了。\n"
  @ok "你找了个空位座下，等着上茶。\n"
  @sit_key "marks/sit"

  @impl true
  def run(conn, %{trailing: arg}) do
    character = Helpers.current(conn)

    cond do
      String.trim(arg || "") != "chair" ->
        Helpers.render_to_player(conn, @what)

      PlayerMeta.get_temp(character.meta, @sit_key) ->
        Helpers.render_to_player(conn, @seated)

      true ->
        meta = PlayerMeta.put_temp(character.meta, @sit_key, 1)
        character = %{character | meta: meta}
        put_character(Helpers.render_to_player(conn, @ok), character)
    end
  end
end
