defmodule Kantele.World.ItemActions.KunmingYantong do
  @moduledoc """
  昆明 水烟筒 `d/kunming/npc/obj/yantong.c::do_fire`（`add_action("do_fire", "fire")`）：

  ```c
  object ob = present("shui yan", me);
  if (arg != "yan" || ! arg) return notify_fail("你要干什么？\n");
  if (me->is_busy()) return notify_fail("慢慢吸，小心别呛着了。\n");
  if (! objectp(ob)) return notify_fail("你已经没有烟了。\n");
  message_vision(HIW "$N拿起水烟筒咕咕的吸了几口，缓缓的吐出烟雾，只觉的精神好多了。\n" NOR, me);
  me->add("jing", 50);
  if ((int)me->query("jing") > (int)me->query("max_jing") * 2)
      me->set("jing", (int)me->query("max_jing") * 2);
  me->start_busy(2);
  destruct(ob);
  return 1;
  ```

  「水烟」按 `present("shui yan", me)` 从**玩家背包**查找（`kunming:yan`），
  吸完后销毁该实例；精上限按 LPC 的 `max_jing * 2` 封顶（可超过 max_jing）。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.Records
  alias Kantele.Character.Vitals
  alias Kantele.World.Item
  alias Kantele.World.Items
  alias Kantele.World.RoomActions.Helpers

  @smoke_item_id "kunming:yan"
  @what "你要干什么？\n"
  @busy "慢慢吸，小心别呛着了。\n"
  @no_smoke "你已经没有烟了。\n"
  @vision "$N拿起水烟筒咕咕的吸了几口，缓缓的吐出烟雾，只觉的精神好多了。\n"

  @impl true
  def run(conn, %{verb: "fire", trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")
    character = current(conn)
    combat = character.meta.combat || %Combat{}
    vitals = character.meta.vitals || Vitals.new()

    cond do
      arg != "yan" ->
        fail(conn, @what)

      Combat.busy?(combat) ->
        fail(conn, @busy)

      true ->
        case find_smoke(character) do
          nil ->
            fail(conn, @no_smoke)

          smoke ->
            jing = (vitals.jing || 0) + 50
            cap = (vitals.max_jing || 0) * 2
            jing = if cap > 0 and jing > cap, do: cap, else: jing

            vitals = %{vitals | jing: jing}
            combat = Combat.start_busy(combat, 2)

            character = %{
              character
              | meta: %{character.meta | vitals: vitals, combat: combat},
                inventory: List.delete(character.inventory, smoke)
            }

            Records.save(character)

            conn
            |> Helpers.broadcast_vision(room_id, @vision)
            |> put_character(character)
        end
    end
  end

  def run(conn, _params), do: conn

  defp find_smoke(character) do
    Enum.find(List.wrap(character.inventory), fn inst ->
      inst.item_id == @smoke_item_id or
        case Items.get(inst.item_id) do
          {:ok, item} -> Item.matches?(item, "shui yan")
          _ -> false
        end
    end)
  end

  defp fail(conn, text), do: Helpers.render_to_player(conn, text)

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
