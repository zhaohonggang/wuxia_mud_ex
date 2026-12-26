defmodule Kantele.World.RoomActions.Kunlun.Fufengshan.Climb do
  @moduledoc """
  扶峰山 `d/kunlun/fufengshan.c::do_climb`。

  LPC 原文：

      message_vision(HIY "$N" HIY "深吸了一口气，飞身向山崖奔去。\n" NOR, me);
      if (random(me->query_skill("dodge", 1)) <= 30) {
          me->receive_damage("qi", 50);
          me->receive_wound("qi", 50);
          message_vision(HIR "只见$N" HIR "一不小心脚下踏空，摔了下来。\n" NOR, me);
          me->move(__DIR__ "fufengshan");
          tell_object(me, HIR "你从山上滚了下来，只觉得浑身疼痛无比，还受了几处伤。\n" NOR);
          message("vision", HIR "只见" + me->query("name") + HIR "从山上骨碌碌地滚了"
                  "下来，躺在地上半天爬不起来！\n" NOR, environment(me), ({me}));
          return 1;
      }
      message("vision", HIY + me->name() + HIY "提一口真气，足尖连点数下，奔上山去。\n",
              environment(me), ({me}));
      me->move(__DIR__ "sanshengao");
      message_vision(HIY "$N" HIY "从下面的扶峰山山脚爬了上来。\n" NOR, me);

  LPC `random(dodge) <= 30` 即 `0..(dodge-1)` 命中 `0..30`，等价
  `:rand.uniform(max(dodge, 1)) - 1 <= 30`（dodge=0 时必摔）。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @start "$N深吸了一口气，飞身向山崖奔去。\n"
  @slip "只见$N一不小心脚下踏空，摔了下来。\n"
  @roll "你从山上滚了下来，只觉得浑身疼痛无比，还受了几处伤。\n"
  @roll_others "只见%{name}从山上骨碌碌地滚了下来，躺在地上半天爬不起来！\n"
  @climb_others "%{name}提一口真气，足尖连点数下，奔上山去。\n"
  @arrive "$N从下面的扶峰山山脚爬了上来。\n"
  @self_room "kunlun:fufengshan"
  @target_room "kunlun:sanshengao"

  @impl true
  def run(conn, %{room_id: room_id} = params) do
    character = current(conn)
    conn = Helpers.broadcast_vision(conn, room_id, @start)

    stats = character.meta.stats || %Stats{}
    dodge = Stats.skill(stats, "dodge")

    # `params[:roll]` 仅供单测注入（真实分发不带该键）；生产取 `random(dodge)`。
    roll =
      case Map.get(params, :roll) do
        n when is_integer(n) -> n
        _ -> if dodge > 0, do: :rand.uniform(dodge) - 1, else: 0
      end

    if roll <= 30 do
      fall(conn, character, room_id)
    else
      climb(conn, character, room_id)
    end
  end

  defp fall(conn, character, room_id) do
    {:ok, character} = Damage.receive_damage(character, :qi, 50)
    {:ok, character} = Damage.receive_wound(character, :qi, 50)
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(room_id, @slip)
    |> Helpers.move_to(@self_room)
    |> Helpers.render_to_player(@roll)
    |> Helpers.broadcast_vision(
      room_id,
      String.replace(@roll_others, "%{name}", character.name),
      exclude_actor: true
    )
  end

  defp climb(conn, character, room_id) do
    conn =
      conn
      |> Helpers.broadcast_vision(
        room_id,
        String.replace(@climb_others, "%{name}", character.name),
        exclude_actor: true
      )
      |> Helpers.move_to(@target_room)
      |> Helpers.broadcast_vision(@target_room, @arrive)

    conn
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
