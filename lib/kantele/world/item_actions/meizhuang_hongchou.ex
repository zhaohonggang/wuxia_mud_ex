defmodule Kantele.World.ItemActions.MeizhuangHongchou do
  @moduledoc """
  `d/meizhuang/obj/hongchou.c::do_tear`（`add_action("do_tear", "tear")`）。

  LPC 原文：

      int do_tear(string arg)
      {
              object me , ob;
              me = this_player();
              if (arg == "hong chou" && !present("zhanyi", me) && query("cloth_count")>= 1)
              {
                      add("cloth_count", -1);
                      ob=new("/clone/book/zhanyi");
                      ob->move("/d/meizhuang/dingduan");
                      message_vision("$N把红绸撕开，发现里面包着一件衣服。\\n", me);
                      return 1;
              }
              else {
                      message_vision("$N把红绸撕开，但里面什么都没有。\\n", me);
                      return 1;
              }
      }

  ## 移植要点

  - `cloth_count` 是红绸实例上的次数（定义初值 1），扣减写回实例 `meta`；
    背包与房间地面两条更新路径都覆盖（与 `KunmingBook.update_instance/3` 同构）。
  - `present("zhanyi", me)` 在 LPC 里按对象文件 id `zhanyi` 匹配，对应 ex 的
    `instance.item_id == "clone_lib:zhanyi"`。
  - `ob->move("/d/meizhuang/dingduan")` → `Room.add_item/2` 生成实例放进书架顶部。
  """
  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.World.Item.Instance, as: ItemInstance
  alias Kantele.Character.Records
  alias Kantele.World.Item
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @zhanyi_id "clone_lib:zhanyi"
  @dingduan "meizhuang:dingduan"
  @cloth_count_key "cloth_count"
  @found "把红绸撕开，发现里面包着一件衣服。\n"
  @empty "把红绸撕开，但里面什么都没有。\n"

  @impl true
  def run(conn, %{verb: "tear", trailing: arg, room_id: room_id, item: item, instance: instance}) do
    instance = live_instance(conn, instance)
    count = cloth_count(instance, item)

    cond do
      String.trim(arg || "") == "hong chou" and
          not has_zhanyi?(current(conn)) and
          is_integer(count) and count >= 1 ->
        conn
        |> update_cloth_count(instance, count - 1)
        |> drop_zhanyi()
        |> Helpers.broadcast_vision(room_id, "$N" <> @found)

      true ->
        Helpers.broadcast_vision(conn, room_id, "$N" <> @empty)
    end
  end

  def run(conn, _params), do: conn

  # 以 conn 里现存的实例为准（LPC 同一对象）：避免调用方传入旧快照导致
  # 库存次数被重复消费。
  defp live_instance(conn, instance) do
    id = Map.get(instance, :id)
    character = current(conn)

    case Enum.find(List.wrap(character.inventory), &(&1.id == id)) do
      nil ->
        case Map.get(conn, :character) do
          %{room_id: room_id} when is_binary(room_id) ->
            case Room.get_item(room_id, id) do
              {:ok, fresh} -> fresh
              _ -> instance
            end

          _ ->
            instance
        end

      fresh ->
        fresh
    end
  end

  defp cloth_count(instance, item) do
    meta = Map.get(instance, :meta) || %{}
    item_meta = Map.get(item, :meta) || %{}

    Map.get(meta, @cloth_count_key) || Map.get(meta, :cloth_count) ||
      Map.get(item_meta, :cloth_count)
  end

  defp has_zhanyi?(character) do
    Enum.any?(List.wrap(character.inventory), fn inst ->
      inst.item_id == @zhanyi_id or
        (is_struct(inst.item, Kalevala.World.Item) and Item.matches?(inst.item, "zhanyi"))
    end)
  end

  defp update_cloth_count(conn, instance, new_count) do
    instance_id = Map.get(instance, :id)
    meta = Map.get(instance, :meta) || %{}
    new_meta = Map.put(meta, @cloth_count_key, new_count)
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

  defp drop_zhanyi(conn) do
    Room.add_item(@dingduan, %ItemInstance{
      id: ItemInstance.generate_id(),
      item_id: @zhanyi_id,
      created_at: DateTime.utc_now()
    })

    conn
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
