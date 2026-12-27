defmodule Kantele.World.ItemActions.XiyuFire do
  @moduledoc """
  火折 `do_light`（`d/xiyu/obj/fire.c`，动词 `dian` / `light`）：

  ```c
  void init() { add_action("do_light", "dian"); add_action("do_light", "light"); }
  int do_light(string arg)
  {
      if (! arg) return notify_fail("你要点什么东西？\\n");
      me = this_player();
      if (! objectp(ob = present(arg, me)) &&
          ! objectp(ob = present(arg, environment(me))))
          return notify_fail("你身上和附近没有这样东西啊。\\n");
      notify_fail("这东西看上去没什么好点的。\\n");
      if (! ob->fire(me, this_object())) return 0;
      if (add_temp("count", -1) < 1) {
          write("你把火折用完，随手扔到了一边。\\n");
          destruct(this_object());
      }
      return 1;
  }
  ```

  ex 侧点燃木柴走 `Kantele.Character.FireCommand`（消费 `fire_to` 木柴并在
  房间生成篝火），这里补上 LPC 火折的 `count` 自减与用尽销毁：
  `xiyu:fire` 定义 `fire_count = 10`（每实例余量写 `instance.meta["fire_count"]`）。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.FireCommand
  alias Kantele.Character.Records
  alias Kantele.World.Item
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @arg_msg "你要点什么东西？\n"
  @not_found "你身上和附近没有这样东西啊。\n"
  @not_lightable "这东西看上去没什么好点的。\n"
  @exhausted "你把火折用完，随手扔到了一边。\n"
  @count_key "fire_count"

  @impl true
  def run(conn, %{trailing: arg, item: fire_item, instance: fire_instance, room_id: room_id}) do
    arg = String.trim(arg || "")

    cond do
      arg == "" ->
        Helpers.render_to_player(conn, @arg_msg)

      true ->
        case find_target(conn, arg, room_id) do
          nil ->
            Helpers.render_to_player(conn, @not_found)

          {target_item, _target_instance} ->
            if fire_target(target_item) do
              conn
              |> FireCommand.run(%{"item_name" => arg})
              |> consume_fire(fire_item, fire_instance)
            else
              Helpers.render_to_player(conn, @not_lightable)
            end
        end
    end
  end

  def run(_conn, _params), do: :not_handled

  defp find_target(conn, arg, room_id) do
    character = Helpers.current(conn)

    Enum.find_value(character.inventory || [], fn inst ->
      item = Item.instance_item(inst)
      if Item.matches?(item, arg), do: {item, inst}, else: nil
    end) ||
      Enum.find_value(Room.item_instances_by_id(room_id), fn inst ->
        item = Item.instance_item(inst)
        if Item.matches?(item, arg), do: {item, inst}, else: nil
      end)
  end

  defp fire_target(item) do
    not is_nil(Map.get(item.meta, :fire_to) || Map.get(item.meta, "fire_to"))
  end

  defp consume_fire(conn, fire_item, fire_instance) do
    current = count_of(fire_item, fire_instance)
    next = current - 1
    character = Helpers.current(conn)
    inv = character.inventory || []

    {inv, exhausted} =
      if next < 1 do
        {Enum.reject(inv, &(&1.id == fire_instance.id)), true}
      else
        {Enum.map(inv, fn inst ->
           if inst.id == fire_instance.id,
             do: %{inst | meta: Map.put(inst.meta || %{}, @count_key, next)},
             else: inst
         end), false}
      end

    character = %{character | inventory: inv}
    Records.save(character)

    conn = put_character(conn, character)

    if exhausted, do: Helpers.render_to_player(conn, @exhausted), else: conn
  end

  defp count_of(item, instance) do
    case Map.get(instance.meta || %{}, @count_key) do
      n when is_integer(n) -> n
      _ -> Map.get(item.meta, :fire_count, 10)
    end
  end
end
