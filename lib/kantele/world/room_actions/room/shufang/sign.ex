defmodule Kantele.World.RoomActions.Room.Shufang.Sign do
  @moduledoc """
  盘龙居书房 `d/room/panlong/shufang.c::do_sign`（UCL `actions = { sign = "do_sign" }`）。

  LPC 原文（主人校验 `is_room_owner` 与 `add_action` 均注释，当前生效体）：

      if (me->is_busy())
          return notify_fail("你现在还忙着呢。\n");
      message_vision("$N抽过一张纸，拿起笔来，在上面画符似的写了些东西。\n", me);
      tell_object(me, "你写好一份手谕。\n");
      ob = new("/d/room/roomobj/pass");
      ob->set_name(HIW + me->query("name") + "手谕" NOR,
                   ({ "pass", query("room_owner_id") + " pass" }));
      ob->set("long", "一张由" + me->query("name") + "亲笔签发的" +
                   "手谕，凭借它你可以进出" + query("room_name") + "。\n");
      ob->move(me);
      me->start_busy(4 + random(4));
      return 1;

  ex 桥接：手谕以 `room:pass` 模板的实例落到背包，自定义名称/别名/描述写进
  实例 `meta`（`name` / `aliases` / `description`）；生产侧背包存档只序列化
  消耗余量键，故重载后自定义名称回落为模板「手谕」，`"pass"` 别名仍可用。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.Records
  alias Kantele.World.RoomActions.Helpers

  @busy "你现在还忙着呢。\n"
  @vision "$N抽过一张纸，拿起笔来，在上面画符似的写了些东西。\n"
  @written "你写好一份手谕。\n"
  @pass_item "room:pass"

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = current(conn)
    combat = character.meta.combat || %Combat{}

    if Combat.busy?(combat) do
      Helpers.render_to_player(conn, @busy)
    else
      busy_rounds = 4 + :rand.uniform(4) - 1

      character = %{
        character
        | meta: %{character.meta | combat: Combat.start_busy(combat, busy_rounds)}
      }

      instance = %Kalevala.World.Item.Instance{
        id: Kalevala.World.Item.Instance.generate_id(),
        item_id: @pass_item,
        created_at: DateTime.utc_now(),
        meta: %{
          "name" => "#{character.name}手谕",
          "aliases" => ["pass", "room_owner pass"],
          "description" => "一张由#{character.name}亲笔签发的手谕，凭借它你可以进出盘龙居。\n"
        }
      }

      character = %{character | inventory: [instance | List.wrap(character.inventory)]}
      Records.save(character)

      conn
      |> Helpers.broadcast_vision(room_id, @vision)
      |> Helpers.render_to_player(@written)
      |> put_character(character)
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
