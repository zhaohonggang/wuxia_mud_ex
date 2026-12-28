defmodule Kantele.World.RoomActions.Xiakedao.Pubu.Jump do
  @moduledoc """
  侠客岛瀑布（`d/xiakedao/pubu.c`）的 `do_jump`（`add_action("do_jump", "jump")`）。

  LPC 原文：

      int do_jump(string arg)
      {
              int n;
              object me;

              me = this_player();
              n = me->query_skill("dodge", 1);
              if (! arg || arg != "pubu")
              {
                      write("不要在这里乱跳！\\n");
                      return 1;
              }

              message_vision("$N在瀑布前站定，深呼一口气，突然跃起。\\n", me);
              if (n >= 80)
              {
                      message_vision("只见$N脚尖一点地，身子轻飘飘的跃进瀑布之中。\\n", me);
                      me->move(__DIR__"yongdao1");
              } else
              if (n >= 50)
              {
                      message_vision("只见$N使出全身的力量，身子再空"
                                     "中摇摇惶惶，终于落在瀑布里面。\\n", me);
                      me->move(__DIR__"yongdao1");
              }
              else
                      message_vision("只见$N高高跃起，不过随即落下，看来还差很远呢！\\n", me);

              return 1;
      }

  轻功 >= 80 / >= 50 两档分别播报并进入 `xiakedao:yongdao1`，否则只播报跃起失败。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  @self_room "xiakedao:pubu"
  @target_room "xiakedao:yongdao1"
  @what "不要在这里乱跳！\n"
  @leap "$N在瀑布前站定，深呼一口气，突然跃起。\n"
  @light "只见$N脚尖一点地，身子轻飘飘的跃进瀑布之中。\n"
  @heavy "只见$N使出全身的力量，身子再空中摇摇惶惶，终于落在瀑布里面。\n"
  @fail "只见$N高高跃起，不过随即落下，看来还差很远呢！\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    if String.trim(arg || "") != "pubu" do
      Helpers.render_to_player(conn, @what)
    else
      jump(conn)
    end
  end

  defp jump(conn) do
    character = Helpers.current(conn)
    stats = character.meta.stats || %Stats{}
    dodge = Stats.skill(stats, "dodge")

    conn = Helpers.broadcast_vision(conn, @self_room, @leap)

    cond do
      dodge >= 80 ->
        conn
        |> Helpers.broadcast_vision(@self_room, @light)
        |> Helpers.move_to(@target_room)

      dodge >= 50 ->
        conn
        |> Helpers.broadcast_vision(@self_room, @heavy)
        |> Helpers.move_to(@target_room)

      true ->
        Helpers.broadcast_vision(conn, @self_room, @fail)
    end
  end
end
