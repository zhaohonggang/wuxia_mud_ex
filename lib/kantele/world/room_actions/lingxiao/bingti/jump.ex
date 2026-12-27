defmodule Kantele.World.RoomActions.Lingxiao.Bingti.Jump do
  @moduledoc """
  `d/lingxiao/bingti.c` 的 `do_jump`（`add_action("do_jump", "jump")`）。

  LPC 原文：

      int do_jump(object me)
      {
          me = this_player();
          message_vision(HIW "$N" HIW "看了看脚下悠悠白云，一咬牙，眼"
                         "一闭，纵身往冰桥下跳去。\n" NOR, me);

          if (me->query_dex() > 25)
          {
              me->move(__DIR__"juegu");
          } else
          if (me->query_dex() > 20)
          {
              me->move(__DIR__"boot");
              me->unconcious();
          } else
          {
              me->move(__DIR__"juegu");
              me->die();
          }
          return 1;
      }

  dex > 25 → 直达 lingxiao:juegu（绝谷）
  20 < dex <= 25 → 直达 lingxiao:boot（山路），昏厥
  dex <= 20 → 直达 lingxiao:juegu（绝谷），死亡
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Stats

  @jump_msg "{npc}看了看脚下悠悠白云，一咬牙，眼一闭，纵身往冰桥下跳去。\n"

  @impl true
  def run(conn, _params) do
    char = Break.current(conn)
    dex = Stats.dex(char.meta.stats)

    conn
    |> Helpers.broadcast_vision(conn, "lingxiao:bingti", @jump_msg)
    |> handle_result(dex)
  end

  defp handle_result(conn, dex) when dex > 25 do
    Helpers.move_to(conn, "lingxiao:juegu")
  end

  defp handle_result(conn, dex) when dex > 20 do
    conn
    |> Helpers.move_to(conn, "lingxiao:boot")
    |> Break.unconcious()
  end

  defp handle_result(conn, _dex) do
    conn
    |> Helpers.move_to(conn, "lingxiao:juegu")
    |> Break.die()
  end
end
