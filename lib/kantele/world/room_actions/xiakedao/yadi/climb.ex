defmodule Kantele.World.RoomActions.Xiakedao.Yadi.Climb do
  @moduledoc """
  侠客岛崖底（`d/xiakedao/yadi.c`）的 `do_climb`（`add_action("do_climb", "climb")`）。

  LPC 原文：

      int do_climb(string arg)
      {
              int n;
              object me;

              if (! arg || arg != "suo")
              {
                      write("你要爬什么呀? \\n");
                      return 1;
              }

              me = this_player();
              n = me->query_skill("dodge", 1);

              message_vision("$N深吸了一口气，慢慢沿着铁索的向上爬。\\n", me);
              if (n >= 120)
              {
                      message_vision("$N爬了半天，终于爬了上来，$N不禁在胸前双掌合十，感谢佛祖。\\n", me);
                      me->move(__DIR__"pubu");
              } else
              {
                      message_vision("$N爬了一会，太累了，不小心滑了下来。唉！没办法了，认命吧！\\n", me);
                      me->receive_damage("qi", 15);
                      me->receive_wound("qi", 10);
              }
              return 1;
      }

  - 轻功 >= 120 爬上瀑布 `xiakedao:pubu`；否则滑落扣 qi 15 / 伤 qi 10。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @self_room "xiakedao:yadi"
  @target_room "xiakedao:pubu"
  @what "你要爬什么呀? \n"
  @climb "$N深吸了一口气，慢慢沿着铁索的向上爬。\n"
  @success "$N爬了半天，终于爬了上来，$N不禁在胸前双掌合十，感谢佛祖。\n"
  @fail "$N爬了一会，太累了，不小心滑了下来。唉！没办法了，认命吧！\n"
  @dodge_gate 120

  @impl true
  def run(conn, %{trailing: arg}) do
    if String.trim(arg || "") != "suo" do
      Helpers.render_to_player(conn, @what)
    else
      climb(conn)
    end
  end

  defp climb(conn) do
    character = Helpers.current(conn)
    stats = character.meta.stats || %Stats{}
    dodge = Stats.skill(stats, "dodge")

    conn = Helpers.broadcast_vision(conn, @self_room, @climb)

    if dodge >= @dodge_gate do
      conn
      |> Helpers.broadcast_vision(@self_room, @success)
      |> Helpers.move_to(@target_room)
    else
      {:ok, character} = Damage.receive_damage(character, :qi, 15)
      {:ok, character} = Damage.receive_wound(character, :qi, 10)
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(@self_room, @fail)
    end
  end
end
