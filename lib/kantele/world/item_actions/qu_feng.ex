defmodule Kantele.World.ItemActions.QuFeng do
  @moduledoc """
  古墓蜂浆瓶 `d/gumu/obj/ping.c` 的 `do_qufeng`（`add_action("do_qufeng","qufeng")`）——
  战斗中驱玉蜂伤敌。

  LPC 门序逐条对齐（`d/gumu/obj/ping.c:34-102`）：

  1. `environment(me)->query("no_fight")` → "这里禁止战斗。\\n"
  2. `!arg` → "你想驱蜂攻击谁？\\n"
  3. `this_object()->query("jian") < 1` → "小瓶里的玉蜂蜜已经给用光了。\\n"
  4. `!present(arg, environment(me))` → "这里没有这个人。\\n"
  5. `!obj->is_character() || obj->is_corpse()` → "看清楚一点，那并不是活物。\\n"
  6. `me->is_busy()` → "你现在正忙，没有时间驱蜂。\\n"
  7. `obj == me` → "玉蜂不能攻击你。\\n"
  8. `!me->is_fighting(obj)` → "驱蜂只能在战斗中对对手使用。\\n"
  9. `query_skill("qufeng") <= 0` → "你不会驱蜂之术，不能驱使玉蜂为你攻击敌人！\\n"
  10. `myexp = max(30, 30 * objexp / myexp)`；`jing < myexp` → "你的精不足以驱动玉蜂伤敌！\\n"
  11. `myforce + 15 <= obforce` → "对手的内功太深厚了，驱蜂术对他不起作用！\\n"
  12. 扣 `jian` 1；`steps = clamp((mylev - objlev) / 10, 2, 6)`；房间广播开场文案；
      `me->start_busy(3)`；
      - `random(mylev) < objlev * 2 / 3` → 对手避开（房间广播）
      - 否则 → `tell_object(obj, ...)` + `obj->receive_damage("jing", steps*5, me)` +
        `obj->receive_damage("qi", steps*6, me)` + `if(!obj->is_busy()) obj->start_busy(3)` +
        `me->start_busy(1)`
  13. 无论命中与否，最后 `me->receive_damage("jing", myexp)`。

  ## ex 桥接

  - `jian` 余量按实例持久化（`Consumable` 的 `:jian` 键，定义初值 5）。
  - 对手伤害经 `trap/effect` 事件下发到目标角色进程，复用 `{:text, ...}`、
    `{:damage, ...}`、`{:start_busy_if_idle, 3}` 副作用，与陷阱/问候同一条链路。
  - `conn.private[:qufeng_rand]` / `[:qufeng_targets]` 可注入随机源与房间角色表，
    便于单测；生产走房间进程快照 `Room.characters_for_conn/1`。
  """
  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Feature.Damage
  alias Kantele.World.Item.Consumable
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @no_fight "这里禁止战斗。\n"
  @no_arg "你想驱蜂攻击谁？\n"
  @empty "小瓶里的玉蜂蜜已经给用光了。\n"
  @no_target "这里没有这个人。\n"
  @not_living "看清楚一点，那并不是活物。\n"
  @busy "你现在正忙，没有时间驱蜂。\n"
  @self "玉蜂不能攻击你。\n"
  @not_fighting "驱蜂只能在战斗中对对手使用。\n"
  @no_skill "你不会驱蜂之术，不能驱使玉蜂为你攻击敌人！\n"
  @low_jing "你的精不足以驱动玉蜂伤敌！\n"
  @strong_force "对手的内功太深厚了，驱蜂术对他不起作用！\n"
  @cast "$N拔开玉瓶塞，手捂玉瓶潜运内力，使得瓶中的香气远远飘了开去，\n突然嗡嗡之声大作，不知道从哪里飞来一大群玉蜂，向$n围了过去。\n"
  @dodge "但$n撮唇一啸，玉蜂似乎听懂了号令，远远避了开去。\n"
  @hit_text "你周围刹那间尽是玉蜂围绕，一只只玉蜂悍不畏死地向你\n蜇了过来，你只觉得背心微微一痛，已被玉蜂蜇中！\n"

  @impl true
  def run(conn, %{verb: "qufeng", trailing: arg, room_id: room_id, item: item, instance: instance}) do
    arg = String.trim(arg || "")
    character = current(conn)
    combat = character.meta.combat || %Combat{}
    stats = character.meta.stats || Stats.new()
    vitals = character.meta.vitals || Vitals.new()
    jian = Consumable.count(item, instance, :jian) || 5
    target = find_target(conn, arg, character)

    cond do
      Room.flag?(room_id, "no_fight") ->
        fail(conn, @no_fight)

      arg == "" ->
        fail(conn, @no_arg)

      jian < 1 ->
        fail(conn, @empty)

      is_nil(target) ->
        fail(conn, @no_target)

      not living_target?(target) ->
        fail(conn, @not_living)

      Combat.busy?(combat) ->
        fail(conn, @busy)

      target_id(target) == character.id ->
        fail(conn, @self)

      not Combat.enemy?(combat, target_id(target)) ->
        fail(conn, @not_fighting)

      Stats.skill(stats, "qufeng") <= 0 ->
        fail(conn, @no_skill)

      true ->
        resolve(conn, character, stats, vitals, combat, item, instance, jian, room_id, target)
    end
  end

  def run(conn, _params), do: conn

  defp resolve(conn, character, stats, vitals, combat, _item, instance, jian, room_id, target) do
    mylev = Stats.skill(stats, "qufeng")
    objlev = skill_level(target, "qufeng")
    myforce = Stats.skill(stats, "force")
    obforce = skill_level(target, "force")
    myexp = max(30, div(30 * (combat_exp(target) || 0), max(combat_exp(character) || 0, 1)))

    cond do
      (vitals.jing || 0) < myexp ->
        fail(conn, @low_jing)

      myforce + 15 <= obforce ->
        fail(conn, @strong_force)

      true ->
        conn = consume_jian(conn, instance, jian - 1)
        # consume_jian 更新了 private.update_character 里的背包，后续必须重读，
        # 否则末尾 put_character 会用旧角色把 jian 扣减覆盖掉。
        character = current(conn)
        steps = max(2, min(6, div(mylev - objlev, 10)))
        roll = rand_fn(conn)

        # `message_vision(msg, me, obj)`：行动者看「你 / 对手名」，其余人看「行动者名 / 对手名」。
        # 引擎 broadcast_vision 只替换 `$N`，故行动者一份用 render_to_player 预替换，
        # 房间其余人一份用 exclude_actor: true 广播（不重复发给行动者）。
        conn = Helpers.broadcast_vision(conn, room_id, @cast, exclude_actor: true)

        conn =
          Helpers.render_to_player(
            conn,
            @cast
            |> String.replace("$N", "你")
            |> String.replace("$n", name_of(target) || "对手")
          )

        combat2 = Combat.start_busy(combat, 3)
        character = %{character | meta: %{character.meta | combat: combat2}}

        hit? = roll.(max(mylev, 1)) - 1 >= div(objlev * 2, 3)

        conn =
          if hit? do
            Helpers.broadcast_vision(
              conn,
              room_id,
              String.replace(@dodge, "$n", name_of(target) || "对手")
            )
          else
            send_target_effects(target, [
              {:text, @hit_text},
              {:damage, :jing, steps * 5},
              {:damage, :qi, steps * 6},
              {:start_busy_if_idle, 3}
            ])

            conn
          end

        combat3 = if hit?, do: Combat.start_busy(combat2, 1), else: combat2
        character = %{character | meta: %{character.meta | combat: combat3}}
        {:ok, character} = Damage.receive_damage(character, :jing, myexp)
        put_character(conn, character)
    end
  end

  defp fail(conn, text), do: Helpers.render_to_player(conn, text)

  defp consume_jian(conn, instance, new_count) do
    instance_id = Map.get(instance, :id)
    character = current(conn)

    if Enum.any?(List.wrap(character.inventory), &(&1.id == instance_id)) do
      inventory =
        Enum.map(character.inventory, fn inst ->
          if inst.id == instance_id, do: Consumable.put_count(inst, :jian, new_count), else: inst
        end)

      updated = %{character | inventory: inventory}
      Records.save(updated)
      put_character(conn, updated)
    else
      case Map.get(conn, :character) do
        %{room_id: room_id} when is_binary(room_id) ->
          Room.update_item(room_id, instance_id, &Consumable.put_count(&1, :jian, new_count))
          conn

        _ ->
          conn
      end
    end
  end

  defp send_target_effects(target, effects) do
    case Map.get(target, :pid) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "trap/effect", data: %{effects: effects}})

      _ ->
        :ok
    end
  end

  defp find_target(conn, arg, _character) do
    targets =
      case get_in(conn, [Access.key(:private), Access.key(:qufeng_targets)]) do
        list when is_list(list) -> list
        _ -> Room.characters_for_conn(conn)
      end

    Enum.find(targets, fn target ->
      name_of(target) == arg or
        arg in Enum.map(aliases_of(target), &to_string/1) or
        target_id(target) == arg
    end)
  end

  defp living_target?(target) do
    vitals = get_in(target, [Access.key(:meta), Access.key(:vitals)]) || %{}
    qi = Map.get(vitals, :qi)
    is_nil(qi) or (is_integer(qi) and qi > 0)
  end

  defp target_id(target), do: Map.get(target, :id) || Map.get(target, "id")

  defp name_of(target), do: Map.get(target, :name) || Map.get(target, "name")

  defp aliases_of(target) do
    meta = Map.get(target, :meta) || Map.get(target, "meta") || %{}
    Map.get(meta, :aliases) || Map.get(target, :aliases) || []
  end

  defp skill_level(target, skill) do
    stats = get_in(target, [Access.key(:meta), Access.key(:stats)]) || %{}

    case Map.get(stats, :skills) || Map.get(stats, "skills") || %{} do
      skills when is_map(skills) -> Map.get(skills, skill) || 0
      _ -> 0
    end
  end

  defp combat_exp(target) do
    stats = get_in(target, [Access.key(:meta), Access.key(:stats)]) || %{}
    Map.get(stats, :combat_exp) || 0
  end

  defp rand_fn(conn) do
    case get_in(conn, [Access.key(:private), Access.key(:qufeng_rand)]) do
      fun when is_function(fun, 1) ->
        fun

      _ ->
        fn n -> :rand.uniform(max(n, 1)) end
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
