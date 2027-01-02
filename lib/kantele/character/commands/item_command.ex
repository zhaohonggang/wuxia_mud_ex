defmodule Kantele.Character.ItemCommand do
  @moduledoc """
  物品命令：drop, get, put

  对应 LPC cmds/std/drop.c, get.c, put.c
  """

  use Kalevala.Character.Command

  alias Kalevala.Verb
  alias Kantele.Character.Carry
  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.DaubCommand
  alias Kantele.Character.ItemView
  alias Kantele.Character.Records
  alias Kantele.World.Container
  alias Kantele.World.Corpse
  alias Kantele.Item, as: KItem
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

  # LPC put.c main()：dest 先定位（me → 环境），living 恒拒；
  # no_get_from 在量词拆分之前；金额/all/单件三分支最后汇入 do_put。
  def put(conn, %{"item" => item_name, "target" => target_name}) do
    character = current(conn) || conn.character

    case find_container(conn, character, target_name) do
      nil ->
        render_error(conn, "这里没有这样东西。\n")

      dest_instance ->
        dest = WorldItem.instance_item(dest_instance)

        if truthy?(meta_get(dest, :no_get_from)) do
          render_error(conn, "还是不要打扰人家了。\n")
        else
          put_route(conn, character, item_name, dest_instance, dest)
        end
    end
  end

  defp put_route(conn, character, item_name, dest_instance, dest) do
    case parse_amount(item_name) do
      {:amount, amount, rest} ->
        put_amount(conn, character, amount, rest, dest_instance, dest)

      :plain ->
        if item_name == "all" do
          put_all(conn, character, dest_instance, dest)
        else
          put_named(conn, character, item_name, dest_instance, dest)
        end
    end
  end

  # LPC put.c 量词分支：present → query_amount → <1 → >held → 等量/拆分。
  # EX 无单实例 amount（Combined 为多实例，§60 二期未落），拆分按
  # 多实例计数等价移动（与 backpack 先例同口径）。
  defp put_amount(conn, character, amount, item_name, dest_instance, dest) do
    instances = matching_instances(character.inventory, item_name)

    cond do
      instances == [] ->
        render_error(conn, "你身上没有这样东西。\n")

      not combined_any?(instances) ->
        item = WorldItem.instance_item(hd(instances))
        render_error(conn, "#{item.name}不能被分开。\n")

      amount < 1 ->
        render_error(conn, "东西的数量至少是一个。\n")

      amount > length(instances) ->
        item = WorldItem.instance_item(hd(instances))
        render_error(conn, "你没有那么多的#{item.name}。\n")

      true ->
        total = Enum.take(instances, amount)
        do_put(conn, character, total, dest_instance, dest)
    end
  end

  # LPC put.c `all` 分支：遍历 all_inventory(me)，跳过 dest 本身，
  # 每件走 do_put（各自的拒绝文案照发），最后恒写 "Ok.\n"。
  defp put_all(conn, character, dest_instance, dest) do
    candidates =
      Enum.reject(character.inventory, fn instance -> instance.id == dest_instance.id end)

    conn =
      Enum.reduce(candidates, conn, fn instance, acc ->
        do_put(acc, acc_character(acc, character), [instance], dest_instance, dest,
          silent_success: true
        )
      end)

    conn
    |> render(CommandView, "text", %{text: "Ok.\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp put_named(conn, character, item_name, dest_instance, dest) do
    case find_item_instance(character.inventory, item_name) do
      nil -> render_error(conn, "你身上没有这样东西。\n")
      instance -> do_put(conn, character, [instance], dest_instance, dest)
    end
  end

  # ---- drop helpers ----

  # LPC drop.c::do_drop() 拒绝序：riding（本引擎 EX 原文「不能丢掉」）→
  # depot → no_drop →（环境 no_drop：EX 未接线，见 GAP P0-5）→ equipped。
  # no_drop 判定用 LPC 真值（lpc_truthy?/1）：0 与 nil/false 一律放行——
  # 此前 `Map.get(...)` 裸真值会把存量 0 错判为拒（Elixir 中 0 为真）。
  defp drop_single(conn, character, item_instance, item) do
    combat = character.meta.combat
    no_drop = meta_get(item, :no_drop)

    cond do
      is_riding?(character, item_instance) ->
        render_error(conn, "你正在骑乘这个东西，不能丢掉。\n")

      truthy?(meta_get(item, :is_depot)) ->
        render_error(conn, "#{item.name}你也舍得丢弃？\n")

      lpc_truthy?(no_drop) ->
        msg = if is_binary(no_drop), do: no_drop, else: "这样东西不能随意丢弃。\n"
        render_error(conn, msg)

      is_equipped?(combat, item_instance) ->
        render_error(conn, "#{item.name}必须脱下来才能丢掉。\n")

      true ->
        conn
        |> request_item_drop(item_instance)
        |> assign(:prompt, false)
    end
  end

  # LPC drop all：逐件走 do_drop(raw=1)，riding 件走「飞身跳下」，其余
  # 拒绝件静默跳过。EX 此前用 equipped/riding/no_drop 三门过滤——P0-5 起
  # no_drop 换 lpc_truthy?/1（0 放行，与单丢同口径）；depot 件 EX 无定义
  # 数据（字段预留），过滤口径一致即可。他处（is_depot）未来回填时需与
  # drop_single 同步加门并补测试。
  defp drop_all(conn, character) do
    droppable = fn item_instance ->
      item = WorldItem.instance_item(item_instance)
      combat = character.meta.combat

      !is_equipped?(combat, item_instance) &&
        !is_riding?(character, item_instance) &&
        !lpc_truthy?(meta_get(item, :no_drop))
    end

    count = Enum.count(character.inventory, droppable)

    if count > 0 do
      character.inventory
      |> Enum.filter(droppable)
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

    if cloth_snap && is_map(cloth_snap) do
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

  # LPC get.c 的 from 分支：env = present(from, me) 在前，
  # present(from, environment(me)) 兜底；me == env（搜自己）拒搜身。
  # no_get_from 在 EX 普通容器上无巫师通道，给「你不能搜身。」（逐字）。
  defp get_from_container(conn, character, item_name, container_name) do
    character = current(conn) || character

    case find_container_instance(conn, character, container_name) do
      nil ->
        render_error(conn, "你找不到 #{container_name} 这样东西。\n")

      container_instance ->
        if container_instance.id == character.id do
          render_error(conn, "毛病！你要搜自己的身？\n")
        else
          get_from_found(conn, character, item_name, container_instance)
        end
    end
  end

  defp get_from_found(conn, character, item_name, container_instance) do
    container = WorldItem.instance_item(container_instance)

    cond do
      truthy?(meta_get(container, :no_get_from)) ->
        render_error(conn, "你不能搜身。\n")

      item_name == "all" ->
        get_all_from_container(conn, character, container_instance, container)

      true ->
        case parse_amount(item_name) do
          {:amount, amount, rest} ->
            get_amount_from_container(conn, character, container_instance, amount, rest)

          :plain ->
            get_named_from_container(conn, character, container_instance, item_name)
        end
    end
  end

  # LPC get.c `all` 分支（带 from）：先 `!query_max_encumbrance()` 拒非容器，
  # 再逐件 do_get(raw=1) 原文直写（「你从<容器>中拿出一<unit><name>。\n」，
  # 房间 env 则「你捡起一…」），最后按 env 类型发总括 vision + 「捡好了。」。
  # 尸体是 LPC character（is_character 路径「从…身上搜出」）——EX 尸体实例
  # 走「<明/尸名>把<容器名>里面的东西都拿了出来」统一口径（与旧尸体 get 路径一致）：
  # 逐件 raw 与总括对尸体同样发出（LPC 尸体分支不会静默）。
  defp get_all_from_container(conn, character, container_instance, container) do
    max_enc = meta_get(container, :max_encumbrance)

    if not (is_integer(max_enc) and max_enc > 0) and not Corpse.corpse?(container_instance) do
      render_error(conn, "那不是容器。\n")
    else
      # 现行内容以背包副本（房间容器以房间进程）为准，contents 快照取最新一份
      msg = msg_prefix(conn, character, container_instance, container, max_enc)

      {conn, character, taken} = get_all_take(conn, character, container_instance, msg)

      if taken > 0 do
        conn =
          Helpers.broadcast_vision(
            conn,
            character.room_id,
            "#{character.name}把#{container.name}里面的东西都拿了出来。\n",
            exclude_actor: true
          )

        conn
        |> render(CommandView, "text", %{text: "捡好了。\n"})
        |> prompt(CommandView, "prompt", %{})
      else
        render_error(conn, "你什么都没有拣起来。\n")
      end
    end
  end

  # raw 逐件行前缀：ROOM 容器取房间地板口吻；背包/尸体取「你从…中拿出」。
  # 房间容器 = dest 不在背包且非尸体（kill 分支的地点概念）。
  defp msg_prefix(conn, character, container_instance, container, _max_enc) do
    if container_location(conn, character, container_instance) == :room and
         not Corpse.corpse?(container_instance) do
      :floor
    else
      {:container, container}
    end
  end

  defp raw_line(:floor, instance) do
    "你捡起一#{unit_of(instance)}#{item_name_of(instance)}。\n"
  end

  defp raw_line({:container, container}, instance) do
    "你从#{container.name}中拿出一#{unit_of(instance)}#{item_name_of(instance)}。\n"
  end

  defp get_all_take(conn, character, container_instance, msg_prefix) do
    # 背包每次取件后现行快照要同步（put_character/2 不改 conn.character）。
    #
    # 现行内容：背包容器从 acc_char.inventory 现取（连续取走后 backing 副本已变，
    # 入口快照过期）；房间容器每件经 Room.take_container_item 在房间进程内取，
    # 容器实例本身不动，故快照 contents 只用于枚举 id。
    Enum.reduce(
      list_all_contents(character, container_instance),
      {conn, character, 0},
      fn instance, {acc_conn, acc_char, taken} ->
        cond do
          length(acc_char.inventory) >= @max_item_carried ->
            {acc_conn, acc_char, taken}

          child_no_get?(instance) ->
            {acc_conn, acc_char, taken}

          true ->
            case container_take_one(acc_conn, acc_char, container_instance, instance) do
              {:ok, new_conn, new_char} ->
                new_conn =
                  new_conn
                  |> maybe_check_item_daub(new_char, instance, item_name_of(instance))
                  |> render(CommandView, "text", %{text: raw_line(msg_prefix, instance)})

                {new_conn, new_char, taken + 1}

              :error ->
                {acc_conn, acc_char, taken}
            end
        end
      end
    )
  end

  # get all 的枚举源：背包容器取现行背包副本的内容；房间容器取入口快照
  # （逐件取用 Room 进程现行值，快照只作 id 枚举，后续件若已被取走容器侧
  # 返回 :error 自动跳过，同 LPC inv 快照行为）。
  defp list_all_contents(character, container_instance) do
    case Enum.find(character.inventory, &(&1.id == container_instance.id)) do
      nil -> Container.contents(container_instance)
      inv -> Container.contents(inv)
    end
  end

  defp child_no_get?(instance) do
    truthy?(meta_get(WorldItem.instance_item(instance), :no_get))
  end

  # 从容器取出**一件**（背包容器就地改副本；房间容器走 Room 写回）。
  # 成功返回 {:ok, conn, character}，失败 :error（容器原样不动）。
  defp container_take_one(conn, character, container_instance, instance) do
    if container_instance.id in Enum.map(character.inventory, & &1.id) do
      remaining =
        character.inventory
        |> Enum.find(&(&1.id == container_instance.id))
        |> Container.contents()
        |> Enum.reject(&(&1.id == instance.id))

      new_container =
        character.inventory
        |> Enum.find(&(&1.id == container_instance.id))
        |> Container.place_contents(remaining)

      new_inventory =
        Enum.map(character.inventory, fn inv ->
          if inv.id == container_instance.id, do: new_container, else: inv
        end)

      character = %{character | inventory: [instance | new_inventory]}
      Records.save(character)
      {:ok, put_character(conn, character), character}
    else
      case Room.take_container_item(character.room_id, container_instance.id, instance.id) do
        {:ok, taken} ->
          character = %{character | inventory: [taken | character.inventory]}
          Records.save(character)
          {:ok, put_character(conn, character), character}

        _ ->
          :error
      end
    end
  end

  # LPC get.c 量词分支：present → query_amount → <1 → >held → 等量/拆分；
  # do_get 的背包满闸（>= 80）在 move 前拦截。战斗忙门同理（1/3）。
  defp get_amount_from_container(conn, character, container_instance, amount, item_name) do
    contents = Container.contents(container_instance)
    matches = matching_instances(contents, item_name)

    # LPC get.c 量词分支守卫序：present → query_amount → <1 → >held；
    # 满包闸在 do_get 内（present/query_amount 之后、move 之前），
    # 故不可分/<1/>held 的文案优先于满包文案。
    cond do
      matches == [] ->
        render_error(conn, "这里没有这样东西。\n")

      not combined_any?(matches) ->
        item = WorldItem.instance_item(hd(matches))
        render_error(conn, "#{item.name}不能被分开拿走。\n")

      amount < 1 ->
        render_error(conn, "东西的个数至少是一个。\n")

      amount > length(matches) ->
        item = WorldItem.instance_item(hd(matches))
        render_error(conn, "这里没有那麽多的#{item.name}。\n")

      length(character.inventory) >= @max_item_carried ->
        render_error(conn, "你身上的东西实在是太多了，没法再拿东西了。\n")

      true ->
        take = Enum.take(matches, amount)
        character = fighting_busy(conn, character, if(amount == length(matches), do: 1, else: 3))
        get_many_from_container(conn, character, container_instance, take)
    end
  end

  defp get_named_from_container(conn, character, container_instance, item_name) do
    contents = Container.contents(container_instance)

    case Enum.find(contents, fn instance ->
           item = WorldItem.instance_item(instance)
           instance.id == item_name || item_matches?(item, item_name)
         end) do
      nil ->
        render_error(conn, "这里没有这样东西。\n")

      instance ->
        cond do
          length(character.inventory) >= @max_item_carried ->
            render_error(conn, "你身上的东西实在是太多了，没法再拿东西了。\n")

          child_no_get?(instance) ->
            no_get_msg = meta_get(WorldItem.instance_item(instance), :no_get)
            msg = if is_binary(no_get_msg), do: no_get_msg, else: "这个东西拿不起来。\n"
            render_error(conn, msg)

          true ->
            character = fighting_busy(conn, character, 1)
            get_many_from_container(conn, character, container_instance, [instance])
        end
    end
  end

  defp get_many_from_container(conn, character, container_instance, instances) do
    {conn, character, _taken} =
      Enum.reduce(instances, {conn, character, 0}, fn instance, {acc_conn, acc_char, taken} ->
        if length(acc_char.inventory) >= @max_item_carried do
          {acc_conn, acc_char, taken}
        else
          case container_take_one(acc_conn, acc_char, container_instance, instance) do
            {:ok, new_conn, new_char} -> {new_conn, new_char, taken + 1}
            :error -> {acc_conn, acc_char, taken}
          end
        end
      end)

    conn = maybe_check_item_daub(conn, character, hd(instances), item_name_of(hd(instances)))
    dest = WorldItem.instance_item(container_instance)
    text = "你从#{dest.name}中拿出了#{mount_group_name(instances)}。\n"

    conn
    |> put_character(character)
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  # LPC do_get（非 raw）恒单件量词：combined 栈一 obj → 「一<unit><name>」。
  # EX 同组多实例无单栈，首件量词即等价呈现；不写阿拉伯数字件数。
  defp mount_group_name(instances) do
    first = hd(instances)
    "一" <> unit_of(first) <> item_name_of(first)
  end

  # LPC get.c：is_fighting && !is_busy → start_busy(1 或拆分 3)。
  # 返回更新后的 character（调用方经 get_many 回写），
  # conn 仅透传（busy 不经事件落盘，走角色快照即可）。
  defp fighting_busy(_conn, character, rounds) do
    combat = character.meta.combat

    if Combat.fighting?(combat) and Map.get(combat, :busy, 0) == 0 do
      %{character | meta: %{character.meta | combat: Combat.start_busy(combat, rounds)}}
    else
      character
    end
  end

  # 地面 `get all`（LPC get.c 无 from 分支）：战斗中拒、逐件 raw 直写、
  # 末尾总括「你把地上的东西都拣了起来。」+「捡好了。」。
  defp get_all(conn, character) do
    character = current(conn) || character
    combat = character.meta.combat

    cond do
      combat && Combat.fighting?(combat) ->
        render_error(conn, "你还在战斗中！只能一次拿一样。\n")

      true ->
        do_get_all_on_floor(conn, character)
    end
  end

  defp do_get_all_on_floor(conn, character) do
    room = get_room(conn)
    items = Map.get(room, :items, [])

    if length(items) == 0 do
      render_error(conn, "你什么都没有拣起来。\n")
    else
      conn =
        Enum.reduce(items, conn, fn item_instance, acc ->
          take_floor_item(acc, current(acc) || character, item_instance)
        end)

      conn
      |> render(CommandView, "text", %{text: "你把地上的东西都拣了起来。\n"})
      |> render(CommandView, "text", %{text: "捡好了。\n"})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defp take_floor_item(conn, character, item_instance) do
    item = WorldItem.instance_item(item_instance)

    cond do
      truthy?(meta_get(item, :no_get)) ->
        conn

      length(character.inventory) >= @max_item_carried ->
        conn

      true ->
        conn
        |> maybe_check_item_daub(character, item_instance, item.name)
        |> request_item_pickup(item_instance.id)
    end
  rescue
    _ -> conn
  end

  defp get_item(conn, character, item_instance, item_name) do
    item = WorldItem.instance_item(item_instance)

    cond do
      length(character.inventory) >= @max_item_carried ->
        render_error(conn, "你身上的东西实在是太多了，没法再拿东西了。\n")

      # 与 take_floor_item 同口径的 truthy? 门此前写成了裸真值：no_get=0
      # 时 Elixir 真值会把能拿的物品错判为拒（P0-5 同源修复）。
      truthy?(meta_get(item, :no_get)) ->
        no_get_msg = meta_get(item, :no_get)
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

  # LPC do_put()：depot → 非容器 → 计数满 → no_put → 尸体对象 →
  # 自套 → move（重量闸在房间容器上复查）。每件独立判定，
  # 拒绝文案经 tell_object 直发（render_error 同效）。
  # 功德箱捐款分支（LPC box.c::do_put）：目标功德箱 + 放入 silver + 数量>=5 + 乞丐(beggarlvl>0)
  # 时执行捐款（消耗银子、减 beggarlvl、增箱子 amount、广播文案），不走普通 put_transfer。
  defp do_put(conn, character, instances, dest_instance, dest, opts \\ []) do
    item = WorldItem.instance_item(hd(instances))
    location = container_location(conn, character, dest_instance)

    # put all 连续放入时入口 dest 快照会过期；dest 在背包内统一取现行那份
    # （与 put_transfer 同口径），保证计数闸与转移写的是同一份内容。
    dest_instance = current_dest_instance(character, dest_instance, location)
    dest = WorldItem.instance_item(dest_instance)

    # --- 功德箱捐款（优先于普通 put）---
    if charity_donation?(character, instances, dest, item) do
      execute_charity_donation(conn, character, instances, dest_instance, dest, location)
    else
      case put_rejection(conn, character, instances, dest_instance, dest, item, location) do
        nil ->
          put_transfer(conn, character, instances, dest_instance, dest, location, opts)

        {:reject, text} ->
          tell(conn, text)
      end
    end
  end

  # --- 功德箱捐款辅助（LPC box.c::do_put 捐款分支）---

  # 功德箱（d/city/obj/box.c）与慈善箱（d/suzhou/obj/box.c）同构，仅名称不同。
  defp charity_donation?(_character, _instances, dest, _item) do
    dest.name in ["功德箱", "慈善箱"]
  end

  defp execute_charity_donation(conn, character, instances, dest_instance, dest, location) do
    # 筛选出 silver 货币实例
    silver_instances =
      Enum.filter(instances, fn instance ->
        it = WorldItem.instance_item(instance)
        KItem.is_currency?(it) and Map.get(it.meta || %{}, "money_id") == "silver"
      end)

    amount = length(silver_instances)

    cond do
      amount < 5 ->
        tell(conn, "#{dest.name}只接受每次不少于5两的白银捐款。\n")

      true ->
        # 玩家乞丐等级
        lvl = beggarlvl_of(character)

        cond do
          lvl <= 0 ->
            tell(conn, "你不是乞丐，无法在#{dest.name}前捐款。\n")

          true ->
            first = hd(silver_instances)
            unit = unit_of(first)
            name = item_name_of(first)

            # 广播捐款文案（LPC HIY 黄色：$N将一%s%s放进%s。）
            text = "{npc}将一#{unit}#{name}放进#{dest.name}。\n"
            conn = Helpers.broadcast_vision(conn, character.room_id, text)

            # 从背包移除 silver 实例
            silver_ids = Enum.map(silver_instances, & &1.id)

            character = %{
              character
              | inventory: Enum.reject(character.inventory, &(&1.id in silver_ids))
            }

            # 减 beggarlvl（amount/5，不低于 0）
            reduce = div(amount, 5)
            character = update_beggarlvl(character, -reduce)

            # 增加功德箱 amount（房间内走房间进程；背包内直接改 inventory）
            character =
              increase_box_amount(character, character.room_id, dest_instance, amount, location)

            # 落盘
            Records.save(character)
            conn = put_character(conn, character)

            conn
        end
    end
  end

  defp beggarlvl_of(character) do
    case Map.get(character.meta, :family) do
      family when is_map(family) ->
        case Map.get(family, :beggarlvl) || Map.get(family, "beggarlvl") do
          lvl when is_integer(lvl) -> lvl
          _ -> env_beggarlvl(character)
        end

      _ ->
        env_beggarlvl(character)
    end
  end

  defp env_beggarlvl(character) do
    case Map.get(Map.get(character.meta, :env, %{}), :beggarlvl) ||
           Map.get(Map.get(character.meta, :env, %{}), "beggarlvl") do
      lvl when is_integer(lvl) -> lvl
      _ -> 0
    end
  end

  defp update_beggarlvl(character, delta) do
    family = Map.get(character.meta, :family) || %{}
    current = Map.get(family, :beggarlvl) || Map.get(family, "beggarlvl") || 0

    if is_integer(current) and current > 0 do
      new_lvl = max(current + delta, 0)
      new_family = Map.put(family, :beggarlvl, new_lvl)
      %{character | meta: %{character.meta | family: new_family}}
    else
      env = Map.get(character.meta, :env) || %{}
      current_env = Map.get(env, :beggarlvl) || Map.get(env, "beggarlvl") || 0

      if is_integer(current_env) and current_env > 0 do
        new_lvl = max(current_env + delta, 0)
        new_env = Map.put(env, :beggarlvl, new_lvl)
        %{character | meta: %{character.meta | env: new_env}}
      else
        character
      end
    end
  end

  defp increase_box_amount(character, room_id, dest_instance, amount, location) do
    # LPC `add("amount", amount)` 在箱子对象原有初值（30）上累加；EX 初值在
    # 物品定义 meta.amount，实例 meta 只累积增量，故此处取二者之和。
    dest_meta = WorldItem.instance_item(dest_instance).meta || %{}
    base = Map.get(dest_meta, :amount) || Map.get(dest_meta, "amount") || 0

    case location do
      :inventory ->
        new_inventory =
          Enum.map(character.inventory, fn instance ->
            if instance.id == dest_instance.id do
              meta = Map.get(instance, :meta) || %{}

              %{
                instance
                | meta: Map.put(meta, :amount, (Map.get(meta, :amount) || 0) + base + amount)
              }
            else
              instance
            end
          end)

        %{character | inventory: new_inventory}

      :room ->
        Room.update_item(room_id, dest_instance.id, fn box_instance ->
          meta = Map.get(box_instance, :meta) || %{}

          %{
            box_instance
            | meta: Map.put(meta, :amount, (Map.get(meta, :amount) || 0) + base + amount)
          }
        end)

        character
    end
  end

  # LPC do_put 的拒绝序：depot → 非容器 → 计数满 → no_put → 尸体对象 → 自套。
  # 返回 nil 表示放行（转 move/transfer），{:reject, text} 为直发文案。
  defp put_rejection(conn, character, instances, dest_instance, dest, item, location) do
    cond do
      truthy?(meta_get(dest, :is_depot)) ->
        {:reject, "存东西到#{dest.name}的快捷方式：store 物品ID。\n"}

      not Container.container?(dest) ->
        {:reject, "#{dest.name}不是容器，你不能把东西放进去。\n"}

      # #52 容器侧 reject()（LPC d/baituo/obj/zhulou.c::reject）：
      # 放东西进竹篓时按「被放对象是否蛇类」给不同 notify_fail。
      is_map(reject = meta_get(dest, :reject)) ->
        msg =
          if meta_get(item, :race) == "蛇类" do
            Map.get(reject, :snake_msg) || Map.get(reject, "snake_msg")
          else
            Map.get(reject, :other_msg) || Map.get(reject, "other_msg")
          end

        {:reject, msg || "这竹篓是用来捉蛇的。\n"}

      Container.count_full?(container_contents_now(location, character, dest_instance)) ->
        {:reject, "#{dest.name}里面的东西实在是太多了，你没法再放东西了。\n"}

      # LPC put.c::do_put 用 `!undefinedp(msg = obj->query("no_put"))`——
      # **定义即拒**（值 0 也拒），与 drop/get 的真值判定不同；backpack
      # 的存仓判定则是 query 真值（user_storage.c），两处必须区别（P0-5）。
      not is_nil(meta_get(item, :no_put)) ->
        no_put_msg = meta_get(item, :no_put)
        if is_binary(no_put_msg), do: {:reject, no_put_msg}, else: {:reject, "这个东西不要乱放。\n"}

      true ->
        put_reject_late(instances, dest_instance, item)
    end
  end

  # LPC do_put 尾段：被放对象本身是尸体拒（与 dest 无关、不限件数，拆分后
  # 每对象独立判定取首件等价）；单件且 dest 即自身（装自己）拒。
  defp put_reject_late(instances, dest_instance, item) do
    cond do
      Corpse.corpse?(hd(instances)) ->
        {:reject, "你无法把#{item.name}塞进去。\n"}

      length(instances) == 1 and hd(instances).id == dest_instance.id ->
        {:reject, "嗯... 自己套自己，你的想法比较有趣。\n"}

      true ->
        nil
    end
  end

  # 背包内 dest：先从 inventory 摘下待放物、把 dest 内容更新后
  # 一并回写（同一 character 快照一次落盘）。房间内 dest：
  # Room.put_into_room_item/4 在房间进程内复查容量并写回，
  # 成功才从背包摘除（失败保持背包不动，对应 LPC move 失败回滚）。
  defp put_transfer(conn, character, instances, dest_instance, dest, :inventory, opts) do
    ids = Enum.map(instances, & &1.id)
    remaining = Enum.reject(character.inventory, &(&1.id in ids))

    # dest 必须取现行角色里的那份（put all 连续放入时入口快照已过期）
    current_dest = current_dest_instance(character, dest_instance, :inventory)

    updated_dest =
      Container.place_contents(current_dest, Container.contents(current_dest) ++ instances)

    new_inventory =
      Enum.map(remaining, fn instance ->
        if instance.id == dest_instance.id, do: updated_dest, else: instance
      end)

    character = %{character | inventory: new_inventory}
    Records.save(character)

    put_success(conn, character, instances, dest, opts)
  end

  defp put_transfer(conn, character, instances, dest_instance, dest, :room, opts) do
    add_weight =
      Enum.reduce(instances, 0, fn instance, acc ->
        acc + Container.weight_of_instance(instance)
      end)

    capacity = fn contents ->
      cond do
        Container.count_full?(contents) -> :full
        Container.encumb_full?(dest, contents, add_weight) -> :full
        true -> {:ok, contents}
      end
    end

    case Room.put_into_room_item(character.room_id, dest_instance.id, instances, capacity) do
      :ok ->
        ids = Enum.map(instances, & &1.id)
        character = %{character | inventory: Enum.reject(character.inventory, &(&1.id in ids))}
        Records.save(character)
        put_success(conn, character, instances, dest, opts)

      {:error, :full} ->
        tell(conn, "#{dest.name}里面的东西实在是太多了，你没法再放东西了。\n")

      _ ->
        conn
    end
  end

  defp put_success(conn, character, instances, dest, opts) do
    conn = put_character(conn, character)

    if Keyword.get(opts, :silent_success, false) do
      conn
    else
      text = "{npc}将一#{unit_of(hd(instances))}#{item_name_of(hd(instances))}放进#{dest.name}。\n"

      conn
      |> Helpers.broadcast_vision(character.room_id, text)
      |> assign(:prompt, false)
    end
  end

  # ---- 容器辅助（P0-1）----

  # dest 位置：背包内优先（LPC present(target, me) 在前），
  # 房间地面兜底（present(target, environment(me))）；living 角色
  # 目标本轮不落（见 GAP 条 1 说明）。
  defp container_location(conn, character, dest_instance) do
    if Enum.any?(character.inventory, &(&1.id == dest_instance.id)) do
      :inventory
    else
      _ = conn
      :room
    end
  end

  # dest 在背包内的现行副本（put all 连放时入口快照已过期，统一从这里取）；
  # 房间 dest 快照即房间进程副本的视图，调用方自有现行读（container_contents_now）。
  defp current_dest_instance(character, dest_instance, :inventory) do
    Enum.find(character.inventory, &(&1.id == dest_instance.id)) || dest_instance
  end

  defp current_dest_instance(_character, dest_instance, :room), do: dest_instance

  defp container_contents_now(:inventory = _location, _character, dest_instance),
    do: Container.contents(dest_instance)

  defp container_contents_now(:room, character, dest_instance) do
    # 房间容器的现行内容以房间进程为准（快照可能滞后）；
    # 进程不可达时回退快照双读（测试 FakeRoom 亦走此路）。
    fallback = Container.contents(dest_instance)

    case Room.get_item(character.room_id, dest_instance.id) do
      {:ok, fresh} -> Container.contents(fresh)
      _ -> fallback
    end
  end

  defp meta_get(item, key) do
    meta = Map.get(item, :meta) || %{}
    Map.get(meta, key) || Map.get(meta, to_string(key))
  end

  defp truthy?(true), do: true
  defp truthy?(1), do: true
  defp truthy?("true"), do: true
  defp truthy?(_), do: false

  # LPC 真值判定：nil/false/0 为假（`query()` 返回 undefined → nil），其余
  # （含任意整数、任意字符串）为真。给「拒绝语可能是自定义字符串」的键用
  # （drop 的 no_drop）：与上面的 truthy?（仅认 true/1/"true"）不同，它才保留字符串形态。
  defp lpc_truthy?(nil), do: false
  defp lpc_truthy?(false), do: false
  defp lpc_truthy?(0), do: false
  defp lpc_truthy?(_), do: true

  defp tell(conn, message) do
    if is_binary(message) and message != "" do
      conn
      |> render(CommandView, "text", %{text: ensure_newline(message)})
      |> prompt(CommandView, "prompt", %{})
    else
      conn
    end
  end

  defp ensure_newline(message) do
    if String.ends_with?(message, "\n"), do: message, else: message <> "\n"
  end

  defp unit_of(instance) do
    item = WorldItem.instance_item(instance)
    base = meta_get(item, :base_unit)
    unit = meta_get(item, :unit)

    cond do
      is_binary(base) and base != "" -> base
      is_binary(unit) and unit != "" -> unit
      true -> "个"
    end
  rescue
    _ -> "个"
  end

  defp item_name_of(instance) do
    instance
    |> WorldItem.instance_item()
    |> Map.get(:name, "")
  rescue
    _ -> ""
  end

  # LPC sscanf(item, "%d %s", amount, item)：数字 + 空格 + 余串。
  defp parse_amount(text) when is_binary(text) do
    case String.split(text, " ", parts: 2) do
      [num, rest] ->
        case Integer.parse(String.trim(num)) do
          {amount, ""} when rest != "" -> {:amount, amount, String.trim(rest)}
          _ -> :plain
        end

      _ ->
        :plain
    end
  end

  defp parse_amount(_), do: :plain

  defp matching_instances(inventory, item_name) do
    Enum.filter(inventory, fn instance ->
      item = WorldItem.instance_item(instance)
      instance.id == item_name || item_matches?(item, item_name)
    end)
  rescue
    _ -> []
  end

  defp combined_any?(instances) do
    Enum.any?(instances, fn instance ->
      truthy?(meta_get(WorldItem.instance_item(instance), :combined))
    end)
  end

  defp acc_character(acc, fallback), do: current(acc) || fallback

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

  # LPC present(target, me) → present(target, environment(me))：
  # 背包在前、房间在后；living 角色目标不返回（落「这里没有」）。
  defp find_container(conn, character, target_name) do
    room = get_room(conn)

    Enum.find(character.inventory ++ Map.get(room, :items, []), fn item_instance ->
      item = WorldItem.instance_item(item_instance)

      item_instance.id == target_name || item_matches?(item, target_name)
    end)
  rescue
    _ -> nil
  end

  # get from 侧的目标定位同口径（尸体关键词别名走 @corpse_keywords）。
  defp find_container_instance(conn, character, container_name) do
    room = get_room(conn)

    Enum.find(character.inventory ++ Map.get(room, :items, []), fn item_instance ->
      item = WorldItem.instance_item(item_instance)

      item_instance.id == container_name ||
        (Corpse.corpse?(item_instance) and container_name in @corpse_keywords) ||
        item_matches?(item, container_name)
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
