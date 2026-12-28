defmodule Kantele.World.RoomActions.Xiakedao.Gudi.Climb do
  @moduledoc """
  侠客岛谷底（`d/xiakedao/gudi.c`）的 `do_climb`（`add_action("do_climb", "climb")`）。

  LPC 原文：

      int do_climb(string arg)
      {
              int n;
              object me;

              if (arg !=" shan")
              {
                      write("你要爬什么呀? \\n");
                      return 1;
              }

              me = this_player();
              n = me->query_skill("dodge", 1);

              message_vision("$N深吸了一口气，慢慢的向上爬。\\n", me);
              if (n > 50)
              {
                      message_vision("$N爬了半天，突然发现了一个洞口，$N"
                                     "不顾一切钻了进去。\\n", me);
                      me->move(__DIR__"midao8");
              } else
              {
                      message_vision("$N爬了一会，太累了，不小心滑了下来。\\n", me);
                      this_player()->receive_damage("qi", 10);
                      this_player()->receive_wound("qi", 10);
              }
              return 1;
      }

  - 轻功 > 50 钻进 `xiakedao:midao8`，否则扣 qi 10 / 伤 qi 10。
  - LPC 的参数比较写成 `arg != " shan"`（带前导空格），字面意思是玩家必须输入
    `climb  shan`（双空格）才命中；本引擎 `RoomActionDispatcher` 已把 `trailing`
    trim 过，故此处按 `String.trim(arg) == "shan"` 判定（保留「爬什么」提示分支，
    但不复现该空格怪癖）。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @what "你要爬什么呀? \n"
  @climb "$N深吸了一口气，慢慢的向上爬。\n"
  @success "$N爬了半天，突然发现了一个洞口，$N不顾一切钻了进去。\n"
  @fail "$N爬了一会，太累了，不小心滑了下来。\n"
  @target_room "xiakedao:midao8"
  @dodge_gate 50

  @impl true
  def run(conn, %{trailing: arg}) do
    if String.trim(arg || "") != "shan" do
      Helpers.render_to_player(conn, @what)
    else
      climb(conn)
    end
  end

  defp climb(conn) do
    character = Helpers.current(conn)
    stats = character.meta.stats || %Stats{}
    dodge = Stats.skill(stats, "dodge")

    conn = Helpers.broadcast_vision(conn, "xiakedao:gudi", @climb)

    if dodge > @dodge_gate do
      conn
      |> Helpers.broadcast_vision("xiakedao:gudi", @success)
      |> Helpers.move_to(@target_room)
    else
      {:ok, character} = Damage.receive_damage(character, :qi, 10)
      {:ok, character} = Damage.receive_wound(character, :qi, 10)
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision("xiakedao:gudi", @fail)
    end
  end
end
