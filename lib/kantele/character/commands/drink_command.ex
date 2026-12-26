defmodule Kantele.Character.DrinkCommand do
  @moduledoc """
  喝：`drink <物品>`（别名 `喝`、`heal`、`喝药`）

  两条互斥路径，判定依据是物品定义有没有 `liquid`（`Item.Meta.liquid`）：

  1. **容器液体**（`set("liquid", ([...]))` 的酒袋/茶碗/水壶）—— 按 LPC
     `cmds/std/drink.c` 的语义：余量减一、房间广播、喝空后提示；
     余量记在**实例** meta（`Kantele.World.Item.Liquid`），不动共享定义。
  2. **药水**（`Item.Meta.medicine`）—— 经 `Kantele.Item.Effect.consume/3`
     数据驱动解读（恢复气血/精力/内力等），喝完消耗掉这一件。

  ## 与 LPC 的已知差异

  - LPC 的 `water` 摄入（`me->add("water", 30)`）与 `max_water_capacity()`
    属饥饿/口渴子系统：该子系统已建（见 `Kantele.Character.Vitals.food/water` 与
    `Kantele.Feature.Damage.heal_up/1` 每心跳扣减）。每喝一口容器液体回 30 点饮水度，
    封顶 `max_water_capacity()`（见 `add_water/2`）。
  - LPC 支持 `drink <液体> in <容器>` / `in all <包裹>` 的语法，
    本引擎的解析器只给单个 `item_name`，故只支持直接指定容器。

  ## 醉酒（`condition/drunk`）

  按 `cmds/std/drink.c` 原顺序，**最后一口不挂醉度**：

      ob->add("liquid/remaining", -1);
      message_vision(…);
      me->add("water", 30);
      ob->do_effect();
      if (!ob->query("liquid/remaining")) { …「喝得一滴也不剩」…; return 1; }   // ← 提前返回
      switch (ob->query("liquid/type")) { case "alcohol": apply_condition("drunk", …); }

  即 `remaining` 归零的那一口走提前返回，**跳过** `switch` → 不累加醉度。
  这是 LPC 源码的既有行为（对 1 口装的小瓶尤其明显），此处忠实保留。
  醉度本身见 `Kantele.Drunk`（三档发作 + 过量昏厥）。
  """

  use Kalevala.Character.Command

  alias Kalevala.Verb
  alias Kantele.Character.CommandView
  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.Conditions
  alias Kantele.Character.Records
  alias Kantele.Item.Effect
  alias Kantele.World.Item.Liquid
  alias Kantele.World.Item.Consumable
  alias Kantele.World.Container
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.Items

  # 单 clause：item_name 必填，container_name 可选（历史直接调用只给 item_name）
  def run(conn, params) do
    raw_name = Map.get(params, "item_name") || ""
    container_name = Map.get(params, "container_name")

    # LPC drink.c 支持 `drink <液体> in <容器>`：路由 text 贪婪吃下整串，
    # 这里按 " in " 拆分（与 get.c 的 from 分支同口径）。
    {item_name, container_name} =
      if is_nil(container_name) and String.contains?(raw_name, " in ") do
        [liquid, container] = String.split(raw_name, " in ", parts: 2)
        {String.trim(liquid), String.trim(container)}
      else
        {raw_name, container_name}
      end

    character = conn.character

    case find_drink_target(character, item_name, container_name) do
      nil ->
        conn
        |> render(CommandView, "text", %{text: "你身上没有这样东西。\n"})
        |> prompt(CommandView, "prompt", %{})

      {instance, item, character} ->
        meta = item.meta || %{}

        # 逐物品自定义 do_drink（LPC `add_action("do_drink", "drink")` 的移植）
        case Kantele.World.ItemDrinks.drink(conn, instance, item, character) do
          {:done, conn} ->
            conn

          :fallback ->
            drink_fallback(conn, character, instance, item, meta)
        end
    end
  end

  defp drink_fallback(conn, character, instance, item, meta) do
    # LPC drink.c：only_do_effect 优先于液体判定
    cond do
      Map.get(meta, :only_do_effect) || Map.get(meta, "only_do_effect") ->
        drink_only_do_effect(conn, character, instance, item, meta)

      Liquid.state(item, instance) != nil ->
        drink_container(conn, character, instance, item)

      drinkable?(item) ->
        drink_effect(conn, character, instance, item)

      true ->
        conn
        |> render(CommandView, "text", %{text: "#{item.name} 可没法往嘴里灌。\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  # 直接在背包里找（无 container_name 时走此分支）
  defp find_drink_target(character, item_name, nil) do
    case find_instance(character.inventory, item_name) do
      nil -> nil
      instance -> {instance, Kantele.World.Item.fetch(instance.item_id), character}
    end
  end

  # container_name 存在时：先定位容器，再在容器内容里找物品，
  # 取出到背包后返回（让后续 drink 流程复用既有的 inventory 逻辑）
  defp find_drink_target(character, item_name, container_name) do
    room = Kantele.World.Room.snapshot(character.room_id)

    container_instance =
      Enum.find(character.inventory ++ Map.get(room, :items, []), fn inst ->
        item = Kantele.World.Item.fetch(inst.item_id)
        inst.id == container_name || item.callback_module.matches?(item, container_name)
      end)

    case container_instance do
      nil ->
        nil

      container ->
        contents = Container.contents(container)

        case Enum.find(contents, fn inst ->
               item = Kantele.World.Item.fetch(inst.item_id)
               inst.id == item_name || item.callback_module.matches?(item, item_name)
             end) do
          nil ->
            nil

          instance ->
            character = take_from_container(character, container, instance)
            {instance, Kantele.World.Item.fetch(instance.item_id), character}
        end
    end
  end

  defp find_instance(inventory, item_name) do
    Enum.find(inventory, fn instance ->
      item = Kantele.World.Item.fetch(instance.item_id)
      instance.id == item_name || item.callback_module.matches?(item, item_name)
    end)
  end

  # 从容器内容里移除一件实例，放入角色背包（容器可能在背包或房间地面）
  defp take_from_container(character, container_instance, instance) do
    case Enum.find(character.inventory, &(&1.id == container_instance.id)) do
      nil ->
        # 容器在房间地面：走 Room 进程取出，再放入背包
        case Kantele.World.Room.take_container_item(
               character.room_id,
               container_instance.id,
               instance.id
             ) do
          {:ok, taken} ->
            %{character | inventory: [taken | character.inventory]}

          _ ->
            # Room 进程不可达时，直接把实例塞进背包（兜底）
            %{character | inventory: [instance | character.inventory]}
        end

      _ ->
        # 容器在角色背包：本地更新容器内容，把取出的物品放进背包
        contents = Container.contents(container_instance)
        remaining = Enum.reject(contents, &(&1.id == instance.id))
        new_container = Container.place_contents(container_instance, remaining)

        character_inventory =
          Enum.map(character.inventory, fn inv ->
            if inv.id == container_instance.id, do: new_container, else: inv
          end)

        %{character | inventory: character_inventory ++ [instance]}
    end
  end

  defp drinkable?(item) do
    Verb.has_matching_verb?(item.verbs, :drink, %Verb.Context{location: "inventory/self"})
  end

  # ---- 只执行 do_effect 路径（LPC only_do_effect + can_drink） ----

  defp drink_only_do_effect(conn, character, instance, item, meta) do
    can_drink = Map.get(meta, :can_drink) || Map.get(meta, "can_drink")

    if can_drink not in [true, 1] do
      conn
      |> render(CommandView, "text", %{text: "#{item.name}怎么喝？\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      case Consumable.count(item, instance, :remaining) do
        count when is_integer(count) ->
          drink_counted(conn, character, instance, item, meta, count)

        _ ->
          drink_generic_effect(conn, character, item, meta)
      end
    end
  end

  # LPC d/wudang/obj/xiangcha.c::do_effect：补水 drink_supply、余量 -1，
  # 归零时销毁容器并改用「一饮而尽」文案；最后一口仍不挂醉度（见 moduledoc）。
  defp drink_counted(conn, character, instance, item, meta, count) do
    cond do
      count < 1 ->
        text_only(conn, "#{item.name}里的茶已经被喝得一滴也不剩了。\n")

      Map.get(character.meta.vitals || %{}, :water, 0) >=
          Kantele.Feature.Damage.max_water_capacity(character) ->
        text_only(conn, "你已经喝太多了，再也灌不下一滴水了。\n")

      true ->
        supply = Map.get(meta, :drink_supply) || 25
        remaining = count - 1
        character = add_water(character, supply)

        inventory =
          if remaining < 1 do
            drop_instance(character.inventory, instance)
          else
            replace_instance(
              character.inventory,
              Consumable.put_count(instance, :remaining, remaining)
            )
          end

        character = %{character | inventory: inventory}

        vision =
          if remaining < 1 do
            "$N端起雕花小杯，把剩下的香茶一饮而尽。\n一股香气直入心脾，$N觉得精神好多了。\n"
          else
            "$N端起杯香茶，有滋有味地品了几口。\n一股香气直入心脾，$N觉得精神好多了。\n"
          end

        conn =
          conn
          |> put_character(character)
          |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
          |> Helpers.render_to_player(String.replace(vision, "$N", "你"))
          |> prompt(CommandView, "prompt", %{})
          |> save()

        conn
    end
  end

  defp drink_generic_effect(conn, _character, item, meta) do
    effects = Map.get(meta, :effect) || Map.get(meta, "effect") || []

    case Effect.do_effect(effects, %{item: item}) do
      :ok ->
        conn
        |> render(CommandView, "text", %{text: "你仰头喝下#{item.name}，感觉一股药力涌入四肢百骸。\n"})
        |> prompt(CommandView, "prompt", %{})
        |> save()

      _ ->
        conn
        |> render(CommandView, "text", %{text: "#{item.name}怎么喝？\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  # ---- 容器液体（LPC cmds/std/drink.c） ----

  defp drink_container(conn, character, instance, item) do
    liquid = Liquid.state(item, instance)

    cond do
      fighting?(character) ->
        text_only(conn, "你边打架边喝东西也不怕呛着？\n")

      Liquid.empty?(liquid) ->
        text_only(conn, empty_text(item, liquid))

      true ->
        consume_liquid(conn, character, instance, item, liquid)
    end
  end

  # LPC: ob->name() + (liquid/name ? "里的…已经被喝得一滴也不剩了。" : "是空的。")
  defp empty_text(item, %{name: nil}), do: "#{item.name}是空的。\n"
  defp empty_text(item, %{name: name}), do: "#{item.name}里的#{name}已经被喝得一滴也不剩了。\n"

  defp consume_liquid(conn, character, instance, item, liquid) do
    remaining = liquid.remaining - 1
    instance = Liquid.put_state(instance, %{liquid | remaining: remaining})
    character = %{character | inventory: replace_instance(character.inventory, instance)}

    # LPC `me->add("water", 30)` —— 饥饿/口渴子系统（已建）：
    # 每喝一口回 30 点饮水度（water），封顶 max_water_capacity。
    character = add_water(character, 30)

    # LPC `ob->do_effect()` —— 每口液体都可能触发物品效果（如药酒回气血）：
    {conn, character} =
      case Effect.consume(
             character.meta.vitals || %{},
             character.meta.stats || %{},
             item.meta || %{}
           ) do
        {:ok, effect} ->
          new_meta =
            character.meta
            |> Map.put(:vitals, effect.vitals)
            |> Map.put(:stats, effect.stats)

          {conn,
           %{character | meta: %{character.meta | vitals: effect.vitals, stats: effect.stats}}}

        {:reject, _reason} ->
          {conn, character}
      end

    # LPC `message_vision("$N拿起" + ob->name() + "咕噜噜地喝了几口" + liquid/name + "。")`
    # `{npc}` 由 VisionView 按接收者渲染（自己→「你」，他人→行动者名）。
    vision = "{npc}拿起#{item.name}咕噜噜地喝了几口#{liquid.name || ""}。\n"

    conn =
      conn
      |> put_character(character)
      |> publish_message(
        "rooms:#{character.room_id}",
        vision,
        [type: "vision"],
        &publish_error/2
      )
      |> assign(:prompt, false)

    conn =
      if remaining <= 0 do
        conn
        |> render(CommandView, "text", %{
          text: "你已经将#{item.name}里的#{liquid.name || ""}喝得一滴也不剩了。\n"
        })
        |> prompt(CommandView, "prompt", %{})
      else
        # LPC 的 `switch` 在「喝空提前返回」之后，故最后一口不挂醉度（见 moduledoc）
        apply_drunk(conn, liquid)
      end

    save(conn)
  end

  # LPC: case "alcohol": apply_condition("drunk", query_condition("drunk") + drunk_apply)
  defp apply_drunk(conn, %{type: "alcohol"} = liquid) do
    apply = liquid.drunk_apply || 0

    if apply > 0 do
      current =
        case Conditions.query_condition(%{conditions: get_session(conn, "conditions")}, "drunk") do
          %{"duration" => d} when is_integer(d) -> d
          _ -> 0
        end

      ConditionEvent.grant(conn, "drunk", %{"duration" => current + apply})
    else
      conn
    end
  end

  defp apply_drunk(conn, _liquid), do: conn

  defp fighting?(character) do
    combat = character.meta.combat || %Kantele.Character.Combat{}
    Map.get(combat, :enemies, []) != []
  end

  defp replace_instance(inventory, instance) do
    Enum.map(inventory, fn inst ->
      if Map.get(inst, :id) == instance.id, do: instance, else: inst
    end)
  end

  # LPC `me->add("water", 30)`：饮水度 +amount，封顶 max_water_capacity（饥饿/口渴子系统已建）。
  # 旧存档 vitals 无 water 字段时按 0 兜底，不崩溃。
  defp add_water(character, amount) do
    vitals = character.meta.vitals
    max_water = Kantele.Feature.Damage.max_water_capacity(character)
    new_water = min((Map.get(vitals, :water, 0) || 0) + amount, max_water)
    %{character | meta: %{character.meta | vitals: %{vitals | water: new_water}}}
  end

  # ---- 药水（原有路径，未改动语义） ----

  defp drink_effect(conn, character, instance, item) do
    meta = item.meta || %{}
    vitals = character.meta.vitals || %{}
    stats = character.meta.stats || %{}

    case Effect.consume(vitals, stats, meta) do
      {:reject, reason} ->
        text_only(conn, "#{reason}\n")

      {:ok, effect} ->
        new_meta =
          character.meta |> Map.put(:vitals, effect.vitals) |> Map.put(:stats, effect.stats)

        character = %{
          character
          | inventory: drop_instance(character.inventory, instance),
            meta: new_meta
        }

        text =
          if effect.parts == [] do
            "你仰头喝下#{item.name}，顿觉神清气爽。\n"
          else
            "你仰头喝下#{item.name}，一股暖流涌遍全身，伤势顿时好转。（#{Enum.join(effect.parts,
            " ")}）\n"
          end

        conn
        |> put_character(character)
        |> render(CommandView, "text", %{text: text})
        |> prompt(CommandView, "prompt", %{})
        |> save()
    end
  end

  defp drop_instance(inventory, instance) do
    Enum.reject(inventory, &(&1.id == instance.id))
  end

  defp text_only(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp save(conn) do
    Records.save(conn.private.update_character || conn.character)
    conn
  end

  defp publish_error(conn, _error), do: conn
end
