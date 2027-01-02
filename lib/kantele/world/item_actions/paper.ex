defmodule Kantele.World.ItemActions.Paper do
  @moduledoc """
  画纸 `d/room/obj/paper.c` 的 `do_draw` / `do_clear`（`add_action` 私有动词）。

  LPC 语义（逐门复刻）：
  - `draw` 无参 → 「你想画什么？打算画(draw here)这里的风景么？\\n」
  - `arg != "here"` 且 `present(arg, environment(me))` 无目标 → 「这里没有你想要画的东西。\\n」
  - 已画过 → 「这张纸已经画了东西，如果想再画需要先抹去(clear)。\\n」
  - 房间广播「$N拿出一支笔，在纸上不知道画了些什么。」（排除行动者）
  - 按 `drawing` 技能分三档（<30 / <80 / >=80）写 `draw/type`、`draw/content`、
    `draw/info`，并置 `no_sell = 1`、`value = 1`；三支对应「风景」/「人物」/「物品」。
  - `clear <paper>`：未画过给「上面干干净净的什么也没有，不用再擦了。\\n」；
    否则房间广播「$N轻轻的将纸插抹干净。」并清除 draw/no_sell/value。

  ex 桥接：画的内容存在**物品实例** `meta["draw/type"|"draw/content"|"draw/info"]`，
  对应 LPC `set("draw/...")`，可供 autoload 还原（`query_autoload` 的
  `type|content|info` 拼接规则）。`conn.private[:paper_targets]` 可注入可画目标，
  生产路径从房间角色与地上物品读取。
  """
  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.Item
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @no_arg "你想画什么？打算画(draw here)这里的风景么？\n"
  @no_target "这里没有你想要画的东西。\n"
  @already_drawn "这张纸已经画了东西，如果想再画需要先抹去(clear)。\n"
  @start_vision "$N拿出一支笔，在纸上不知道画了些什么。\n"
  @low_skill "可是你的画画技巧实在是太差了，无从落笔，只好胡乱涂抹一阵。\n"
  @scribble "上面乱七八糟的看不出画的是什么。\n"
  @unknown "unknow"
  @clear_what "你要擦干净什么东西？\n"
  @clear_empty "上面干干净净的什么也没有，不用再擦了。\n"
  @clear_vision "$N轻轻的将纸插抹干净。\n"

  @impl true
  def run(conn, %{
        handler: handler,
        trailing: arg,
        room_id: room_id,
        item: item,
        instance: instance
      }) do
    case handler do
      "do_draw" -> do_draw(conn, room_id, String.trim(arg || ""), item, instance)
      "do_clear" -> do_clear(conn, room_id, String.trim(arg || ""), item, instance)
      _ -> :not_handled
    end
  end

  def run(conn, _params), do: conn

  defp do_draw(conn, _room_id, "", _item, _instance), do: fail(conn, @no_arg)

  defp do_draw(conn, room_id, arg, _item, instance) do
    character = current(conn)
    lvl = Stats.skill(character.meta.stats || Stats.new(), "drawing")

    # LPC 门顺序：无参 → present(arg, environment(me)) → query("draw")
    target =
      if arg == "here" do
        :here
      else
        case find_target(conn, arg, character) do
          nil -> nil
          found -> found
        end
      end

    cond do
      is_nil(target) ->
        fail(conn, @no_target)

      drawn?(instance) ->
        fail(conn, @already_drawn)

      target == :here ->
        conn = Helpers.broadcast_vision(conn, room_id, @start_vision, exclude_actor: true)
        {text, content, info} = landscape_copy(lvl, room_name(room_id), room_id)

        conn
        |> Helpers.render_to_player("你拿出一支笔，仔细的临摹这里的风景。\n" <> text)
        |> save_drawing(instance, "风景", content, info)

      true ->
        conn = Helpers.broadcast_vision(conn, room_id, @start_vision, exclude_actor: true)
        {text, type, content, info} = target_copy(lvl, target, character)

        conn
        |> Helpers.render_to_player(text)
        |> save_drawing(instance, type, content, info)
    end
  end

  defp do_clear(conn, room_id, arg, item, instance) do
    cond do
      arg == "" or not Item.matches?(item, arg) ->
        fail(conn, @clear_what)

      not drawn?(instance) ->
        fail(conn, @clear_empty)

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, @clear_vision)
        |> update_instance(instance, fn meta ->
          Enum.reduce(
            ["draw/type", "draw/content", "draw/info", "no_sell", "value"],
            meta,
            &Map.delete(&2, &1)
          )
        end)
    end
  end

  defp landscape_copy(lvl, room_name, room_id) do
    cond do
      lvl < 30 ->
        {@low_skill, @scribble, @unknown}

      lvl < 80 ->
        {"虽然你的画画技巧不怎么样，但是好在学过一点，勉强画得。\n", "上面画的虽然有些凌乱，但是还能看得出是#{room_name}的风景。\n", room_id}

      true ->
        {"你随意挥洒，风景登时飘然跃在纸上。\n", "上面画的是#{room_name}的风景，极为传神，宛若亲临。\n", room_id}
    end
  end

  defp target_copy(lvl, target, me) do
    name = target_name(target)
    id = target_id(target)

    character? =
      not is_struct(target, Kalevala.World.Item.Instance) and
        Map.has_key?(target, :meta) and
        is_map(Map.get(target, :meta))

    intro =
      cond do
        not character? ->
          "你拿出一支笔，仔细的临摹#{name}。\n"

        id == me.id ->
          "你拿出一支笔，仔细的按照记忆中的样子描绘自己。\n"

        true ->
          "你拿出一支笔，仔细的临摹#{name}。\n"
      end

    {skill_text, content, info} =
      cond do
        lvl < 30 ->
          {@low_skill, @scribble, @unknown}

        lvl < 80 ->
          {"虽然你的画画技巧不怎么样，但是好在学过一点，勉强画得。\n", "上面画的虽然有些凌乱，但是还能看得出是#{name}，有点神似。\n", id}

        character? ->
          {"你随意挥洒，#{name}登时飘然跃在纸上。\n", "摊看纸来，原来上面画的是#{name}，果然传神之至，庶几破纸而出。\n", id}

        true ->
          {"你随意挥洒，#{me.name}登时飘然跃在纸上。\n", "上面画的是#{name}，逼真之极。\n", id}
      end

    type = if character?, do: "人物", else: "物品"
    {intro <> skill_text, type, content, info}
  end

  defp save_drawing(conn, instance, type, content, info) do
    update_instance(conn, instance, fn meta ->
      meta
      |> Map.put("draw/type", type)
      |> Map.put("draw/content", content)
      |> Map.put("draw/info", info)
      |> Map.put("no_sell", 1)
      |> Map.put("value", 1)
    end)
  end

  defp drawn?(instance) do
    meta = Map.get(instance, :meta) || %{}
    Enum.any?(Map.keys(meta), fn key -> is_binary(key) and String.starts_with?(key, "draw/") end)
  end

  defp update_instance(conn, instance, fun) do
    instance_id = Map.get(instance, :id)
    character = current(conn)
    inventory = List.wrap(character.inventory)

    if Enum.any?(inventory, &(&1.id == instance_id)) do
      inventory =
        Enum.map(inventory, fn inst ->
          if inst.id == instance_id,
            do: %{inst | meta: fun.(Map.get(inst, :meta) || %{})},
            else: inst
        end)

      updated = %{character | inventory: inventory}
      Records.save(updated)
      put_character(conn, updated)
    else
      case Map.get(conn, :character) do
        %{room_id: room_id} when is_binary(room_id) ->
          Room.update_item(room_id, instance_id, fn inst ->
            %{inst | meta: fun.(Map.get(inst, :meta) || %{})}
          end)

          conn

        _ ->
          conn
      end
    end
  end

  defp find_target(conn, arg, _me) do
    targets =
      case Map.get(conn.private, :paper_targets) do
        list when is_list(list) -> list
        _ -> Room.characters_for_conn(conn) ++ room_item_instances(conn)
      end

    Enum.find(targets, fn target ->
      target_name(target) == arg or target_id(target) == arg
    end)
  end

  defp room_item_instances(conn) do
    case Map.get(conn, :character) do
      %{room_id: room_id} when is_binary(room_id) -> Room.item_instances_by_id(room_id)
      _ -> []
    end
  end

  defp target_name(%Kalevala.World.Item.Instance{} = inst),
    do: Map.get(Item.instance_item(inst), :name)

  defp target_name(target), do: Map.get(target, :name) || Map.get(target, "name")

  defp target_id(%Kalevala.World.Item.Instance{} = inst), do: inst.item_id
  defp target_id(target), do: Map.get(target, :id) || Map.get(target, "id")

  defp room_name(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        case Map.get(:sys.get_state(pid), :data) do
          %{name: name} when is_binary(name) and name != "" -> name
          _ -> room_id
        end

      _ ->
        room_id
    end
  end

  defp fail(conn, text), do: Helpers.render_to_player(conn, text)

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
