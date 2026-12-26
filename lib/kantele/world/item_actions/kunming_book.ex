defmodule Kantele.World.ItemActions.KunmingBook do
  @moduledoc """
  昆明 四十二章经一 `d/kunming/obj/book14_1.c::do_tear`（`add_action("do_tear", "tear")`）：

  ```c
  if (!arg || arg=="") return 0;
  if (arg=="book1") { message_vision("$N一下把经书撕得粉碎。\n", this_player());
                      destruct(this_object()); return 1; }
  if (sscanf(arg, "book1 %s", dir)==1) {
      if (dir=="binding") {
          if (this_object()->query("hasgot"))
              message_vision("$N将封皮撕开,发现羊皮已经被取走了。\n", this_player());
          else {
              message_vision("$N将封皮撕开，几块羊皮掉了下来。\n", this_player());
              message_vision("$N先将羊皮上的地图记了下来，然后把它们烧掉了。\n", this_player());
              me->set("huanggong/haspi1", 1);
              this_object()->set("hasgot",1);
          }
      } else {
          message_vision("$N一下把经书撕得粉碎。\n", this_player());
          destruct(this_object());
      }
      return 1;
  }
  ```

  `hasgot` 落地到物品实例 `meta["hasgot"]`，`huanggong/haspi1` 落地到玩家
  `PlayerMeta.put_mark/3`；撕碎分支销毁实例（背包或房间地上）。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.Item
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @book_keyword "book1"
  @hasgot_key "hasgot"
  @mark_key "huanggong/haspi1"
  @shred "一下把经书撕得粉碎。\n"
  @binding_gone "将封皮撕开,发现羊皮已经被取走了。\n"
  @binding_drop "将封皮撕开，几块羊皮掉了下来。\n"
  @binding_map "先将羊皮上的地图记了下来，然后把它们烧掉了。\n"

  @impl true
  def run(conn, %{verb: "tear", trailing: arg, room_id: room_id, item: item, instance: instance}) do
    arg = String.trim(arg || "")

    cond do
      arg == "" ->
        :not_handled

      not Item.matches?(item, @book_keyword) ->
        :not_handled

      true ->
        case String.split(arg, ~r/\s+/, parts: 2) do
          [@book_keyword] ->
            destroy_book(conn, room_id, instance)

          [@book_keyword, "binding"] ->
            tear_binding(conn, room_id, instance)

          [@book_keyword, _other] ->
            destroy_book(conn, room_id, instance)

          _ ->
            :not_handled
        end
    end
  end

  def run(conn, _params), do: conn

  defp destroy_book(conn, room_id, instance) do
    conn = Helpers.broadcast_vision(conn, room_id, "$N" <> @shred)
    instance_id = Map.get(instance, :id)
    character = current(conn)
    inventory = List.wrap(character.inventory)

    if Enum.any?(inventory, &(&1.id == instance_id)) do
      character = %{character | inventory: Enum.reject(inventory, &(&1.id == instance_id))}
      Records.save(character)
      put_character(conn, character)
    else
      case Map.get(conn, :character) do
        %{room_id: rid} when is_binary(rid) ->
          Room.remove_item(rid, instance_id)
          conn

        _ ->
          conn
      end
    end
  end

  defp tear_binding(conn, room_id, instance) do
    meta = Map.get(instance, :meta) || %{}
    hasgot? = Map.get(meta, @hasgot_key) || Map.get(meta, :hasgot)

    if hasgot? do
      Helpers.broadcast_vision(conn, room_id, "$N" <> @binding_gone)
    else
      conn =
        conn
        |> Helpers.broadcast_vision(room_id, "$N" <> @binding_drop)
        |> Helpers.broadcast_vision(room_id, "$N" <> @binding_map)

      character = current(conn)
      new_meta = PlayerMeta.put_mark(character.meta, @mark_key, 1)
      character = %{character | meta: new_meta}
      Records.save(character)
      conn = put_character(conn, character)
      update_instance(conn, instance, Map.put(meta, @hasgot_key, 1))
    end
  end

  defp update_instance(conn, instance, new_meta) do
    instance_id = Map.get(instance, :id)
    character = current(conn)
    inventory = List.wrap(character.inventory)

    if Enum.any?(inventory, &(&1.id == instance_id)) do
      inventory =
        Enum.map(inventory, fn inst ->
          if inst.id == instance_id, do: %{inst | meta: new_meta}, else: inst
        end)

      updated = %{character | inventory: inventory}
      Records.save(updated)
      put_character(conn, updated)
    else
      case Map.get(conn, :character) do
        %{room_id: room_id} when is_binary(room_id) ->
          Room.update_item(room_id, instance_id, fn inst -> %{inst | meta: new_meta} end)
          conn

        _ ->
          conn
      end
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
