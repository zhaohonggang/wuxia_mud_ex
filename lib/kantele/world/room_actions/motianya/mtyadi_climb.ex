defmodule Kantele.World.RoomActions.Motianya.MtyadiClimb do
  @moduledoc """
  `d/motianya/mtyadi.c` 的 `do_climb`（`add_action("do_climb","climb")`）。

  LPC 原文：

      int do_climb(string arg)
      {
              int n;
              object me;

              if (arg != "lian")
              {
                      write("你要爬什么呀? \\n");
                      return 1;
              }

              me = this_player();
              n = me->query_skill("dodge", 1);
              message_vision("$N深吸了一口气，慢慢沿着铁链的向上爬。\\n", me);
              if (n > 80)
              {
                      message_vision("$N爬了半天，终于爬了上去，$N高兴的"
                                     "抹了抹汗。\\n", me);
                      me->move(__DIR__"mtdating");
              } else
              {
                      message_vision("$N爬了一会，一不小心摔了下来。\\n", me);
                      me->receive_damage("qi", 50);
                      me->receive_wound("qi", 50);
              }

              return 1;
      }

  崖底爬铁链上崖顶。参数必须是 `lian`，否则只提示。轻功>80 爬上去，否则摔下扣 qi。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Records
  import Kalevala.Character.Conn, only: [put_character: 2]

  @target_room_id "motianya:mtdating"
  @room_id "motianya:mtyadi"

  @prompt "你要爬什么呀? \n"
  @climbing "$N深吸了一口气，慢慢沿着铁链的向上爬。\n"
  @success "$N爬了半天，终于爬了上去，$N高兴的抹了抹汗。\n"
  @fail "$N爬了一会，一不小心摔了下来。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    case String.trim(arg) do
      "lian" ->
        conn
        |> Helpers.broadcast_vision(@room_id, @climbing)
        |> climb_or_fall()

      _ ->
        Helpers.render_to_player(conn, @prompt)
    end
  end

  defp climb_or_fall(conn) do
    character = conn.character
    dodge = Stats.skill(character.meta.stats, "dodge")

    if dodge > 80 do
      conn
      |> Helpers.broadcast_vision(@room_id, @success)
      |> Helpers.move_to(@target_room_id)
    else
      conn
      |> Helpers.broadcast_vision(@room_id, @fail)
      |> apply_damage()
    end
  end

  defp apply_damage(conn) do
    character = conn.character
    vitals = character.meta.vitals

    new_vitals =
      vitals
      |> Vitals.damage(:qi, 50)
      |> Vitals.wound(:qi, 50)

    character = %{character | meta: %{character.meta | vitals: new_vitals}}
    Records.save(character)

    put_character(conn, character)
  end
end
