defmodule Kantele.Character.BackpackCommand do
  @moduledoc """
  背包/仓库命令（对应 `feature/user_storage.c` 的 `store/take/背包`）：

  - `store <物品>`：存入一件
  - `store <数量> <物品>`：存入多件同名物品
  - `store all`：存入所有可存放物品
  - `take <编号> <数量>`：按编号+数量取回
  - `背包`（无参数）：查看背包

  规则（与 LPC 一致）：
  - 需持有 `meta.storage_bag=N` 的背包容器才解锁（否则"你还没有背包呢。"）
  - 忙碌/战斗中拒绝存取
  - 容量 = `Backpack.capacity(combat_exp, extra)`，extra 为身上各背包容器 storage_bag 之和
  - 不可存放：装备中、食物、液体、钱币、不可克隆/`no_clone`/`no_put`/`no_store` 物品
  - 每件物品实例计 1 数量；`store all` 跳过背包容器本身

  ## 一期已对齐（§60，LPC `feature/user_storage.c` 逐条核对）

  - take：严格两整数解析、≥100 非合并拒绝、非合并随机 `start_busy(3)`（巫师豁免）
  - store/take：`msg("vision", …)` 房间广播（含行动者，`{npc}` + 中文数字 + `base_unit||unit`）
  - worn/wielded 双文案（护甲槽 vs 武器槽，`:handing` 不计入）
  - store_check 顺序对齐 LPC：钱币 → 食液 → no_clone/no_put/no_store/item_make → 装备

  ## 二期未建模（已登记，见 IMPLEMENTATION_GAP §60）

  combined 单实例 `set_amount` 模型（`Instance` 无 amount 字段）、
  `temp_dbase`/`F_SILENTDEST`/`F_UNIQUE`/`is_character` 类模型、
  通用容器内含物检查（现仅尸体 contents）、货币物品库存模型（现走 `meta.coins`）。
  """

  use Kalevala.Character.Command

  import Kalevala.Character.Conn

  alias Kalevala.Verb
  alias Kalevala.Verb.Context
  alias Kalevala.World.Item
  alias Kantele.Admin.Access
  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Item.Backpack
  alias Kantele.Util.ChineseNumber
  alias Kantele.World.Item, as: ItemDef
  alias Kantele.World.Items
  alias Kantele.World.RoomActions.Helpers

  # ---- store ----

  def store(conn, %{"rest" => rest}), do: store(conn, rest)

  def store(conn, rest) when is_binary(rest) do
    cond do
      not unlock?(conn) ->
        fail(conn, "你还没有背包呢。\n")

      Combat.busy?(conn.character.meta.combat) ->
        fail(conn, "你正忙着呢！\n")

      Combat.fighting?(conn.character.meta.combat) ->
        fail(conn, "你正在战斗中呢。\n")

      true ->
        do_store(conn, String.trim(rest || ""))
    end
  end

  def store_bare(conn, _params), do: store(conn, "")

  # ---- take ----

  def take(conn, %{"rest" => rest}), do: take(conn, rest)

  def take(conn, rest) when is_binary(rest) do
    cond do
      not unlock?(conn) ->
        fail(conn, "你还没有背包呢。\n")

      Combat.busy?(conn.character.meta.combat) ->
        fail(conn, "你正忙着呢。\n")

      Combat.fighting?(conn.character.meta.combat) ->
        fail(conn, "你正在战斗中呢。\n")

      true ->
        do_take(conn, String.trim(rest || ""))
    end
  end

  def take_bare(conn, _params), do: take(conn, "")

  # ---- 背包查看 ----

  def list(conn, _params) do
    case unlock?(conn) do
      false ->
        fail(conn, "你还没有背包呢。\n")

      true ->
        case PlayerMeta.bag(conn.character.meta) do
          [] ->
            conn
            |> render(CommandView, "text", %{text: "你的背包里没有存放任何物品。\n"})
            |> prompt(CommandView, "prompt", %{})

          bag ->
            {_has, extra} = bag_state(conn)

            text =
              Backpack.list_bag(bag) <>
                "已用 #{length(bag)}/#{Backpack.capacity(combat_exp(conn), extra)} 格。\n"

            conn
            |> render(CommandView, "text", %{text: text})
            |> prompt(CommandView, "prompt", %{})
        end
    end
  end

  # ---- store 分派 ----

  defp do_store(conn, ""), do: fail(conn, "你要存放什么东西？\n")

  defp do_store(conn, "all"), do: store_all(conn)

  defp do_store(conn, rest) do
    case parse_amount_item(rest) do
      {:ok, amount, _item_name} when amount < 1 ->
        fail(conn, "存东西的数量至少是一个。\n")

      {:ok, amount, item_name} ->
        store_named(conn, item_name, amount)

      :error ->
        store_named(conn, rest, 1)
    end
  end

  # 按名字找实例（≤amount 件），逐个逐条校验后存入
  defp store_named(conn, item_name, amount) do
    cond do
      full?(conn) ->
        fail(conn, capacity_full_text(conn))

      true ->
        case find_instances(conn.character.inventory, item_name) do
          [] ->
            fail(conn, "你身上没有这样东西。\n")

          instances ->
            collect = Enum.take(instances, amount)

            if length(collect) < amount do
              item = safe_item(List.first(instances))
              fail(conn, "你没有那么多的#{(item && item.name) || "东西"}。\n")
            else
              store_each(conn, collect)
            end
        end
    end
  end

  # store all：LPC 过滤维度（do_store L176-178）：
  #   !is_item_make && !equipped && !is_money && !is_character && !is_food && !is_liquid
  # EX 的 is_character（二期类模型）与背包容器本身_EX 侧排除见 filter。
  # 预筛只排类级维度，逐件 store_check 仍在 store_each 里跑（含 no_clone 等）。
  defp store_all(conn) do
    eligible =
      Enum.filter(conn.character.inventory, fn instance ->
        item = safe_item(instance)

        item != nil and not is_bag?(item) and store_all_eligible?(conn, instance, item)
      end)

    cond do
      full?(conn) ->
        fail(conn, capacity_full_text(conn))

      eligible == [] ->
        fail(conn, "你身上没有任何可以保存的物品。\n")

      length(eligible) > 100 ->
        fail(conn, "你身上的物品太多了，很容易搞混，你还是一个一个存吧。\n")

      true ->
        store_each(conn, eligible)
    end
  end

  defp store_all_eligible?(conn, instance, item) do
    not item_make?(instance, item) and
      not equipped_any_slot?(conn, item.name) and
      not money?(item) and
      not food?(item) and
      not liquid?(item)
  end

  defp equipped_any_slot?(conn, name) do
    character = conn.private.update_character || conn.character
    equipped = character.meta.combat.equipped || %{}

    Enum.any?(equipped, fn {_slot, snap} ->
      is_map(snap) and Map.get(snap, :name) == name
    end)
  end

  # LPC 语义：逐件 `do_store` 尽力而为，任一件被拒不回滚已存件，
  # 每件各发一条 msg("vision") + tell_object 拒绝文；已存件照常落盘。
  # 行动者文案靠 vision 的 echo 渲染（`{npc}` → 「你」），不再私发重复文本。
  defp store_each(conn, instances) do
    bag = PlayerMeta.bag(conn.character.meta)

    {results, new_bag} =
      Enum.reduce(instances, {[], bag}, fn instance, {acc_results, acc_bag} ->
        item = safe_item(instance)

        case store_check(conn, instance, item) do
          :ok ->
            {[{:stored, instance, item} | acc_results], do_store_item(acc_bag, instance, item)}

          {:error, msg} ->
            {[{:rejected, instance, msg} | acc_results], acc_bag}
        end
      end)

    results = Enum.reverse(results)

    stored_ids =
      Enum.flat_map(results, fn
        {:stored, inst, _item} -> [inst.id]
        {:rejected, _inst, _msg} -> []
      end)

    inventory = Enum.reject(conn.character.inventory, &(&1.id in stored_ids))
    character = %{conn.character | inventory: inventory}
    character = %{character | meta: PlayerMeta.put_bag(character.meta, new_bag)}
    room_id = character.room_id

    conn
    |> put_character(character)
    |> after_store_broadcast(room_id, results)
    |> prompt(CommandView, "prompt", %{})
    |> persist_only(character)
  end

  defp after_store_broadcast(conn, room_id, results) do
    Enum.reduce(results, conn, fn
      {:stored, _inst, item}, acc_conn ->
        # LPC: "$ME把" + chinese_number(amount) + un + name + "存到背包里。\n"
        text =
          "{npc}把" <>
            ChineseNumber.to_chinese(1) <> unit_of(item) <> item.name <> "存到背包里。\n"

        broadcast(acc_conn, room_id, text)

      {:rejected, _inst, msg}, acc_conn ->
        render(acc_conn, CommandView, "text", %{text: msg})
    end)
  end

  # 落盘（store 的广播路径已发完消息，只落盘不动 conn 输出）；
  # Records.save 永不抛异常，测试无 check-out 时安全吞错，见语法参考 §9。
  defp persist_only(conn, character) do
    Records.save(character)
    conn
  end

  # store_item 的可存校验（LPC store_item/1 的检查顺序）：
  #   money → food/liquid → temp_dbase/SILENTDEST/UNIQUE(二期) → no_clone/no_put/no_store
  #   → is_character/is_item_make/!clonep(二期部分) → worn/wielded → 容器内含物(二期)
  # LPC 每条拒绝都 `return 1` 吞掉该件、继续下一件，故结果是 {:error,msg} 而非中断整批。
  defp store_check(_conn, _instance, nil), do: {:error, reason_unknown_item()}

  defp store_check(conn, instance, item) do
    cond do
      money?(item) ->
        {:error, "存钱请找钱庄老板存(deposit)。\n"}

      food?(item) ->
        {:error, "食物饮水存背包里会变质的。\n"}

      liquid?(item) ->
        {:error, "食物饮水存背包里会变质的。\n"}

      no_store_flag?(item) ->
        {:error, "背包不保存#{item.name}，请你自己妥善处理。\n"}

      item_make?(instance, item) ->
        {:error, "背包不能保存#{item.name}\n"}

      not cloneable?(item) ->
        {:error, "背包不能保存#{item.name}\n"}

      true ->
        equipped_check(conn, item)
    end
  end

  # 装备中：LPC 按 query("equipped") 分 worn/wielded 两句。
  # Ex 侧护甲槽 = worn、武器槽(:weapon/:secondary_weapon) = wielded；
  # :handing 是手持态、非 LPC 的任一态，不拦截（见 remove_command 的建模说明）。
  defp equipped_check(conn, item) do
    character = conn.private.update_character || conn.character
    equipped = character.meta.combat.equipped || %{}

    cond do
      slot_named?(equipped, Combat.armor_slots(), item.name) ->
        {:error, "#{item.name}必须先脱下来才能存放。\n"}

      slot_named?(equipped, [:weapon, :secondary_weapon], item.name) ->
        {:error, "#{item.name}必须先解除装备才能存放。\n"}

      true ->
        :ok
    end
  end

  # slots 元素可能是字符串（Combat.armor_slots() 是 ~w 的字符串表）或 atom
  # （:weapon 等）；equipped 的 key 是 atom，两侧统一成字符串再比。
  defp slot_named?(equipped, slots, name) do
    wanted = Enum.map(slots, &to_string/1)

    Enum.any?(equipped, fn {slot, snap} ->
      to_string(slot) in wanted and is_map(snap) and Map.get(snap, :name) == name
    end)
  end

  # 与 LPC store_item 一致：同 file+id+name 合并数量，否则新增一条
  defp do_store_item(bag, instance, item) do
    entry = %{file: instance.item_id, name: item.name, id: item.id}

    case Backpack.store(bag, entry, 1) do
      {:ok, new_bag, _} -> new_bag
    end
  end

  # LPC `ob->is_money()`：inherit MONEY 的 combined 集合，EX 侧以 money_id
  # 标记 + combined 判定（clone/money/*.c 的金/银/钱/文）。
  # 注意：玩家手里的钱币在 EX 主模型里走 `meta.coins` 金额映射而非库存物品，
  # 此谓词只在库存里真有 money_id 物品时命中（巫师发放等路径）。
  defp money?(item), do: not is_nil(Map.get(item.meta, :money_id)) and combined?(item)

  defp food?(item), do: item.meta.food != nil

  defp liquid?(item) do
    Verb.has_matching_verb?(item.verbs, :drink, %Context{location: "inventory/self"})
  end

  defp cloneable?(item) do
    Verb.has_matching_verb?(item.verbs, :clone, %Context{location: "inventory/self"})
  end

  # LPC `ob->is_no_clone() || query("no_put") || query("no_store")`
  defp no_store_flag?(item) do
    Map.get(item.meta, :no_clone) == true ||
      Map.get(item.meta, :no_put) not in [nil, false, 0] ||
      Map.get(item.meta, :no_store) == true
  end

  # LPC `ob->is_item_make()`：锻造生成物。定义侧 %Meta{item_make: true}
  # 或实例 meta 带 "item_make"。
  defp item_make?(instance, item) do
    Map.get(item.meta, :item_make) == true ||
      Map.get(instance.meta || %{}, "item_make") == true ||
      Map.get(instance.meta || %{}, :item_make) == true
  end

  # ---- combined 判定（LPC query_amount/can_combine_to 只在 combined.c 上）----

  # 该定义是否 inherit COMBINED_ITEM/MONEY（回填的 `combined = 1`）
  defp combined?(nil), do: false

  defp combined?(item) do
    case Map.get(item.meta, :combined) do
      true -> true
      _ -> false
    end
  end

  # LPC `can_combine_to(me)`：身上已有一件同 base_name 的物品。
  # EX 库存是逐件实例，任一件 file == entry.file 即视为可合。
  defp can_combine_to?(conn, file) do
    Enum.any?(conn.character.inventory, fn inst -> inst.item_id == file end)
  end

  # ---- vision 广播（LPC msg("vision", "$ME…", me)，无 exclude 无私发）----

  defp vision_action_text(action, amount, unit, name) do
    "{npc}" <> action <> ChineseNumber.to_chinese(amount) <> unit <> name <> "。\n"
  end

  defp broadcast(conn, room_id, text) when is_binary(room_id) and room_id != "" do
    Helpers.broadcast_vision(conn, room_id, text)
  end

  defp broadcast(conn, _room_id, _text), do: conn

  # LPC: `if (!(un = ob->query("base_unit"))) un = ob->query("unit");`
  defp unit_of(item) do
    case {Map.get(item.meta, :base_unit), Map.get(item.meta, :unit)} do
      {unit, _} when is_binary(unit) and unit != "" -> unit
      {_base, unit} when is_binary(unit) -> unit
      _ -> ""
    end
  rescue
    _ -> ""
  end

  defp is_bag?(item), do: item.meta.storage_bag != nil and item.meta.storage_bag != 0

  # ---- take 分派 ----

  defp do_take(conn, rest) do
    case parse_index_amount(rest) do
      {:error, msg} ->
        fail(conn, msg)

      {:ok, _index, amount} when amount < 1 or amount > 10_000 ->
        fail(conn, "每次取物品的数量不得小于 1 同时也不能大于 10000 。\n")

      {:ok, index, amount} ->
        execute_take(conn, index, amount)
    end
  end

  defp execute_take(conn, index, amount) do
    bag = PlayerMeta.bag(conn.character.meta)

    case Backpack.take(bag, index, amount) do
      {:error, msg} ->
        fail(conn, msg)

      {:ok, entry, new_bag} ->
        case Items.get(entry.file) do
          {:ok, item} -> check_and_grant(conn, item, entry, new_bag, index)
          {:error, _reason} -> clear_ghost(conn, entry, index, bag)
        end
    end
  end

  # LPC do_take 的顺序：new 成功 → ≥100且不可合拒绝（包在此前尚未扣）
  # → 按 combined/非 combined 发放 → vision → 随机忙（仅非 combined）。
  # new 失败清格在更早一步（见 clear_ghost/4）。
  defp check_and_grant(conn, item, entry, new_bag, _index) do
    non_equipped = Enum.reject(conn.character.inventory, &equipped_instance?(conn, &1))

    if length(non_equipped) >= 100 and not can_combine_to?(conn, entry.file) do
      fail(conn, "你身上的东西实在是太多了，没法再拿东西了。\n")
    else
      grant_instances(conn, item, entry, new_bag)
    end
  end

  # LPC `!(ob = new(file))`：模板失效只清当前编号那一格（bag[n]=0; bag-=({0})），
  # 同 file 的其他条目保留。原 EX 实现按 file 全清，不对齐。
  defp clear_ghost(conn, entry, index, bag_before) do
    cleared = List.delete_at(bag_before, index - 1)
    character = %{conn.character | meta: PlayerMeta.put_bag(conn.character.meta, cleared)}
    _ = entry
    persist(conn, character, "无法取出该物品，系统自动清除之。\n")
  end

  # 按存档 file 重建实例并放回背包。
  #
  # LPC combined 分支走 set_amount(amount) 一件最多；EX Instance 无 amount
  # 字段（二期），仍逐件 new。差别只在：随机忙只在非 combined 路径掷，
  # ≥100 门槛在 combined 时放行（见 check_and_grant/5）。
  #
  # 测试注入点：conn.private[:backpack_random] 为 arity 1 函数 (n -> 0..n-1)，
  # 与项目内既有的 conn.private 注入惯例一致；生产走 :rand.uniform。
  defp grant_instances(conn, item, entry, new_bag) do
    now = DateTime.utc_now()

    instances =
      for _ <- 1..entry.amount do
        %Item.Instance{
          id: Item.Instance.generate_id(),
          item_id: entry.file,
          created_at: now
        }
      end

    character = %{conn.character | inventory: instances ++ conn.character.inventory}
    character = %{character | meta: PlayerMeta.put_bag(character.meta, new_bag)}

    character = maybe_take_busy(conn, character, combined?(item))

    conn
    |> put_character(character)
    |> broadcast(
      character.room_id,
      vision_action_text("从背包里取出", entry.amount, unit_of(item), entry.name)
    )
    |> prompt(CommandView, "prompt", %{})
    |> persist_only(character)
  end

  # LPC: `if (!wizardp(me) && random(2)) me->start_busy(3);`（仅非 combined 分支）
  defp maybe_take_busy(conn, character, true), do: character

  defp maybe_take_busy(conn, character, false) do
    if Access.wizardp(character) do
      character
    else
      case backpack_rand(conn, 2) do
        0 -> character
        _ -> put_busy(character, 3)
      end
    end
  end

  defp backpack_rand(conn, n) do
    case Map.get(conn.private, :backpack_random) do
      fun when is_function(fun, 1) -> fun.(n)
      _ -> :rand.uniform(n) - 1
    end
  end

  defp put_busy(character, rounds) do
    combat = Combat.start_busy(character.meta.combat, rounds)
    meta = %{character.meta | combat: combat}
    %{character | meta: meta}
  end

  # LPC `filter_array(all_inventory(me), (: !$1->query_temp("equipped") :))`
  # 的 EX 化：库存里未出现在任何装备快照（按实例 id 或 item_id+名）里的件。
  #
  # 快照形如 `%{name:, item_id:, instance:}`（见 wield_command 写入），
  # 以 instance.id 为最准键，item_id+name 为回落。
  defp equipped_instance?(conn, instance) do
    character = conn.private.update_character || conn.character
    equipped = character.meta.combat.equipped || %{}

    Enum.any?(equipped, fn {_slot, snap} ->
      snap_instance_id(snap) == instance.id or
        (Map.get(snap, :item_id) == instance.item_id and
           Map.get(snap, :name) == ItemDef.fetch(instance.item_id).name)
    end)
  end

  defp snap_instance_id(%{instance: %{id: id}}), do: id
  defp snap_instance_id(%{instance_id: id}), do: id
  defp snap_instance_id(_), do: nil

  # ---- 参数解析 ----

  defp parse_amount_item(rest) do
    case String.split(rest, ~r/\s+/, parts: 2) do
      [amount_str, item_name] ->
        case Integer.parse(amount_str) do
          {amount, ""} -> {:ok, amount, item_name}
          _ -> :error
        end

      _ ->
        :error
    end
  end

  # LPC `sscanf(arg, "%d %d", n, amount) != 2` → 格式错误。
  # 一期起严格两个整数；原先「单参默认数量 1」是 EX 自创行为，已退役。
  defp parse_index_amount(rest) do
    case String.split(rest, ~r/\s+/, parts: 2) do
      [index_str, amount_str] ->
        with {index, ""} <- Integer.parse(index_str),
             {amount, ""} <- Integer.parse(amount_str) do
          if index >= 1, do: {:ok, index, amount}, else: {:error, "你要取第几号物品？\n"}
        else
          _ -> {:error, "格式错误，请用 take 编号 数量 来取回物品。\n"}
        end

      _ ->
        {:error, "格式错误，请用 take 编号 数量 来取回物品。\n"}
    end
  end

  # ---- 通用 ----

  # 是否持有背包容器（item.meta.storage_bag > 0 生效；LPC query("storage_bag")）
  defp unlock?(conn) do
    {has, _extra} = bag_state(conn)
    has
  end

  # {是否解锁, storage_bag 扩展格之和}
  #
  # 走 `Forging.instance_extra/1`：实例 meta `"storage_bag"` 覆盖定义 meta，
  # 这样乾坤袋升级（+5）只作用于该玩家的那件背包实例，不改全局物品定义。
  defp bag_state(conn) do
    Enum.reduce(conn.character.inventory, {false, 0}, fn instance, {found, acc} ->
      case Kantele.World.Forging.instance_extra(instance) do
        n when is_integer(n) and n > 0 -> {true, acc + n}
        _ -> {found, acc}
      end
    end)
  end

  defp full?(conn) do
    bag = PlayerMeta.bag(conn.character.meta)
    {_has, extra} = bag_state(conn)
    length(bag) >= Backpack.capacity(combat_exp(conn), extra)
  end

  defp capacity_full_text(conn) do
    {_has, extra} = bag_state(conn)
    "你背包的 #{Backpack.capacity(combat_exp(conn), extra)} 个储藏空间全被使用了，请整理一下吧。\n"
  end

  defp combat_exp(conn), do: conn.character.meta.stats.combat_exp

  defp find_instances(inventory, item_name) do
    Enum.filter(inventory, fn instance ->
      item = safe_item(instance)
      item != nil && (instance.id == item_name || item.callback_module.matches?(item, item_name))
    end)
  end

  defp safe_item(instance) do
    Kantele.World.Item.fetch(instance.item_id)
  rescue
    _ -> nil
  end

  defp reason_unknown_item, do: "背包不能保存这件东西。\n"

  defp persist(conn, character, text) do
    Records.save(character)

    conn
    |> put_character(character)
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp fail(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
