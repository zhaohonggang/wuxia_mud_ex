defmodule Kantele.World.RoomActions.Taohua.Formation do
  @moduledoc """
  桃花岛奇门阵法共用核心（`d/taohua/obj/xiang.c::do_array` / `remove_effect` 与
  `d/taohua/obj/bagua.c::do_break`）。

  LPC 用房间上的 6 个动态字段模拟阵法：

      org_desc / org_exits / org_cost  —— 布阵前的房间描述、出口、消耗
      th_buzhen / th_zhen_owner / th_pozhen —— 阵法标记、布阵者 id、布阵时奇门五行等级

  ex 对应落点：

      Room.put_state_by_id(room_id, key, value)  —— 保存上述字段
      Room.update_data(room_id, &%{&1 | description: desc}) —— 改写房间长描述
      Room.clear_exits/1 + Room.set_exit/3       —— 改写出口
      Room.tell_room/2                           —— LPC `tell_object(env, ...)`

  `remove_effect` 延时 `div(skill, 2)` 秒（LPC `call_out("remove_effect", skill / 2, env)`），
  由 `:timer.apply_after/4` 驱动，不依赖房间进程重连。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.Presence
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @dirs_base ~w(east south west north)
  @dirs_diag ~w(northwest northeast southeast southwest)
  @dirs_full ~w(in out up down)

  @purple_on "\n却见此处景况非常诡异，紫色雾气弥漫于空中，透出森森鬼气。\n\n"
  @purple_off "\n突然间紫雾朝周围散去，四面景致猛然一变。\n\n"

  @state_keys ~w(org_desc org_exits org_cost th_buzhen th_zhen_owner th_pozhen)

  @doc "按 LPC `do_array` 的三档技能返回被改写的出口方向。"
  def array_exits(skill) when is_integer(skill) and skill < 150, do: @dirs_base
  def array_exits(skill) when is_integer(skill) and skill < 180, do: @dirs_base ++ @dirs_diag
  def array_exits(skill) when is_integer(skill), do: @dirs_base ++ @dirs_diag ++ @dirs_full
  def array_exits(_), do: []

  @doc """
  布阵门控（严格按 `d/taohua/obj/xiang.c::do_array` 判定顺序）。

  `snapshot` 取 `Room.snapshot/1` 的结果；`count` 为布阵箱实例余量。
  """
  def array_guard(character, snapshot, skill, count) do
    vitals = character.meta.vitals || Vitals.new()
    combat = character.meta.combat || %Combat{}
    temp = Map.get(character.meta, :temp) || %{}
    attrs = Map.get(snapshot, :attrs) || %{}
    sz = Map.get(snapshot, :data) || %{}

    cond do
      busy?(combat, temp) ->
        {:error, "你现在正忙着呢。\n"}

      skill < 1 ->
        {:error, "你把布阵箱翻来覆去摆弄了半天，却不知如何下手。\n"}

      is_integer(count) and count < 1 ->
        {:error, "布阵箱中的对象已经用完了。\n"}

      skill < 120 ->
        {:error, "你对奇门五行的研究不够，尚且无法布阵。\n"}

      not is_map(snapshot) or map_size(snapshot) == 0 ->
        {:error, "这里无法布阵。\n"}

      wiz_level(character) < 3 and
          Enum.any?(~w(no_fight sleep_room skybook no_sleep_room), &Map.get(attrs, &1)) ->
        {:error, "这里不是你嚣张的地方。\n"}

      wiz_level(character) < 3 and !Map.get(attrs, "outdoors") ->
        {:error, "室内空间过于狭小，难以布阵。\n"}

      Map.get(sz, :th_buzhen) == 1 or
          Room.get_state_by_id(Map.get(snapshot, :id, ""), "th_buzhen") == 1 ->
        {:error, "这里已经布有奇门阵法。\n"}

      (vitals.max_jingli || 0) < 800 ->
        {:error, "你的精力修为不足，难以布阵。\n"}

      (vitals.jingli || 0) < 500 ->
        {:error, "你目前的精力不足，难以布阵。\n"}

      (vitals.jing || 0) < 300 ->
        {:error, "你目前的精气不足，难以布阵。\n"}

      true ->
        :ok
    end
  end

  @doc """
  破阵门控（严格按 `d/taohua/obj/bagua.c::do_break` 判定顺序）。

  返回 `:ok` / `{:error, msg}` / `:owner_gone`（布阵者不在该房，直接清阵）。
  """
  def break_guard(character, snapshot, skill, owner_id, owner_here? \\ nil) do
    vitals = character.meta.vitals || Vitals.new()
    combat = character.meta.combat || %Combat{}
    temp = Map.get(character.meta, :temp) || %{}

    buzhen? =
      get_in(snapshot, [:data, :th_buzhen]) == 1 or
        Room.get_state_by_id(Map.get(snapshot, :id, ""), "th_buzhen") == 1

    pozhen = pozhen_level(snapshot)

    owner_ok? =
      is_binary(owner_id) and owner_id != "" and
        (owner_id == character.id or
           if is_boolean(owner_here?) do
             owner_here?
           else
             online_owner_here?(owner_id, Map.get(snapshot, :id, ""))
           end)

    cond do
      busy?(combat, temp) ->
        {:error, "你现在正忙着呢。\n"}

      skill < 1 ->
        {:error, "你把铁八卦翻来覆去摆弄了半天，却不知如何下手。\n"}

      skill < 80 ->
        {:error, "你对奇门五行的研究不够，尚且无法破阵。\n"}

      not buzhen? ->
        {:error, "这里并没有被布下奇门阵法。\n"}

      not owner_ok? ->
        :owner_gone

      owner_id != character.id ->
        cond do
          (vitals.max_jingli || 0) < 500 ->
            {:error, "你的精力修为不足，难以破阵。\n"}

          (vitals.jingli || 0) < 300 ->
            {:error, "你目前的精力不足，难以破阵。\n"}

          (vitals.jing || 0) < 200 ->
            {:error, "你目前的精气不足，难以破阵。\n"}

          skill < div(pozhen * 3, 4) ->
            {:weak_break, "阵"}

          true ->
            :ok
        end

      true ->
        :ok
    end
  end

  @doc "布阵生效：保存原房间状态、改写长描述与出口、排延时恢复。"
  def apply_array(room_id, snapshot, character, skill) do
    data = Map.get(snapshot, :data) || %{}
    exits = get_in(snapshot, [:attrs, "exits"]) || %{}

    Room.put_state_by_id(room_id, "org_desc", Map.get(data, :description))
    Room.put_state_by_id(room_id, "org_exits", Enum.to_list(exits))
    Room.put_state_by_id(room_id, "org_cost", Map.get(data, :cost))
    Room.put_state_by_id(room_id, "th_buzhen", 1)
    Room.put_state_by_id(room_id, "th_zhen_owner", character.id)
    Room.put_state_by_id(room_id, "th_pozhen", skill)

    Room.update_data(room_id, fn d ->
      Map.put(d, :description, (Map.get(d, :description) || "") <> @purple_on)
    end)

    Room.clear_exits(room_id)
    Enum.each(array_exits(skill), fn dir -> Room.set_exit(room_id, dir, room_id) end)

    :timer.apply_after(div(skill, 2) * 1_000, __MODULE__, :remove_effect, [room_id])
    :ok
  end

  @doc "`remove_effect(env)`：恢复原描述/出口/消耗并广播紫雾散去。"
  def remove_effect(room_id) when is_binary(room_id) do
    if Room.get_state_by_id(room_id, "th_buzhen") == 1 do
      org_desc = Room.get_state_by_id(room_id, "org_desc")
      org_exits = Room.get_state_by_id(room_id, "org_exits") || []
      org_cost = Room.get_state_by_id(room_id, "org_cost")

      Room.update_data(room_id, fn d ->
        d |> Map.put(:description, org_desc) |> Map.put(:cost, org_cost)
      end)

      Room.clear_exits(room_id)
      Enum.each(org_exits, fn {dir, target} -> Room.set_exit(room_id, dir, target) end)
      Enum.each(@state_keys, &Room.delete_state_by_id(room_id, &1))
      Room.tell_room(%Room{id: room_id}, @purple_off)
    end

    :ok
  end

  def remove_effect(_), do: :ok

  @doc "布阵等级（仅由房间 state 或运行期 data 读，避免 API 耦合）。"
  def pozhen_level(snapshot) do
    room_id = Map.get(snapshot, :id, "")

    case Room.get_state_by_id(room_id, "th_pozhen") do
      n when is_integer(n) -> n
      _ -> get_in(snapshot, [:data, :th_pozhen]) || 0
    end
  end

  @doc "清阵并向房内广播紫雾散去（布阵者离线时的兜底分支）。"
  def clear_with_notice(room_id), do: remove_effect(room_id)

  @doc "LPC `find_player(id) && environment(owner) == env`。"
  def online_owner_here?(owner_id, room_id) when is_binary(owner_id) and is_binary(room_id) do
    try do
      Enum.any?(Presence.characters(), fn c ->
        c.id == owner_id and c.room_id == room_id
      end)
    rescue
      _ -> false
    end
  end

  def online_owner_here?(_, _), do: false

  @doc "检查玩家是否处于忙碌/练功/封出口状态。"
  def busy?(combat, temp) do
    Combat.busy?(combat) or
      flag_set?(temp, "pending/exercising") or
      flag_set?(temp, "exit_blocked")
  end

  defp flag_set?(temp, key) when is_map(temp) do
    Map.get(temp, key) not in [nil, 0, false] or
      Map.get(temp, String.to_atom(key)) not in [nil, 0, false]
  end

  defp flag_set?(_, _), do: false

  @doc "广播 vision（供两个物品动作复用）。"
  def broadcast(conn, room_id, template), do: Helpers.broadcast_vision(conn, room_id, template)

  defp wiz_level(character) do
    case Map.get(character, :attributes) do
      %{wiz_level: n} when is_integer(n) -> n
      _ -> Map.get(character.meta || %{}, :wiz_level, 0)
    end
  end

  def stats_skill(character, skill), do: Stats.skill(character.meta.stats || %Stats{}, skill)

  @doc "按 LPC `receive_damage(\"jing\", n)` / `add(\"jingli\", -n)` / `start_busy(n)` 更新角色。"
  def update_vitals(conn, opts) do
    character = current(conn)
    vitals = character.meta.vitals || Vitals.new()
    combat = character.meta.combat || %Combat{}

    vitals =
      vitals
      |> Map.put(:jing, (vitals.jing || 0) + Map.get(opts, :jing_delta, 0))
      |> Map.put(:jingli, (vitals.jingli || 0) + Map.get(opts, :jingli_delta, 0))

    combat =
      case Map.get(opts, :busy) do
        n when is_integer(n) and n > 0 -> Combat.start_busy(combat, n)
        _ -> combat
      end

    character = %{character | meta: %{character.meta | vitals: vitals, combat: combat}}
    Records.save(character)
    put_character(conn, character)
  end

  @doc "改物品实例上的 `count`（背包走 put_character，房间地上走 Room.update_item/3）。"
  def update_instance_count(conn, instance, count) do
    character = current(conn)
    inv = List.wrap(character.inventory)

    if Enum.any?(inv, &(&1.id == instance.id)) do
      updated =
        Enum.map(inv, fn inst ->
          if inst.id == instance.id,
            do: %{inst | meta: Map.put(inst.meta || %{}, "count", count)},
            else: inst
        end)

      character = %{character | inventory: updated}
      Records.save(character)
      put_character(conn, character)
    else
      Room.update_item(character.room_id, instance.id, fn inst ->
        %{inst | meta: Map.put(inst.meta || %{}, "count", count)}
      end)

      conn
    end
  end

  @doc "读物品实例上的 `count`（缺省取物品定义 `meta.count`）。"
  def instance_count(instance, item) do
    case Map.get(instance.meta || %{}, "count") do
      n when is_integer(n) -> n
      _ -> Map.get(item.meta || %{}, :count, 0)
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
