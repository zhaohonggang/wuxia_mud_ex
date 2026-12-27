defmodule Kantele.World.RoomActions.Lingxiao.Car.Take do
  @moduledoc """
  `d/lingxiao/car.c` 的 `do_take`（`add_action("do_take", "take")`）。

  LPC 原文：

      int do_take(string arg)
      {
          object me = this_player();

          if (! arg || arg != "che" )
              return notify_fail("你要坐什么？\n");

          if (me->query("family/family_name") != "凌霄城")
              return notify_fail(CYN "凌霄弟子道瞟了你一眼，冷笑道：你自个没长"
                                 "腿，非要大爷我服侍你不成？\n" NOR);

          message_vision(HIW "\n$N" HIW "稳稳当当坐上冰车，向凌霄弟子打个手势。那"
                         "弟子点了点头，将\n开关一扳，冰车就如离弦之箭，向下飞射而"
                         "出。顿时只见万里雪山\n在$N" HIW "身边逝过，如白驹之逝，"
                         "飞翼之行。$N" HIW "心神大快，忍不住纵声\n长啸。不一会儿"
                         "，$N" HIW "乘座的冰车已滑到了山脚之下。\n\n" NOR,
                         this_player());

          me->move("/d/xuedao/sroad1");
          tell_object(me, HIC "你顺利的到达了山脚下！\n" NOR);

          message("vision", HIW "忽见从山涧中急速滑下一只冰车，停至山脚之下。一人"
                            "轻身一纵，跃出冰车，身法甚是矫健！\n" NOR,
                            environment(me), ({ me }));

          return 1;
      }

  - arg != "che" → notify_fail「你要坐什么？」
  - 非凌霄城门派 → notify_fail被拒绝文案
  - 否则 → 广播坐车文案，私发到达文案，旁播冰车滑下文案，瞬移到 xuedao:sroad1
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @not_che "你要坐什么？\n"
  @refuse "凌霄弟子瞟了你一眼，冷笑道：你自个没长腿，非要大爷我服侍你不成？\n"
  @vision "\n{npc}稳稳当当坐上冰车，向凌霄弟子打个手势。那弟子点了点头，将\n开关一扳，冰车就如离弦之箭，向下飞射而出。顿时只见万里雪山\n在{npc}身边逝过，如白驹之逝，飞翼之行。{npc}心神大快，忍不住纵声长啸。不一会儿，{npc}乘座的冰车已滑到了山脚之下。\n\n"
  @to_player "你顺利的到达了山脚下！\n"
  @to_room "忽见从山涧中急速滑下一只冰车，停至山脚之下。一人轻身一纵，跃出冰车，身法甚是矫健！\n"

  @target_room "xuedao:sroad1"

  @impl true
  def run(conn, %{trailing: arg}) do
    arg = String.trim(arg)

    cond do
      arg != "che" ->
        Helpers.render_to_player(conn, @not_che)

      not lingxiao_family?(conn) ->
        Helpers.render_to_player(conn, @refuse)

      true ->
        conn
        |> Helpers.broadcast_vision(conn, "lingxiao:car", @vision)
        |> Helpers.render_to_player(@to_player)
        |> Helpers.broadcast_vision(conn, "lingxiao:car", @to_room, exclude_actor: true)
        |> Helpers.move_to(@target_room)
    end
  end

  defp lingxiao_family?(conn) do
    char = Helpers.current(conn)
    family = char.meta.env["family/family_name"] || char.meta.family
    family == "凌霄城"
  end

end
