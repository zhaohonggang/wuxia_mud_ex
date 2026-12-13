defmodule Kantele.World.ItemActions.Apply do
  @moduledoc """
  LPC `apply` 的两条物品侧路径（#1850）。

  1. 全局 `cmds/std/apply.c`：`can_be_applied` 为真时调用 `do_apply(me)`。
     当前唯一 LPC 实例是 `d/beijing/obj/yao1.c`（膏药），文案存在物品
     `meta.apply_text`，本模块用通用 `do_apply` handler 渲染并销毁实例。
  2. 物品私有 `add_action("do_apply", "apply")`：烟雾弹 / 麝香粉。二者没有
     `can_be_applied`，LPC 由 `init()` 抢在全局命令前处理，故 UCL 里登记为
     `actions = [{ verb = "apply", handler = "do_apply_yanwu" | "do_apply_shexiang" }]`。
     两条路径的实现逐条对齐 LPC：忙乱拒绝、按 score 差判定是否被人识破、
     成功则房间广播 + 设置 `no_follow` / `success_flee` 后调用 `GO_CMD->do_flee()`
     并销毁道具。

  ## RNG / 测试 seam

  `conn.private[:apply_rand]` 可注入 `fn n -> 0..n-1 end`，对应 LPC `random(n)`。
  `conn.private[:apply_enemies]` 可注入敌人列表（每项带 `:score` / `:name`），
  避免依赖房间进程；生产路径从 `meta.combat.enemies` 取引用后到房间快照解析。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.Records
  alias Kantele.World.Item
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @him "\e[1;35m"
  @nor "\e[0m"

  @yanwu %{
    block_text:
      "\n$N掏出烟雾弹就往地上扔，然而$n大喝一声道：“也不看看{rank}行走江湖有多少年，你居然还敢玩这种把戏？”\n" <>
        "说罢只见$n一脚将$N扔在地上的烟雾弹踢到一旁。\n",
    room_text: "\n地面突然腾出一股桃红色的烟雾，大家什么也看不见，陷入混乱之中。\n",
    success_flee: "你借着混乱成功的逃走了。\n",
    score_cap: 300_000,
    score_threshold: 100_000
  }

  @shexiang %{
    block_text:
      "\n$N掏出麝香粉就往空中一洒，然而$n大喝一声道：“也不看看{rank}行走江湖有多少年，你居然还敢玩这种把戏？”\n" <>
        "说罢只见$n伸手一挥，将$N的香粉全部震开。\n",
    room_text: "\n忽然一阵异香传来，真是沁人心肺，舒泰无比，众人一时间只想睡觉。\n",
    success_flee: "你借着众人迷乱成功的逃走了。\n",
    score_cap: 500_000,
    score_threshold: 200_000
  }

  @impl true
  def run(conn, %{handler: handler, item: item, instance: instance} = params) do
    case handler do
      "do_apply_yanwu" -> private_apply(conn, params, item, instance, @yanwu)
      "do_apply_shexiang" -> private_apply(conn, params, item, instance, @shexiang)
      "do_apply" -> apply_can_be_applied(conn, item, instance)
      _ -> :not_handled
    end
  end

  # LPC `do_apply(string arg)`：`if (!arg || !id(arg)) notify_fail("你要用什么？\n")`。
  defp private_apply(conn, %{trailing: trailing}, item, instance, config) do
    if is_binary(trailing) and trailing != "" and Item.matches?(item, trailing) do
      apply_wimpy(conn, %{}, instance, config)
    else
      RoomHelpers.render_to_player(conn, "你要用什么？\n")
    end
  end

  # LPC `cmds/std/apply.c`: query("can_be_applied") -> ob->do_apply(me)。
  # 文案由 UCL 的 meta.apply_text 提供，避免把单个物品硬编码进命令层。
  defp apply_can_be_applied(conn, item, instance) do
    meta = Map.get(item, :meta) || %{}
    text = Map.get(meta, :apply_text) || Map.get(meta, "apply_text")

    if is_binary(text) and text != "" do
      conn
      |> RoomHelpers.render_to_player(text)
      |> destruct(instance)
    else
      :not_handled
    end
  end

  # LPC clone/misc/{yanwu,shexiang}.c::apply_for_wimpy/1
  defp apply_wimpy(conn, _params, instance, config) do
    character = current(conn)
    combat = character.meta.combat || %Combat{}

    if Combat.busy?(combat) do
      RoomHelpers.render_to_player(conn, "你现在正在忙着呢。\n")
    else
      case blocking_enemy(conn, character, config) do
        {:blocked, enemy} ->
          text =
            config.block_text
            |> String.replace("{rank}", NpcHelpers.self(enemy))
            |> String.replace("$n", name_of(enemy))

          conn
          |> broadcast(text)
          |> destruct(instance)

        nil ->
          conn
          |> put_temp("no_follow", true)
          |> broadcast(@him <> config.room_text <> @nor)
          |> put_temp("success_flee", config.success_flee)
          |> Conn.event("room/flee", %{
            success_flee: config.success_flee,
            no_follow: true
          })
          |> destruct(instance)
      end
    end
  end

  # LPC:
  #   sc = obs[i]->query("score") - me->query("score");
  #   if (sc < 0) continue;
  #   if (sc > cap) sc = cap;
  #   if (sc / 4 + random(sc) > threshold) <识破并销毁>;
  defp blocking_enemy(conn, character, config) do
    Enum.find_value(living_enemies(conn), fn enemy ->
      sc = score_of(enemy) - score_of(character)

      if sc >= 0 do
        sc = min(sc, config.score_cap)
        roll = lpc_random(conn, sc)

        if div(sc, 4) + roll > config.score_threshold do
          {:blocked, enemy}
        else
          nil
        end
      end
    end)
  end

  defp living_enemies(conn) do
    enemies =
      case Map.get(conn.private || %{}, :apply_enemies) do
        list when is_list(list) ->
          list

        _ ->
          refs =
            get_in(current(conn), [Access.key(:meta), Access.key(:combat), Access.key(:enemies)]) ||
              []

          Enum.map(refs, fn ref ->
            resolve_enemy(conn, ref) || ref
          end)
      end

    Enum.filter(enemies, &living?/1)
  end

  defp resolve_enemy(conn, ref) do
    id = Map.get(ref, :id) || Map.get(ref, "id")
    pid = Map.get(ref, :pid) || Map.get(ref, "pid")
    name = name_of(ref)

    Enum.find(room_characters(conn), fn character ->
      (is_binary(id) and Map.get(character, :id) == id) or
        (is_binary(name) and name_of(character) == name) or
        (not is_nil(pid) and Map.get(character, :pid) == pid)
    end)
  end

  defp room_characters(conn) do
    private = conn.private || %{}

    room =
      Map.get(private, :apply_room) || Map.get(private, :item_use_room) || Map.get(private, :room)

    case room do
      %{private: %{characters: characters}} when is_list(characters) -> characters
      %{characters: characters} when is_list(characters) -> characters
      _ -> []
    end
  end

  defp score_of(map) when is_map(map) do
    meta = Map.get(map, :meta) || Map.get(map, "meta") || %{}
    stats = Map.get(meta, :stats) || Map.get(meta, "stats") || %{}
    attributes = Map.get(map, :attributes) || Map.get(map, "attributes") || %{}

    Map.get(map, :score) || Map.get(map, "score") || Map.get(stats, :score) ||
      Map.get(stats, "score") || Map.get(meta, :score) || Map.get(meta, "score") ||
      Map.get(attributes, "score") || Map.get(attributes, :score) || 0
  end

  defp score_of(_), do: 0

  defp living?(enemy) when is_map(enemy) do
    meta = Map.get(enemy, :meta) || Map.get(enemy, "meta") || %{}
    vitals = Map.get(meta, :vitals) || Map.get(meta, "vitals") || %{}
    qi = Map.get(vitals, :qi) || Map.get(vitals, "qi")
    is_nil(qi) or (is_integer(qi) and qi > 0)
  end

  defp living?(_), do: false

  # LPC random(n) 返回 0..n-1；n 为 0 时 random(0) 得 0。
  defp lpc_random(conn, n) do
    injected = get_in(conn, [Access.key(:private), Access.key(:apply_rand)])

    cond do
      is_function(injected, 1) -> injected.(n)
      is_integer(n) and n > 0 -> :rand.uniform(n) - 1
      true -> 0
    end
  end

  defp broadcast(conn, text) do
    case get_in(conn, [Access.key(:character), Access.key(:room_id)]) do
      room_id when is_binary(room_id) -> RoomHelpers.broadcast_vision(conn, room_id, text)
      _ -> conn
    end
  end

  defp put_temp(conn, key, value) do
    character = current(conn)
    meta = character.meta || %{}
    temp = Map.get(meta, :temp) || %{}
    updated = %{character | meta: Map.put(meta, :temp, Map.put(temp, key, value))}
    put_character(conn, updated)
  end

  # LPC destruct(this_object())：优先销毁玩家背包里的实例；地上物品则同步移除
  # 房间快照/房间进程中的实例。
  defp destruct(conn, instance) do
    instance_id = Map.get(instance, :id)
    character = current(conn)
    inventory = List.wrap(character.inventory)

    if Enum.any?(inventory, &(&1.id == instance_id)) do
      updated = %{character | inventory: Enum.reject(inventory, &(&1.id == instance_id))}
      Records.save(updated)
      put_character(conn, updated)
    else
      destruct_room_instance(conn, instance_id)
    end
  end

  defp destruct_room_instance(conn, instance_id) do
    private = conn.private || %{}

    room =
      Map.get(private, :apply_room) || Map.get(private, :item_use_room) || Map.get(private, :room)

    case room do
      %{item_instances: list} when is_list(list) ->
        put_injected_room(conn, %{room | item_instances: reject_instance(list, instance_id)})

      %{private: %{item_instances: list}} when is_list(list) ->
        put_injected_room(
          conn,
          put_in(room, [:private, :item_instances], reject_instance(list, instance_id))
        )

      _ ->
        case get_in(conn, [Access.key(:character), Access.key(:room_id)]) do
          room_id when is_binary(room_id) ->
            Room.remove_item(room_id, instance_id)
            conn

          _ ->
            conn
        end
    end
  end

  defp reject_instance(list, instance_id), do: Enum.reject(list, &(&1.id == instance_id))

  defp put_injected_room(conn, room) do
    private = conn.private || %{}
    %{conn | private: Map.put(private, :apply_room, room)}
  end

  # put_character/2 只写 private.update_character；后续步骤必须读「当前」角色，
  # 否则连续 set_temp / destruct 会在 conn.character 的旧快照上互相覆盖。
  defp current(%{private: %{update_character: character}} = _conn) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp name_of(map) when is_map(map), do: Map.get(map, :name) || Map.get(map, "name") || ""
  defp name_of(_), do: ""
end
