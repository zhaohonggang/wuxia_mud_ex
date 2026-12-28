defmodule Kantele.World.RoomActions.Xiakedao.Yadi.Swim do
  @moduledoc """
  侠客岛崖底（`d/xiakedao/yadi.c`）的 `do_swim`（`add_action("do_swim", "swim")`）。

  LPC 原文：

      int do_swim(string arg)
      {
              object me;
              me = this_player();

              if (! arg || arg != "water")
              {
                      write("你想做什么？在地上游泳？\\n");
                      return 1;
              }

              me->set_temp("yadi_swim", 1);
              message_vision("$N深吸了一口气，奋力的游了起来。\\n", me);
              if (random(20) >10)
              {
                      message_vision("你游着游着，突然发现了一道石门(men)，也"
                                     "许你能将它推(push)开。\\n", me);
                      me->receive_damage("qi", 15);
                      me->receive_wound("qi", 10);
              } else
              {
                      message_vision("你游着游着，突然发现了一条铁索(suo)从"
                                     "上面伸了过来。\\n这条铁索并无铁锈，可能"
                                     "经常有人爬上爬下(climb)。\\n", me);
                      me->receive_damage("qi", 10);
                      me->receive_wound("qi", 10);
              }
              return 1;
      }

  - `swim water` 置临时标记 `yadi_swim`（供 `do_push` 推石门用）。
  - `random(20) > 10`（11..19）发现石门：扣 qi 15 / 伤 qi 10；否则发现铁索：
    扣 qi 10 / 伤 qi 10。
  - 两段 `message_vision` 原文都不带 `$N`（LPC 如此），照抄不补占位符。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{PlayerMeta, Records}
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @self_room "xiakedao:yadi"
  @what "你想做什么？在地上游泳？\n"
  @swim "$N深吸了一口气，奋力的游了起来。\n"
  @door "你游着游着，突然发现了一道石门(men)，也许你能将它推(push)开。\n"
  @rope "你游着游着，突然发现了一条铁索(suo)从上面伸了过来。\n这条铁索并无铁锈，可能经常有人爬上爬下(climb)。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    if String.trim(arg || "") != "water" do
      Helpers.render_to_player(conn, @what)
    else
      swim(conn)
    end
  end

  defp swim(conn) do
    character = Helpers.current(conn)
    meta = PlayerMeta.put_temp(character.meta, "yadi_swim", 1)
    character = %{character | meta: meta}
    conn = put_character(conn, character)

    conn = Helpers.broadcast_vision(conn, @self_room, @swim)

    if :rand.uniform(20) - 1 > 10 do
      {:ok, character} = Damage.receive_damage(character, :qi, 15)
      {:ok, character} = Damage.receive_wound(character, :qi, 10)
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(@self_room, @door)
    else
      {:ok, character} = Damage.receive_damage(character, :qi, 10)
      {:ok, character} = Damage.receive_wound(character, :qi, 10)
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(@self_room, @rope)
    end
  end
end
