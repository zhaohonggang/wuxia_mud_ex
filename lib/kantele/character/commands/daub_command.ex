defmodule Kantele.Character.DaubCommand do
  @moduledoc """
  涂毒命令：`daub <毒药> on <武器/防具/hand>`

  对应 LPC cmds/std/daub.c。
  向武器、防具或手上涂毒，需要毒药具备 can_daub 属性。
  包含技能判定（force + poison vs poison level），混毒逻辑，自毒检测。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.Records
  alias Kalevala.Verb
  alias Kantele.World.Items
  alias Kantele.Poison

  def run(conn, %{"poison" => poison_name, "target" => target_name}) do
    character = conn.character

    if poison_name == "" or target_name == "" do
      conn
      |> render(CommandView, "text", %{text: "指令格式：daub <毒药> on <武器/防具/hand>\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      case find_poison_item(character, poison_name) do
        {:ok, poison_item, poison_instance} ->
          case find_daub_target(character, target_name) do
            {:ok, target_type, target_item, target_instance} ->
              daub_target(
                conn,
                character,
                poison_item,
                poison_instance,
                target_type,
                target_item,
                target_instance
              )

            {:error, reason} ->
              conn
              |> render(CommandView, "text", %{text: reason <> "\n"})
              |> prompt(CommandView, "prompt", %{})
          end

        {:error, reason} ->
          conn
          |> render(CommandView, "text", %{text: reason <> "\n"})
          |> prompt(CommandView, "prompt", %{})
      end
    end
  end

  def run(conn, %{}) do
    conn
    |> render(CommandView, "text", %{text: "指令格式：daub <毒药> on <武器/防具/hand>\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp find_poison_item(character, name) do
    Enum.find(character.inventory, fn instance ->
      item = Kantele.World.Item.fetch(instance.item_id)
      item.callback_module.matches?(item, name)
    end)
    |> case do
      nil ->
        {:error, "你身上没有这样毒药。"}

      instance ->
        item = Kantele.World.Item.fetch(instance.item_id)
        attrs = item.meta || %{}

        if attrs["can_daub"] == true && attrs["poison_type"] do
          {:ok, item, instance}
        else
          {:error, "这不是可用于涂毒的药物。"}
        end
    end
  end

  defp find_daub_target(character, name) do
    name_lower = String.downcase(name)

    # 先检查 hand
    if name_lower in ["hand", "手"] do
      {:ok, :hand, nil, nil}
    else
      # 在背包中查找装备
      Enum.find(character.inventory, fn instance ->
        item = Kantele.World.Item.fetch(instance.item_id)
        item.callback_module.matches?(item, name)
      end)
      |> case do
        nil ->
          {:error, "你身上没有这样武器或防具。"}

        instance ->
          item = Kantele.World.Item.fetch(instance.item_id)
          attrs = item.meta || %{}
          type = Kalevala.Meta.get(attrs, "type")

          cond do
            type in ["weapon", "sword", "blade", "axe", "hammer", "staff"] ->
              {:ok, :weapon, item, instance}

            type in ["armor", "cloth", "surcoat", "boots"] ->
              {:ok, :armor, item, instance}

            true ->
              {:error, "这不是可涂毒的武器或防具。"}
          end
      end
    end
  end

  defp daub_target(conn, character, poison_item, poison_instance, :hand, _item, _instance) do
    # 涂毒手部 - 检查技能
    if can_apply_poison_to_hand?(character, poison_item) do
      apply_poison_to_hand(conn, character, poison_item, poison_instance)
    else
      conn
      |> render(CommandView, "text", %{text: "你的毒技不够纯熟，无法涂毒手部。\n"})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defp daub_target(
         conn,
         character,
         poison_item,
         poison_instance,
         :weapon,
         weapon_item,
         weapon_instance
       ) do
    if can_apply_poison_to_weapon?(character, poison_item, weapon_item) do
      apply_poison_to_equipment(
        conn,
        character,
        poison_item,
        poison_instance,
        weapon_item,
        weapon_instance,
        :weapon
      )
    else
      conn
      |> render(CommandView, "text", %{text: "你的毒技不够纯熟，无法给武器涂毒。\n"})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defp daub_target(
         conn,
         character,
         poison_item,
         poison_instance,
         :armor,
         armor_item,
         armor_instance
       ) do
    if can_apply_poison_to_armor?(character, poison_item, armor_item) do
      apply_poison_to_equipment(
        conn,
        character,
        poison_item,
        poison_instance,
        armor_item,
        armor_instance,
        :armor
      )
    else
      conn
      |> render(CommandView, "text", %{text: "你的毒技不够纯熟，无法给防具涂毒。\n"})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defp can_apply_poison_to_hand?(character, poison_item) do
    force_skill = character.meta.stats.skills["force"] || 0
    poison_skill = character.meta.stats.skills["poison"] || 0
    poison_level = Kalevala.Meta.get(poison_item.meta, "poison_level") || 100

    # 需要 force + poison >= poison_level
    force_skill + poison_skill >= poison_level
  end

  defp can_apply_poison_to_weapon?(character, poison_item, weapon_item) do
    force_skill = character.meta.stats.skills["force"] || 0
    poison_skill = character.meta.stats.skills["poison"] || 0
    poison_level = Kalevala.Meta.get(poison_item.meta, "poison_level") || 100

    force_skill + poison_skill >= div(poison_level, 2)
  end

  defp can_apply_poison_to_armor?(character, poison_item, armor_item) do
    force_skill = character.meta.stats.skills["force"] || 0
    poison_skill = character.meta.stats.skills["poison"] || 0
    poison_level = Kalevala.Meta.get(poison_item.meta, "poison_level") || 100

    force_skill + poison_skill >= div(poison_level, 3)
  end

  defp apply_poison_to_hand(conn, character, poison_item, poison_instance) do
    # 检查手上是否已有毒
    existing_daub = character.meta.temp["daub/hand"]

    merged =
      if existing_daub do
        # 混毒
        new_poison = %{
          "level" => Kalevala.Meta.get(poison_item.meta, "poison_level") || 100,
          "duration" => Kalevala.Meta.get(poison_item.meta, "poison_duration") || 300,
          "remain" => Kalevala.Meta.get(poison_item.meta, "poison_remain") || 10,
          "id" => poison_item.id,
          "name" => poison_item.name,
          "who_id" => Map.get(character, :id),
          "type" => Kalevala.Meta.get(poison_item.meta, "poison_type")
        }

        existing = character.meta.temp["daub/hand"]
        Kantele.Poison.mixed_poison(existing, new_poison)
      else
        %{
          "level" => Kalevala.Meta.get(poison_item.meta, "poison_level") || 100,
          "duration" => Kalevala.Meta.get(poison_item.meta, "poison_duration") || 300,
          "remain" => Kalevala.Meta.get(poison_item.meta, "poison_remain") || 10,
          "id" => poison_item.id,
          "name" => poison_item.name,
          "who_id" => Map.get(character, :id),
          "type" => Kalevala.Meta.get(poison_item.meta, "poison_type")
        }
      end

    # 自毒检测
    if check_self_poison(character, merged) do
      conn
      |> render(CommandView, "text", %{text: "你一不小心弄到自己手上了！\n"})
      |> event("poison/apply", %{target: "self", poison: merged})
      |> prompt(CommandView, "prompt", %{})
    else
      new_temp = Map.put(character.meta.temp, "daub/hand", merged)
      new_meta = Map.put(character.meta, :temp, new_temp)
      new_character = %{character | meta: new_meta}
      new_conn = put_character(conn, new_character)

      new_conn
      |> render(CommandView, "text", %{text: "你把#{poison_item.name}抹在了手上。\n"})
      |> prompt(CommandView, "prompt", %{})
      |> save()
    end
  end

  defp apply_poison_to_equipment(
         conn,
         character,
         poison_item,
         poison_instance,
         equip_item,
         equip_instance,
         equip_type
       ) do
    instance_meta = equip_instance.meta || %{}

    merged =
      if instance_meta["daub"] do
        # 混毒
        new_poison = %{
          "level" => Kalevala.Meta.get(poison_item.meta, "poison_level") || 100,
          "duration" => Kalevala.Meta.get(poison_item.meta, "poison_duration") || 300,
          "remain" => Kalevala.Meta.get(poison_item.meta, "poison_remain") || 10,
          "id" => poison_item.id,
          "name" => poison_item.name,
          "who_id" => Map.get(character, :id),
          "type" => Kalevala.Meta.get(poison_item.meta, "poison_type")
        }

        existing = instance_meta["daub"]
        Kantele.Poison.mixed_poison(existing, new_poison)
      else
        %{
          "level" => Kalevala.Meta.get(poison_item.meta, "poison_level") || 100,
          "duration" => Kalevala.Meta.get(poison_item.meta, "poison_duration") || 300,
          "remain" => Kalevala.Meta.get(poison_item.meta, "poison_remain") || 10,
          "id" => poison_item.id,
          "name" => poison_item.name,
          "who_id" => Map.get(character, :id),
          "type" => Kalevala.Meta.get(poison_item.meta, "poison_type")
        }
      end

    # 更新装备实例的 meta
    new_instance_meta = Map.put(instance_meta, "daub", merged)
    new_equip_instance = %{equip_instance | meta: new_instance_meta}

    # 更新背包
    new_inventory =
      Enum.map(character.inventory, fn inst ->
        if inst.id == equip_instance.id, do: new_equip_instance, else: inst
      end)

    # 移除毒药
    new_inventory = Enum.reject(new_inventory, &(&1.id == poison_instance.id))

    new_character = %{character | inventory: new_inventory}
    new_conn = put_character(conn, new_character)

    new_conn
    |> render(CommandView, "text", %{text: "你把#{poison_item.name}抹在了#{equip_item.name}上。\n"})
    |> prompt(CommandView, "prompt", %{})
    |> save()
  end

  @doc """
  LPC `daub.c::check_poison/3`：检查物品/尸体上的毒是否会中毒。

  参数：
  - conn: 触发者的 conn
  - character: 触发者角色
  - poison_map: daub 毒药 map（含 level/duration/remain/id/name/who_id/type）
  - source_name: 毒源名称（用于抵抗文案）
  - iknow: 是否明确知道此物带毒（wear 已装备涂毒为 true；get/drop 默认 false）

  返回：`{:skipped, conn}` | `{:resisted, conn}` | `{:poisoned, conn}`

  LPC 语义：
    if (!name || !p || !type) return;
    if (p["id"] == me->query("id")) return;  // 自己制的毒不中自己（ex 用 who_id）
    lvl = me->query_skill("force") + me->query("poison", 1) / 2;
    if (lvl < 100 || lvl < p["level"]) { 中毒；affect_by；delete_temp daub }
    else { 抵抗文案；按 level > 120 和 iknow 分支 }
  """
  def check_poison(conn, character, poison_map, source_name, iknow \\ false) do
    cond do
      not is_map(poison_map) ->
        {:skipped, conn}

      not is_binary(poison_map["id"]) or not is_integer(poison_map["level"]) ->
        {:skipped, conn}

      # 自豁免：毒是自己涂的（who_id 记录涂毒者 id）
      poison_map["who_id"] == Map.get(character, :id) ->
        {:skipped, conn}

      true ->
        force_skill = Map.get(character.meta.stats.skills, "force", 0) || 0
        poison_skill = Map.get(character.meta.stats.skills, "poison", 0) || 0
        lvl = force_skill + div(poison_skill, 2)
        poison_level = poison_map["level"]
        poison_type = poison_map["type"] || "poison"

        cond do
          lvl < 100 or lvl < poison_level ->
            # ---- 中毒分支（LPC：affect_by + delete_temp daub + 文案）----
            conn =
              conn
              |> render_poisoned_vision(character)
              |> render_poisoned_tell(character)
              |> ConditionEvent.apply_poison_condition(poison_type, poison_map)

            {:poisoned, conn}

          true ->
            # ---- 抵抗分支（LPC：眉头微皱 + 级别/iknow 文案）----
            conn =
              conn
              |> render_resisted_vision(character)
              |> render_resisted_tell(character, poison_map, iknow, source_name)

            {:resisted, conn}
        end
    end
  end

  # ---- 私有渲染辅助：LPC daub.c check_poison 文案 ----

  defp render_poisoned_vision(conn, character) do
    name = Map.get(character, :name) || "某人"

    conn
    |> publish_message(
      "rooms:#{character.room_id}",
      "忽然#{name}眉头紧缩，神情痛苦，看来是遇到麻烦了。\n",
      [type: "vision"],
      &publish_error/2
    )
  end

  defp render_poisoned_tell(conn, character) do
    conn
    |> render(CommandView, "text", %{text: "忽然你觉得有点不对劲，不好，可能是中毒了。\n"})
  end

  defp render_resisted_vision(conn, character) do
    name = Map.get(character, :name) || "某人"

    conn
    |> publish_message(
      "rooms:#{character.room_id}",
      "#{name}眉头微微一皱，随即舒展开来。\n",
      [type: "vision"],
      &publish_error/2
    )
  end

  defp render_resisted_tell(conn, character, poison_map, iknow, source_name) do
    poison_level = poison_map["level"]
    poison_name = poison_map["name"] || "毒"

    text =
      cond do
        poison_level > 120 ->
          if iknow do
            "你发现这#{poison_name}毒性甚是猛烈，幸好内功高深，抵挡得住。\n"
          else
            "你发现这#{source_name}上的#{poison_name}毒性甚是猛烈，亏得你内功高深，才幸免无事。\n"
          end

        not iknow and poison_map["who_id"] != Map.get(character, :id) ->
          "你发现这#{poison_name}上面带毒。\n"

        true ->
          ""
      end

    if text != "" do
      conn
      |> render(CommandView, "text", %{text: text})
    else
      conn
    end
  end

  defp publish_error(conn, _error), do: conn

  defp check_self_poison(character, poison) do
    # 自毒概率：基于 poison skill
    poison_skill = character.meta.stats.skills["poison"] || 0
    chance = div(100, max(div(poison_skill, 10), 1))
    :rand.uniform(100) <= chance
  end

  defp save(conn) do
    Records.save(conn.private.update_character || conn.character)
    conn
  end
end
