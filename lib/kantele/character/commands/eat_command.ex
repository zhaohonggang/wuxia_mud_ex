defmodule Kantele.Character.EatCommand do
  @moduledoc """
  进食命令：`eat <物品>`

  消耗背包中的可食物品（verbs 含 eat）。效果来自 Item.Meta：

  - `food` 饱食度供给（本期仅文案展示；饥饿扣减属 O4）
  - `medicine` 药效 map `%{qi: n, jing: n, neili: n, stats: %{str: n, ...}}`
      - qi/jing/neili 立即回复（钳到各自上限）
      - stats 为四维永久提升，每维受软上限约束（数值待调）；
        声明的四维全部已达上限时拒绝消耗（"重复吃到上限被拒"）
  - `poison` 毒药效果（按 Kantele.Poison 结算）

  ## 丹药类（`meta.effect.kind == "pill"`，对应 LPC `do_effect(object me)`）

  LPC 丹药/药品在 `do_effect` 里除了回血，还带冷却、满状态拒服、房间广播、
  `start_busy`、叠层消耗等编排逻辑。这部分走 `eat_pill/5`：

  - 冷却：`meta.effect.cooldown` + `meta.effect.cooldown_key`，命中则拒服
  - 满状态拒服：`meta.effect.full_vital` 已达上限则拒服
  - 回血：委托 `Effect.consume/3`（读 `meta.medicine`，单一权威）
  - 房间广播：`message_vision("$N吃下...", me)` → 他人看 `$N`，自己看「你」

  对应 LPC 吃丹药/食物（inherit F_FOOD / 丹药类 improve 属性），简化为一次吃完。
  """

  use Kalevala.Character.Command

  alias Kalevala.Verb
  alias Kantele.Character.CommandView
  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.Conditions
  alias Kantele.Character.NeiliLimit
  alias Kantele.Character.Records
  alias Kantele.Item.Effect
  alias Kantele.Item.Effect.Gift
  alias Kantele.Item.Effect.Naobaijin
  alias Kantele.Item.Effect.Pill
  alias Kantele.Item.Effect.WuduPoison
  alias Kantele.Character.Precepts
  alias Kantele.World.Items
  alias Kantele.World.Container
  alias Kantele.World.Item.Consumable
  alias Kantele.World.RoomActions.Helpers

  # 单 clause：item_name 必填，container_name 可选（历史直接调用只给 item_name）
  def run(conn, params) do
    raw_name = Map.get(params, "item_name") || ""
    container_name = Map.get(params, "container_name")

    # LPC eat.c 支持 `eat <食物> in <容器>`：路由 text 贪婪吃下整串，
    # 这里按 " in " 拆分（与 get.c / drink.c 的 from/in 分支同口径）。
    {item_name, container_name} =
      if is_nil(container_name) and String.contains?(raw_name, " in ") do
        [food, container] = String.split(raw_name, " in ", parts: 2)
        {String.trim(food), String.trim(container)}
      else
        {raw_name, container_name}
      end

    character = conn.character

    case find_eat_target(character, item_name, container_name) do
      nil ->
        conn
        |> render(CommandView, "text", %{text: "你身上没有这样东西。\n"})
        |> prompt(CommandView, "prompt", %{})

      {instance, item, character} ->
        # 逐物品自定义 do_effect（LPC `only_do_effect = 1` 的 do_effect(object me)）
        case Kantele.World.ItemEats.eat(conn, instance, item, character) do
          {:done, conn} ->
            conn

          :fallback ->
            if edible?(item) do
              eat(conn, character, instance, item)
            else
              conn
              |> render(CommandView, "text", %{text: "#{item.name} 可不能这么往嘴里塞。\n"})
              |> prompt(CommandView, "prompt", %{})
            end
        end
    end
  end

  # 直接在背包里找（无 container_name 时走此分支）
  defp find_eat_target(character, item_name, nil) do
    case find_instance(character.inventory, item_name) do
      nil -> nil
      instance -> {instance, Kantele.World.Item.fetch(instance.item_id), character}
    end
  end

  # container_name 存在时：先定位容器，再在容器内容里找物品，
  # 取出到背包后返回（让后续 eat 流程复用既有的 inventory 逻辑）
  defp find_eat_target(character, item_name, container_name) do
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
            # 取出容器内物品放入背包，复用后续 eat 的 inventory 消费逻辑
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

  defp edible?(item) do
    # LPC eat.c：`if (ob->query("only_do_effect")) return ob->do_effect(me);`
    # —— only_do_effect 物品不经过 verbs 判定。EX 以 `meta.effect.kind` 承载
    # （gift/perwan/kardan/youthdan，见 Kantele.Item.Effect.Gift）。
    Verb.has_matching_verb?(item.verbs, :eat, %Verb.Context{location: "inventory/self"}) or
      Gift.gift_effect?(item.meta || %{}) or
      truthy?(Map.get(item.meta || %{}, :only_do_effect)) or
      is_integer(Consumable.definition(item, :food_remaining))
  end

  # LPC `!ob->query("food_remaining")`：只有显式整数余量才参与判定。
  defp food_exhausted?(item, instance) do
    case Consumable.count(item, instance, :food_remaining) do
      count when is_integer(count) -> count < 1
      _ -> false
    end
  end

  defp fighting?(character) do
    combat = character.meta.combat || %Kantele.Character.Combat{}
    Map.get(combat, :enemies, []) != []
  end

  defp eat(conn, character, instance, item) do
    meta = item.meta || %{}

    cond do
      # LPC meat.h only_do_effect：生肉不能直接吃，需烤熟（broil/kao）。
      Map.get(meta, :raw_meat) || Map.get(meta, "raw_meat") ->
        conn
        |> render(CommandView, "text", %{text: "这块…还是生的，烤熟了再吃吧。\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC only_do_effect 天赋仙丹（clone/fam/gift/*.c do_effect）
      Gift.gift_effect?(meta) ->
        eat_gift(conn, character, instance, item, meta)

      # LPC d/huanggong/obj/yuchanda.c::do_effect：max_neili < limit 时 +1，
      # 然后 message_vision + destruct。only_do_effect 物品，单次消耗。
      yuchanda?(meta) ->
        eat_yuchanda(conn, character, instance, item, meta)

      # #65 LPC d/wudu/obj/{chuanxin,duanchang,fugu,jinsheduye,wuxing}.c::do_effect
      WuduPoison.lethal?(meta) ->
        WuduPoison.eat(conn, character, instance, item, meta)

      # #65 LPC d/wudu/obj/jiedudan.c::do_effect（解蟾毒/砂毒）
      WuduPoison.antidote?(meta) ->
        WuduPoison.eat(conn, character, instance, item, meta)

      # LPC only_do_effect：只执行 do_effect，不消耗食物（如丹药、礼物等）
      Map.get(meta, :only_do_effect) || Map.get(meta, "only_do_effect") ->
        eat_only_do_effect(conn, character, instance, item, meta)

      # LPC eat.c：`if (!ob->query("food_remaining")) return notify_fail(...)`，
      # 且此门在 is_fighting / plant / 饱食上限之前。
      food_exhausted?(item, instance) ->
        conn
        |> render(CommandView, "text", %{text: "#{item.name}已经没什么好吃的了。\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC eat.c：`write("你边打架边吃东西也不怕弄坏了胃！\n")`
      fighting?(character) ->
        conn
        |> render(CommandView, "text", %{text: "你边打架边吃东西也不怕弄坏了胃！\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC plant 材质：直接嚼了几口吞下肚，物品销毁，不影响饱食度
      Map.get(meta, :material) == "plant" || Map.get(meta, "material") == "plant" ->
        conn
        |> put_character(%{character | inventory: drop_instance(character.inventory, instance)})
        |> Helpers.broadcast_vision(
          character.room_id,
          "$N把#{item.name}塞进嘴里，嚼了几口吞下肚。\n",
          exclude_actor: true
        )
        |> render(CommandView, "text", %{text: "你把#{item.name}塞进嘴里，嚼了几口吞下肚。\n"})
        |> prompt(CommandView, "prompt", %{})
        |> save()

      naobaijin?(meta) ->
        eat_naobaijin(conn, character, instance, item)

      pill?(meta) ->
        eat_pill(conn, character, instance, item, meta)

      true ->
        eat_food(conn, character, instance, item, meta)
    end
  end

  # --- 天赋仙丹（LPC clone/fam/gift/*.c::do_effect）---------------------------

  defp eat_gift(conn, character, instance, item, _meta) do
    case Gift.apply(character, item) do
      {:reject, text} ->
        conn
        |> render(CommandView, "text", %{text: text})
        |> prompt(CommandView, "prompt", %{})

      {:ok, character, %{vision: vision, self_text: self_text}} ->
        character = %{character | inventory: drop_instance(character.inventory, instance)}

        conn
        |> put_character(character)
        |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
        |> render_actor_vision(vision)
        |> render_self_text(self_text)
        |> prompt(CommandView, "prompt", %{})
        |> save()
    end
  end

  defp pill?(meta) do
    case Map.get(meta, :effect) do
      %{kind: "pill"} -> true
      _ -> false
    end
  end

  defp naobaijin?(meta) do
    case Map.get(meta, :effect) do
      %{kind: "naobaijin"} -> true
      _ -> false
    end
  end

  defp yuchanda?(meta) do
    case Map.get(meta, :effect) do
      %{kind: "yuchanda"} -> true
      _ -> false
    end
  end

  # --- 脑白金（LPC clone/fam/max/naobaijin.c::do_effect） -------------------

  defp eat_naobaijin(conn, character, instance, item) do
    {character, vision} = Naobaijin.apply(character, item)

    character = %{character | inventory: drop_instance(character.inventory, instance)}

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
    |> render_actor_vision(vision)
    |> prompt(CommandView, "prompt", %{})
    |> save()
  end

  # --- 雪参玉蟾丹（LPC d/huanggong/obj/yuchanda.c::do_effect） ---------------

  defp eat_yuchanda(conn, character, instance, _item, _meta) do
    stats = character.meta.stats || %{}
    vitals = character.meta.vitals || %{}

    max_neili = Map.get(vitals, :max_neili, 0) || 0
    limit = NeiliLimit.current(stats, character)

    new_vitals =
      if max_neili < limit do
        %{vitals | max_neili: max_neili + 1}
      else
        vitals
      end

    character = %{
      character
      | meta: %{character.meta | vitals: new_vitals},
        inventory: drop_instance(character.inventory, instance)
    }

    vision = "$N吃下一颗雪参玉蟾丹，只觉全身气血一畅，内力增加了！\n"

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
    |> render_actor_vision(vision)
    |> prompt(CommandView, "prompt", %{})
    |> save()
  end

  # --- 只执行 do_effect 路径（LPC only_do_effect） ---------------------------

  defp eat_only_do_effect(conn, character, instance, item, meta) do
    case Consumable.count(item, instance, :mi_count) do
      count when is_integer(count) ->
        eat_mi(conn, character, instance, item, count)

      _ ->
        eat_generic_effect(conn, character, instance, item, meta)
    end
  end

  # LPC d/gumu/obj/fengmi.c::do_effect：玉蜂蜜补 food/water 50、解玉蜂毒，
  # 每次减 mi_count；已空或 food/water 双满时只给 LPC 原文提示。
  defp eat_mi(conn, character, instance, item, count) do
    vitals = character.meta.vitals || %{}
    food = Map.get(vitals, :food, 0) || 0
    water = Map.get(vitals, :water, 0) || 0

    cond do
      count < 1 ->
        text_only(conn, "罐子里的玉蜂蜜已经被喝得一滴不剩了。\n")

      water >= Kantele.Feature.Damage.max_water_capacity(character) and
          food >= Kantele.Feature.Damage.max_food_capacity(character) ->
        text_only(conn, "你已经吃太饱了，再也塞不下任何东西了。\n")

      true ->
        poisonous? =
          Conditions.query_condition(%{conditions: get_session(conn, "conditions")}, "yufengdu") !=
            nil

        vitals = %{
          vitals
          | food: min(food + 50, Kantele.Feature.Damage.max_food_capacity(character)),
            water: min(water + 50, Kantele.Feature.Damage.max_water_capacity(character))
        }

        character = %{
          character
          | meta: %{character.meta | vitals: vitals},
            inventory:
              replace_instance(
                character.inventory,
                Consumable.put_count(instance, :mi_count, count - 1)
              )
        }

        conn = put_character(conn, character)
        conn = if poisonous?, do: ConditionEvent.clear_named(conn, "yufengdu"), else: conn
        vision = "$N拿起罐子，咕嘟咕嘟咽下几口玉蜂蜜。\n"

        conn =
          conn
          |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
          |> render_actor_vision(vision)

        conn =
          if poisonous?,
            do: render_self_text(conn, "你只觉体内残存的玉蜂毒慢慢消退，气脉随之一畅。\n"),
            else: conn

        conn |> prompt(CommandView, "prompt", %{}) |> save()
    end
  end

  defp eat_generic_effect(conn, character, _instance, item, meta) do
    effects = Map.get(meta, :effect) || Map.get(meta, "effect") || []

    case Effect.do_effect(effects, %{character: character, item: item}) do
      :ok ->
        conn
        |> render(CommandView, "text", %{text: "你服下#{item.name}，感觉一股药力涌入四肢百骸。\n"})
        |> prompt(CommandView, "prompt", %{})
        |> save()

      _ ->
        conn
        |> render(CommandView, "text", %{text: "#{item.name} 怎么吃？\n"})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  # --- 丹药路径（LPC do_effect） -------------------------------------------

  defp eat_pill(conn, character, instance, item, _meta) do
    case Pill.plan(character, item) do
      {:reject, _reason, text} ->
        conn
        |> render(CommandView, "text", %{text: text})
        |> prompt(CommandView, "prompt", %{})

      {:ok, plan} ->
        vitals = character.meta.vitals || %{}
        stats = character.meta.stats || %{}

        case Effect.consume(vitals, stats, plan.heal_meta) do
          {:reject, reason} ->
            conn
            |> render(CommandView, "text", %{text: reason})
            |> prompt(CommandView, "prompt", %{})

          {:ok, effect} ->
            new_meta =
              character.meta
              |> Map.put(:vitals, effect.vitals)
              |> Map.put(:stats, effect.stats)
              |> Pill.apply_cooldown(plan)

            combat = Pill.apply_busy(character.meta.combat, plan)

            character =
              character
              |> Map.put(:meta, Map.put(new_meta, :combat, combat))
              |> Map.put(:inventory, drop_instance(character.inventory, instance))

            conn
            |> put_character(character)
            |> Helpers.broadcast_vision(character.room_id, plan.vision_text || "",
              exclude_actor: true
            )
            |> render_actor_vision(plan.vision_text)
            |> render_self_text(plan.self_text)
            |> prompt(CommandView, "prompt", %{})
            |> save()
        end
    end
  end

  # 行动者自己看到 "$N"/"{npc}" → "你"（LPC message_vision 对本人归一为「你」）
  defp render_actor_vision(conn, nil), do: conn

  defp render_actor_vision(conn, vision_text) when is_binary(vision_text) do
    Helpers.render_to_player(
      conn,
      vision_text |> String.replace("$N", "你") |> String.replace("{npc}", "你")
    )
  end

  # tell_object(me, "你...") — 仅对本人展示，无房间广播
  defp render_self_text(conn, nil), do: conn

  defp render_self_text(conn, text) when is_binary(text) do
    Helpers.render_to_player(conn, text)
  end

  # --- 食物 / 药效路径（既有） ----------------------------------------------

  defp eat_food(conn, character, instance, item, meta) do
    food_value = Map.get(meta, :food, 0)
    vitals0 = character.meta.vitals || %{}
    current_food = Map.get(vitals0, :food, 0) || 0
    food_remaining = Consumable.count(item, instance, :food_remaining)

    cond do
      # LPC eat.c：food_remaining 已用完则拒服
      is_integer(food_remaining) and food_remaining < 1 ->
        conn
        |> render(CommandView, "text", %{text: "#{item.name}已经没什么好吃的了。\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC eat.c：food 已达上限则拒服，不能再塞
      is_integer(food_value) and food_value > 0 and
          current_food >= Kantele.Feature.Damage.max_food_capacity(character) ->
        conn
        |> render(CommandView, "text", %{text: "你已经吃太饱了，再也塞不下任何东西了。\n"})
        |> prompt(CommandView, "prompt", %{})

      true ->
        vitals = vitals0
        stats = character.meta.stats || %{}

        case Effect.consume(vitals, stats, meta) do
          {:reject, reason} ->
            conn
            |> render(CommandView, "text", %{text: "#{reason}\n"})
            |> prompt(CommandView, "prompt", %{})

          {:ok, effect} ->
            new_meta =
              character.meta
              |> Map.put(:vitals, effect.vitals)
              |> Map.put(:stats, effect.stats)

            # LPC eat.c：food_remaining stackable —— 每吃一口减 1，用完则销毁，否则保留
            character =
              if is_integer(food_remaining) and food_remaining > 0 do
                new_remaining = food_remaining - 1

                if new_remaining < 1 do
                  # LPC `finish_eat()`：部分食物吃尽后原地变为另一物品
                  # （如 d/zhongzhou/npc/obj/jitui.c 炸鸡腿 → 啃得精光的鸡腿骨头）。
                  case Map.get(meta, :finish_eat_to) || Map.get(meta, "finish_eat_to") do
                    nil ->
                      # 吃完，销毁实例
                      %{
                        character
                        | inventory: drop_instance(character.inventory, instance),
                          meta: new_meta
                      }

                    finish_to ->
                      # 保留实例 id，只换定义与实例 meta（LPC 是同一 object 改属性）。
                      transformed = %{instance | item_id: finish_to, meta: %{}}

                      %{
                        character
                        | inventory: replace_instance(character.inventory, transformed),
                          meta: new_meta
                      }
                  end
                else
                  # 还有剩余，更新实例 meta 并保留
                  updated_instance =
                    Consumable.put_count(instance, :food_remaining, new_remaining)

                  %{
                    character
                    | inventory: replace_instance(character.inventory, updated_instance),
                      meta: new_meta
                  }
                end
              else
                # 无 food_remaining，按原逻辑销毁实例
                %{
                  character
                  | inventory: drop_instance(character.inventory, instance),
                    meta: new_meta
                }
              end

            # 戒律：食肉破荤戒（item.meta.is_meat）→ 增 guilty（落盘由下方 save 统一处理）
            character =
              if Precepts.meat_item?(item),
                do: Precepts.violate(character, :eat_meat),
                else: character

            # LPC eat.c：最后一口 "$N将剩下的X吃得干干净净。"；
            # 其余 "$N拿出X咬了几口。"（prefix 为 "从<容器>中" 时由 find_eat_target 归一）。
            {text, vision} =
              cond do
                is_integer(food_remaining) and food_remaining > 0 and food_remaining - 1 < 1 ->
                  {
                    narrator_finish(item),
                    "$N将剩下的#{item.name}吃得干干净净。\n"
                  }

                is_integer(food_remaining) and food_remaining > 1 ->
                  {
                    "你拿出#{item.name}咬了几口。\n",
                    "$N拿出#{item.name}咬了几口。\n"
                  }

                true ->
                  {narrator(item, effect), nil}
              end

            conn =
              conn
              |> put_character(character)
              |> maybe_bite_vision(character.room_id, vision)

            conn
            |> render(CommandView, "text", %{text: text})
            |> prompt(CommandView, "prompt", %{})
            |> save()
        end
    end
  end

  # 食物/药效文案：药效（medicine）→ "服下...热气"；纯食物 → "吃下...肚子舒服"
  defp narrator(item, %{medicine?: true} = effect) do
    case effect.parts do
      [] -> "你吃下#{item.name}，一股暖意融入四肢百骸。\n"
      parts -> "你服下#{item.name}，只觉一股热气涌向四肢百骸。（#{Enum.join(parts, " ")}）\n"
    end
  end

  defp narrator(item, %{parts: parts}) do
    if parts == [] do
      "你吃下#{item.name}，觉得肚子舒服多了。\n"
    else
      "你吃下#{item.name}，一股暖流散入四肢百骸。（#{Enum.join(parts, " ")}）\n"
    end
  end

  # LPC eat.c：food_remaining 用完后 "$N将剩下的...吃得干干净净。"
  defp narrator_finish(item), do: "你将#{item.name}吃得干干净净。\n"

  defp maybe_bite_vision(conn, _room_id, nil), do: conn

  defp maybe_bite_vision(conn, room_id, vision) do
    Helpers.broadcast_vision(conn, room_id, vision, exclude_actor: true)
  end

  defp drop_instance(inventory, instance) do
    Enum.reject(inventory, &(&1.id == instance.id))
  end

  defp replace_instance(inventory, instance) do
    Enum.map(inventory, fn inst ->
      if Map.get(inst, :id) == instance.id, do: instance, else: inst
    end)
  end

  defp truthy?(value), do: value not in [nil, false]

  defp text_only(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp save(conn) do
    Records.save(conn.private.update_character || conn.character)
    conn
  end
end
