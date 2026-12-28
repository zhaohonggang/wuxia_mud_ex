defmodule Kantele.World.RoomActions.Xiakedao.Gudi.Swim do
  @moduledoc """
  侠客岛谷底（`d/xiakedao/gudi.c`）的 `do_swim`（`add_action("do_swim", "swim")`）。

  LPC 原文：

      int do_swim(string arg)
      {
              object me;
              me = this_player();

              if (arg != "sea")
              {
                      write("你想干什么呀？在地上游泳？\\n");
                      return 1;
              }

              message_vision("$N深吸了一口气，跳进海里，奋力的游了起来。\\n", me);
              if (random(30) > 23)
              {
                      message_vision("海上的风浪太大，$N几乎失去了知觉。\\n", me);
                      me->receive_damage("qi", 50);
                      me->receive_wound("qi", 50);
                      me->move(__DIR__"haitan");
                      tell_object(me, HIR "你醒来发现你浑身疼痛，还受了几处伤。\\n" NOR);
                      message("vision", HIR "只见" + me->query("name") +
                                        "被海浪冲到海滩上。\\n" NOR, environment(me), me);
              } else
              {
                      message_vision("海上的风浪太大，$N不得不退了回来。\\n", me);
                      me->receive_damage("qi", 10);
                      me->receive_wound("qi", 10);
              }

              return 1;
      }

  - `random(30) > 23`（24..29，即 6/30）被浪冲上 `xiakedao:haitan`：扣 qi 50 /
    伤 qi 50，只对本人补「醒来」一句，并在海滩广播（排除本人）「被海浪冲到海滩上」。
  - 否则留在谷底：扣 qi 10 / 伤 qi 10。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @self_room "xiakedao:gudi"
  @target_room "xiakedao:haitan"
  @what "你想干什么呀？在地上游泳？\n"
  @swim "$N深吸了一口气，跳进海里，奋力的游了起来。\n"
  @washed_vision "海上的风浪太大，$N几乎失去了知觉。\n"
  @wake "你醒来发现你浑身疼痛，还受了几处伤。\n"
  @others "只见%{name}被海浪冲到海滩上。\n"
  @turned_back "海上的风浪太大，$N不得不退了回来。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    if String.trim(arg || "") != "sea" do
      Helpers.render_to_player(conn, @what)
    else
      swim(conn)
    end
  end

  defp swim(conn) do
    character = Helpers.current(conn)
    conn = Helpers.broadcast_vision(conn, @self_room, @swim)

    if :rand.uniform(30) - 1 > 23 do
      {:ok, character} = Damage.receive_damage(character, :qi, 50)
      {:ok, character} = Damage.receive_wound(character, :qi, 50)
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(@self_room, @washed_vision)
      |> Helpers.move_to(@target_room)
      |> Helpers.render_to_player(@wake)
      |> Helpers.broadcast_vision(
        @target_room,
        String.replace(@others, "%{name}", character.name),
        exclude_actor: true
      )
    else
      {:ok, character} = Damage.receive_damage(character, :qi, 10)
      {:ok, character} = Damage.receive_wound(character, :qi, 10)
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(@self_room, @turned_back)
    end
  end
end
