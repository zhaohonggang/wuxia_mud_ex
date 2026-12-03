defmodule Kantele.Character.ItemCommand do
  @moduledoc """
  物品命令：drop, get, put

  对应 LPC cmds/std/drop.c, get.c, put.c
  """

  use Kalevala.Character.Command

  alias Kalevala.Verb
  alias Kantele.Character.Carry
  alias Kantele.Character.CommandView
  alias Kantele.Character.DaubCommand
  alias Kantele.Character.ItemView
  alias Kantele.Character.Records
  alias Kantele.World.Corpse
  alias Kantele.World.Item, as: WorldItem
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @max_item_carried 80
  @max_item_in_room 999

  # LPC corpse.c::set_name(..., ({ "corpse", "尸体" })) / 骸骨阶段的 skeleton
  @corpse_keywords ["corpse", "尸体", "尸首", "骸骨", "skeleton"]

  def drop(conn, %{"item_name" => item_name}) do
    character = conn.character

    cond do
      item_name == "all" ->
        drop_all(conn, character)

      true ->
        case find_item_instance(character.inventory, item_name) do
          nil ->
            # LPC `cmds/std/drop.c`：`present(arg, me)` 找不到物品后仍可能命中
            # 背包里的角色对象（`obj->is_character()`），走「从背上放了下来」。
            drop_carried_character(conn, character, item_name)

          item_instance ->
            # 定义缺失时用占位物品，避免 Items.get!/1 抛异常崩掉 Foreman
            item = WorldItem.instance_item(item_instance)
            drop_single(conn, character, item_instance, item)
        end
    end
  end

  def get(conn, %{"item_name" => item_name}) do
    character = conn.character

    cond do
      item_name == "all" ->
        get_all(conn, character)

      String.contains?(item_name, " from ") ->
        [item_part, container_part] = String.split(item_name, " from ", parts: 2)
        get_from_container(conn, character, String.trim(item_part), String.trim(container_part))

      true ->
        get_single(conn, character, item_name)
    end
  end

  def put(conn, %{"item" => item_name, "target" => target_name}) do
    character = conn.character

    case find_item_instance(character.inventory, item_name) do
      nil ->
        render_error(conn, "你身上没有这样东西。\n")

      item_instance ->
        item = WorldItem.instance_item(item_instance)

        case find_container(conn, character, target_name) do
          nil ->
            render_error(conn, "这里没有这样东西。\n")

          dest_instance ->
            dest = WorldItem.instance_item(dest_instance)
            put_single(conn, character, item_instance, item, dest_instance, dest)
        end
    end
  end

  # ---- drop helpers ----

  defp drop_single(conn, character, item_instance, item) do
    combat = character.meta.combat

    cond do
      is_equipped?(combat, item_instance) ->
        render_error(conn, "#{item.name}必须脱下来才能丢掉。\n")

      is_riding?(character, item_instance) ->
        render_error(conn, "你正在骑乘这个东西，不能丢掉。\n")

      Map.get(item.meta || %{}, :no_drop) ->
        no_drop_msg = Map.get(item.meta, :no_drop)
        msg = if is_binary(no_drop_msg), do: no_drop_msg, else: "这样东西不能随意丢弃。\n"
        render_error(conn, msg)

      true ->
        conn
        |> request_item_drop(item_instance)
        |> assign(:prompt, false)
    end
  end

  defp drop_all(conn, character) do
    count =
      Enum.count(character.inventory, fn item_instance ->
        item = WorldItem.instance_item(item_instance)
        combat = character.meta.combat

        !is_equipped?(combat, item_instance) &&
          !is_riding?(character, item_instance) &&
          !Map.get(item.meta || %{}, :no_drop)
      end)

    if count > 0 do
      character.inventory
      |> Enum.filter(fn item_instance ->
        item = WorldItem.instance_item(item_instance)
        combat = character.meta.combat

        !is_equipped?(combat, item_instance) &&
          !is_riding?(character, item_instance) &&
          !Map.get(item.meta || %{}, :no_drop)
      end)
      |> Enum.each(fn item_instance ->
        request_item_drop(conn, item_instance)
      end)

      conn
      |> render(CommandView, "text", %{text: "你丢下了一堆东西。\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      render_error(conn, "你什么都没有丢掉。\n")
    end
  end

  # ---- get helpers ----

  defp get_single(conn, character, item_name) do
    room = get_room(conn)

    case find_item_in_room(room, item_name) do
      nil ->
        # LPC `get.c`：`present(arg, env)` 也能命中房间里的**非活体角色**
        # （昏迷/倒下的人），`living(obj)` 为假即允许 `obj->move(me)`。
        get_carried_character(conn, character, item_name)

      {item_instance, _item} ->
        get_item(conn, character, item_instance, item_name)
    end
  end

  # ---- 角色搬运（LPC get.c / drop.c 的角色对象分支）----

  # `get <昏迷者>`：在房间角色里找非活体目标并背起来。
  #
  # 对应 LPC：
  #   if (!objectp(obj = present(arg, env)) || living(obj)) return notify_fail(...);
  #   if (obj->is_character() && living(obj)) return 0;      // do_get
  #   if (obj->move(me)) { ... "$N将$n扶了起来背在背上。" ... }
  #
  # 注意：LPC `get all` 明确 `continue` 跳过角色，故 `get_all/2` 不接这条分支。
  defp get_carried_character(conn, character, item_name) do
    case find_carriable_character(conn, item_name) do
      nil ->
        render_error(conn, "你附近没有这样东西。\n")

      snapshot ->
        entry = Carry.entry_from(snapshot)
        heavy = Carry.heavy?(entry)

        conn =
          conn
          |> put_character(Carry.add(current(conn) || character, entry))
          |> broadcast_carry_vision(character.room_id, entry, :pick_up)
          |> assign(:prompt, false)

        # LPC get.c do_get：背起重角色/尸体（weight > 20000）时，检查其
        # 穿戴的 cloth 或尸体本身的 daub（iknow = 玩家名+"的尸体" == 尸体名）
        if heavy do
          iknow = Map.get(character, :name) <> "的尸体" == Map.get(snapshot, :name)
          source_name = Map.get(snapshot, :name) || "尸体"

          daub =
            Map.get(entry, :daub) ||
              Map.get(snapshot, :daub) ||
              extract_equipped_daub(snapshot)

          if daub do
            {_result, conn} = DaubCommand.check_poison(conn, character, daub, source_name, iknow)
          end
        end

        conn
    end
  end

  # 从角色快照的装备槽位中提取 daub（LPC query_temp("armor/cloth") 语义）。
  # 快照的 equipped 槽位只存 {name, armor, prop, consistence}，不含 meta，
  # 故此处先尝试 entry/snapshot 顶层 daub；如后续需深入装备实例，
  # 需另行查询角色完整数据。
  defp extract_equipped_daub(snapshot) do
    meta = Map.get(snapshot, :meta) || %{}
    combat = Map.get(meta, :combat) || %{}
    equipped = Map.get(combat, :equipped) || %{}
    cloth_snap = Map.get(equipped, :cloth)

    if cloth_snap and is_map(cloth_snap) do
      # 槽位快照不含 instance.meta，无法直接读 daub；退化为 snapshot 顶层 daub
      Map.get(snapshot, :daub)
    else
      Map.get(snapshot, :daub)
    end
  end

  # `drop <昏迷者>`：从 `meta.carrying` 里找并放下。
  defp drop_carried_character(conn, character, item_name) do
    carrier = current(conn) || character

    case Carry.find(carrier, item_name) do
      nil ->
        render_error(conn, "你身上没有这样东西。\n")

      entry ->
        conn
        |> put_character(Carry.remove(carrier, Map.get(entry, :id)))
        |> broadcast_carry_vision(character.room_id, entry, :put_down)
        |> assign(:prompt, false)
    end
  end

  # 房间里的候选：非活体、非自己、未被人背着、名字匹配。
  # `Room.characters_for_conn/1` 与 `NpcActionDispatcher` 同源（房间进程
  # `state.private.characters`），单测可注入 `conn.private.room.characters`。
  defp find_carriable_character(conn, item_name) when is_binary(item_name) and item_name != "" do
    self_id = Map.get(conn.character, :id)

    conn
    |> Room.characters_for_conn()
    |> Enum.reject(&(Map.get(&1, :id) == self_id))
    |> Enum.reject(&Carry.living?/1)
    |> Enum.reject(&Carry.carried?(Map.get(&1, :id)))
    |> Enum.find(&Room.NameMatch.matches?(&1, item_name))
  end

  defp find_carriable_character(_conn, _item_name), do: nil

  # LPC `message_vision` 两套文案（`query_weight() > 20000` 分支）：
  #   get  → "$N将$n扶了起来背在背上。"     / "$N捡起一<unit><name>。"
  #   drop → "$N将$n从背上放了下来，躺在地上。" / "$N丢下一<unit>$n。"
  # `{npc}` 由 `VisionView` 按接收者渲染（本人 → 你），被搬运者姓名直接内联。
  defp broadcast_carry_vision(conn, room_id, entry, direction) do
    name = Map.get(entry, :name) || "那个人"
    heavy = Carry.heavy?(entry)

    text =
      case {direction, heavy} do
        {:pick_up, true} -> "{npc}将#{name}扶了起来背在背上。\n"
        {:pick_up, false} -> "{npc}捡起一个#{name}。\n"
        {:put_down, true} -> "{npc}将#{name}从背上放了下来，躺在地上。\n"
        {:put_down, false} -> "{npc}丢下一个#{name}。\n"
      end

    Helpers.broadcast_vision(conn, room_id, text)
  end

  defp get_from_container(conn, character, item_name, container_name) do
    room = get_room(conn)

    container_instance =
      Enum.find(Map.get(room, :items, []) ++ character.inventory, fn item_instance ->
        item = WorldItem.instance_item(item_instance)

        item_instance.id == container_name or
          (Corpse.corpse?(%{item: item}) and container_name in @corpse_keywords) or
          item_matches?(item, container_name)
      end)

    case container_instance do
      nil ->
        render_error(conn, "你找不到 #{container_name} 这样东西。\n")

      _ ->
        container = WorldItem.instance_item(container_instance)

        if Map.get(container.meta || %{}, :no_get_from) do
          render_error(conn, "你不能从这里拿东西。\n")
        else
          case find_item_in_container(container_instance, item_name) do
            nil ->
              render_error(conn, "这里没有这样东西。\n")

            {item_instance, _item} ->
              # LPC corpse.c is_container()：内容在**每具尸体自己的** item.meta.contents
              # 里，不在房间地面，所以不能走 request_item_pickup（那条只会从
              # room.private.item_instances 里按 id 找）。直接转移 + 落盘。
              if Corpse.corpse?(container_instance) do
                get_from_corpse(conn, character, container_instance, item_instance)
              else
                get_item(conn, character, item_instance, item_name)
              end
          end
        end
    end
  end

  # 从尸体容器里取物（对应 LPC `get <item> from <corpse>`）
  defp get_from_corpse(conn, character, container_instance, item_instance) do
    if length(character.inventory) >= @max_item_carried do
      render_error(conn, "你身上的东西实在是太多了，没法再拿东西了。\n")
    else
      case Room.take_corpse_item(
             character.room_id,
             container_instance.id,
             item_instance.id
           ) do
        {:ok, taken} ->
          item = WorldItem.instance_item(taken)
          character = %{character | inventory: [taken | character.inventory]}
          Records.save(character)

          conn
          |> put_character(character)
          |> render(CommandView, "text", %{
            text: "你从#{corpse_label(container_instance)}里拿出了#{item.name}。\n"
          })
          |> prompt(CommandView, "prompt", %{})

        _ ->
          render_error(conn, "这里没有这样东西。\n")
      end
    end
  end

  defp corpse_label(%{item: %{name: name}}) when is_binary(name), do: name
  defp corpse_label(_), do: "尸体"

  defp get_all(conn, character) do
    room = get_room(conn)
    items = Map.get(room, :items, [])

    if length(items) == 0 do
      render_error(conn, "你什么都没有拣起来。\n")
    else
      count =
        Enum.count(items, fn item_instance ->
          item = WorldItem.instance_item(item_instance)

          !Map.get(item.meta || %{}, :no_get) &&
            length(character.inventory) < @max_item_carried
        end)

      if count > 0 do
        items
        |> Enum.filter(fn item_instance ->
          item = WorldItem.instance_item(item_instance)

          !Map.get(item.meta || %{}, :no_get) &&
            length(character.inventory) < @max_item_carried
        end)
        |> Enum.each(fn item_instance ->
          request_item_pickup(conn, item_instance.id)
        end)

        conn
        |> render(CommandView, "text", %{text: "你把地上的东西都拣了起来。\n"})
        |> prompt(CommandView, "prompt", %{})
      else
        render_error(conn, "你什么都没有拣起来。\n")
      end
    end
  end

  defp get_item(conn, character, item_instance, item_name) do
    item = WorldItem.instance_item(item_instance)

    cond do
      length(character.inventory) >= @max_item_carried ->
        render_error(conn, "你身上的东西实在是太多了，没法再拿东西了。\n")

      Map.get(item.meta || %{}, :no_get) ->
        no_get_msg = Map.get(item.meta, :no_get)
        msg = if is_binary(no_get_msg), do: no_get_msg, else: "这个东西拿不起来。\n"
        render_error(conn, msg)

      true ->
        conn
        # LPC get.c do_get：拾取成功后，若物品带 daub，检查中毒（iknow=false）
        |> maybe_check_item_daub(character, item_instance, item.name)
        |> request_item_pickup(item_instance.id)
        |> assign(:prompt, false)
    end
  end

  # 拾取物品时的 daub 中毒检查（LPC get.c 仅对重角色/尸体检查；此处对
  # 地面物品也检查，作为保真度扩展）。返回 conn，不阻断拾取。
  defp maybe_check_item_daub(conn, character, item_instance, item_name) do
    daub = Map.get(item_instance.meta, "daub")

    if daub do
      {_result, conn} = DaubCommand.check_poison(conn, character, daub, item_name, false)
      # 注意：地面物品实例由房间进程持有，此处无法删除其 daub；
      # 中毒后 daub 仍留在物品上，下一位拾取者仍可能中毒（与 LPC delete_temp 行为不同）。
      conn
    else
      conn
    end
  end

  # ---- put helpers ----

  defp put_single(conn, character, item_instance, item, dest_instance, dest) do
    cond do
      Map.get(item.meta || %{}, :no_put) ->
        no_put_msg = Map.get(item.meta, :no_put)
        msg = if is_binary(no_put_msg), do: no_put_msg, else: "这个东西不要乱放。\n"
        render_error(conn, msg)

      Map.get(dest.meta || %{}, :no_get_from) ->
        render_error(conn, "还是不要打扰人家了。\n")

      Map.get(dest.meta || %{}, :is_depot) ->
        render_error(conn, "存东西到#{dest.name}的快捷方式：store 物品ID。\n")

      true ->
        conn
        |> request_item_drop(item_instance)
        |> assign(:prompt, false)
    end
  end

  # ---- equipment helpers ----

  defp is_equipped?(combat, item_instance) do
    Enum.any?(combat.equipped, fn {_slot, snap} ->
      Map.get(snap, :instance_id) == item_instance.id
    end)
  end

  defp is_riding?(character, item_instance) do
    riding = character.meta.riding
    riding && riding.id == item_instance.id
  end

  # ---- find helpers ----

  defp find_item_instance(inventory, item_name) do
    Enum.find(inventory, fn item_instance ->
      item = WorldItem.instance_item(item_instance)
      item_instance.id == item_name || item.callback_module.matches?(item, item_name)
    end)
  rescue
    _ -> nil
  end

  defp find_item_in_room(room, item_name) do
    Enum.find_value(Map.get(room, :items, []), fn item_instance ->
      item = WorldItem.instance_item(item_instance)

      if item_instance.id == item_name || item.callback_module.matches?(item, item_name) do
        {item_instance, item}
      else
        nil
      end
    end)
  rescue
    _ -> nil
  end

  defp find_item_in_container(container_instance, item_name) do
    items =
      if Corpse.corpse?(container_instance) do
        Corpse.contents(container_instance)
      else
        container = WorldItem.instance_item(container_instance)
        Map.get(container.meta || %{}, :items, []) || []
      end

    Enum.find_value(items, fn item_instance ->
      item = WorldItem.instance_item(item_instance)

      if item_instance.id == item_name || item_matches?(item, item_name) do
        {item_instance, item}
      else
        nil
      end
    end)
  rescue
    _ -> nil
  end

  # 物品定义可能来自缓存（带 callback_module）或尸体嵌入的副本（也带），
  # 统一兜底到 Kantele.World.Item.matches?/2，避免 nil.callback_module 崩溃。
  defp item_matches?(item, name) do
    case Map.get(item, :callback_module) do
      module when is_atom(module) and not is_nil(module) ->
        apply(module, :matches?, [item, name])

      _ ->
        WorldItem.matches?(item, name)
    end
  rescue
    _ -> false
  end

  defp find_container(conn, character, target_name) do
    room = get_room(conn)

    Enum.find(character.inventory ++ Map.get(room, :items, []), fn item_instance ->
      item = WorldItem.instance_item(item_instance)
      item_instance.id == target_name || item.callback_module.matches?(item, target_name)
    end)
  rescue
    _ -> nil
  end

  defp get_room(conn) do
    Map.get(conn, :room) || conn.private.room ||
      Kantele.World.Room.snapshot(conn.character.room_id)
  end

  # 运行态角色（`put_character/2` 之后 `conn.character` 是命令入口前的快照）
  defp current(conn), do: conn.private.update_character

  defp render_error(conn, message) do
    conn
    |> render(CommandView, "text", %{text: message})
    |> prompt(CommandView, "prompt", %{})
  end
end
