defmodule Kantele.Character.Carry do
  @moduledoc """
  非活体角色搬运链路（LPC `cmds/std/get.c` / `drop.c` / `give.c` 的角色对象分支）。

  作为受监督的 GenServer 运行，公共 ETS 表 `:kantele_carried` 由本进程持有，
  测试进程退出不会导致表被回收，从根本上避免 `ArgumentError` 竞态。

  ## LPC 语义

  LPC 里「人」和「物」是同一套 object 体系：昏迷（`!living(ob)`）的角色就是一个
  可以 `move()` 的对象。于是

  ```lpc
  // cmds/std/get.c::do_get
  if (obj->is_character() && living(obj)) return 0;   // 活物拿不起来
  if (obj->move(me)) {
      if (obj->is_character() && obj->query_weight() > 20000)
          message_vision("$N将$n扶了起来背在背上。\\n", me, obj);
  }
  ```

  ```lpc
  // cmds/std/give.c::do_give
  if (living(obj)) { tell_object(me, "天哪！你怎么连活人生意也做？\\n"); return 0; }
  message_vision("$N拿出" + obj->short() + "给$n。\\n", me, who);
  r = who->accept_object(me, obj);                    // 角色对象当普通 object 交出
  ```

  ## ex 建模

  ex 的角色是独立进程，不是物品实例，故「背在背上」拆成两处状态：

  1. **携带者侧** `PlayerMeta.carrying :: [entry]` —— 有序列表，`i` 显示、
     `drop` / `give` 查找都靠它。运行态，不落盘（与 `followers` 同款）。
  2. **被携带者侧** public ETS `:kantele_carried` 反查表 —— 对应 LPC
     `environment(ob)`：给「这个人现在在谁的背包里」提供 O(1) 反查，供
     房间 `look` 过滤（被背走的人不该还站在地上）。

  两张表必须同步维护：`add/2` 与 `remove/2` 内部自动 `mark` / `unmark`。

  ## `living?/1`（LPC `living(ob)` efun）

  LPC 驱动层 `disable_player()` 之后 `living()` 为假，`enable_player()` 之后为真。
  ex 侧没有单一开关，按「任一成立即非活体」判定：

  - `meta.combat.dead == true`（NPC 倒下）
  - `meta.damage.ghost == true`（`Kantele.Feature.Damage.disable_player/1`）
  - `meta.env["ghost"] == true`（玩家死亡幽灵态）
  - `meta.temp["block_msg/all"] == 1`（LPC `unconcious()` 同时置位）
  - `Kantele.Character.Combat.StatusTracker.dead?(id)`

  该谓词**只读**，不修改 `Feature.Damage` / `Vitals` / 昏迷内核 ——
  符合 `docs/session-prompts-npc-actions-continuation.zh-CN.md:177`
  的「红区 additive-only」纪律。

  ## 重量

  LPC `inherit/char/fighter.c:11` 给每个活体角色 `set_weight(1000000)`，
  因此 `query_weight() > 20000` 对角色**恒真** —— 角色永远走
  「扶了起来背在背上」/「从背上放了下来」两条文案，不走物品的「捡起/丢下」。
  本模块用 `@character_weight` 表达这一事实，并保留 `weight` 字段以便
  未来接入真实体重。
  """

  use GenServer

  @doc "启动监督下的 Carry GenServer，持有 `:kantele_carried` ETS 表。"
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def init(_opts) do
    init_table()
    {:ok, %{}}
  end

  alias Kantele.Character.Family

  @table :kantele_carried

  # LPC `inherit/char/fighter.c:11` set_weight(1000000)
  @character_weight 1_000_000

  # LPC `cmds/std/get.c::do_get` / `drop.c::do_drop` 的判定阈值
  @heavy_weight 20_000

  @doc """
  创建反查表（幂等）。与 `Kantele.World.SingletonItems.init/0` 同款：
  由长命进程首次调用时建表，表未建时所有读接口安全降级。
  """
  @spec init_table() :: :ok
  def init_table do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])
    end

    :ok
  rescue
    # 并发创建时 ArgumentError（表已存在）——幂等即可
    _ -> :ok
  end

  @doc "清空反查表。仅供测试隔离使用，生产路径不调用。"
  @spec reset() :: :ok
  def reset do
    init_table()
    :ets.delete_all_objects(@table)
    :ok
  end

  # ---- 反查表（对应 LPC `environment(ob)`） ----

  @doc """
  登记「`carried` 在 `carrier` 的背包里」。

  `carried` / `carrier` 各需含 `:id`，`name` / `pid` 可选。
  """
  @spec mark(map(), map()) :: :ok
  def mark(carried, carrier) do
    init_table()

    with carried_id when is_binary(carried_id) <- Map.get(carried, :id),
         carrier_id when is_binary(carrier_id) <- Map.get(carrier, :id) do
      try do
        :ets.insert(@table, {
          carried_id,
          %{
            id: carrier_id,
            name: Map.get(carrier, :name),
            pid: Map.get(carrier, :pid)
          }
        })
      rescue
        ArgumentError -> :ok
      end

      :ok
    else
      _ -> :ok
    end
  end

  @doc "解除登记（被放下 / 被交出 / 复活脱链）。"
  @spec unmark(term()) :: :ok
  def unmark(carried_id) do
    if is_binary(carried_id) and :ets.whereis(@table) != :undefined do
      try do
        :ets.delete(@table, carried_id)
      rescue
        ArgumentError -> :ok
      end
    end

    :ok
  end

  @doc """
  反查携带者快照 `%{id, name, pid}`；未登记返回 `nil`。

  对应 LPC `environment(ob)->is_character()` 判定。
  """
  @spec carried_by(term()) :: map() | nil
  def carried_by(carried_id) when is_binary(carried_id) do
    case :ets.whereis(@table) do
      :undefined ->
        nil

      _ ->
        rows =
          try do
            :ets.lookup(@table, carried_id)
          rescue
            ArgumentError -> []
          end

        case rows do
          [{^carried_id, carrier}] -> carrier
          _ -> nil
        end
    end
  end

  def carried_by(_), do: nil

  @doc "是否正被某角色携带。"
  @spec carried?(term()) :: boolean()
  def carried?(carried_id), do: carried_by(carried_id) != nil

  # ---- 携带者侧列表（`PlayerMeta.carrying`） ----

  @doc "读取携带列表（缺省 `[]`，兼容裁剪后的 plain map）。"
  @spec carrying(map()) :: [map()]
  def carrying(character) when is_map(character) do
    case get_in_meta(character, :carrying) do
      list when is_list(list) -> Enum.filter(list, &is_map/1)
      _ -> []
    end
  end

  def carrying(_), do: []

  @doc """
  把 `entry` 加入携带列表并登记反查表。返回更新后的 character。

  同一 `id` 已存在时先移除旧的（LPC 里同一 object 只可能有一个 environment）。
  """
  @spec add(map(), map()) :: map()
  def add(character, entry) when is_map(character) and is_map(entry) do
    id = Map.get(entry, :id)
    list = carrying(character) |> Enum.reject(&(Map.get(&1, :id) == id))

    mark(entry, %{
      id: character_id(character),
      name: Map.get(character, :name),
      pid: Map.get(character, :pid)
    })

    put_carrying(character, list ++ [entry])
  end

  def add(character, _entry), do: character

  @doc "从携带列表移除并解除反查表。返回更新后的 character。"
  @spec remove(map(), term()) :: map()
  def remove(character, carried_id) when is_map(character) do
    list = carrying(character)

    unmark(carried_id)

    put_carrying(character, Enum.reject(list, &(Map.get(&1, :id) == carried_id)))
  end

  def remove(character, _carried_id), do: character

  @doc """
  在携带列表里按 `id` / `name` 查找（对齐 LPC `present(arg, me)`）。

  名字匹配放宽为「包含」：LPC `present()` 走 `id()` 表，中文名常用缩写，
  这里用 `String.contains?/2` 覆盖 `give 春芳 to 欧阳克` 这类输入。
  """
  @spec find(map(), term()) :: map() | nil
  def find(character, spec) when is_binary(spec) and spec != "" do
    character
    |> carrying()
    |> Enum.find(fn entry ->
      Map.get(entry, :id) == spec or Map.get(entry, :name) == spec or
        name_contains?(Map.get(entry, :name), spec)
    end)
  end

  def find(_character, _spec), do: nil

  defp name_contains?(name, spec) when is_binary(name) and is_binary(spec) do
    String.contains?(name, spec)
  end

  defp name_contains?(_name, _spec), do: false

  # ---- LPC `living(ob)` ----

  @doc """
  对应 LPC `living(ob)`：角色是否「活着」。

  非活体（`false`）的五种来源见模块文档。非角色输入一律 `false`。
  """
  @spec living?(term()) :: boolean()
  def living?(character) when is_map(character) do
    cond do
      Map.get(character, :id) == nil and Map.get(character, :name) == nil ->
        false

      dead_flag?(character) ->
        false

      ghost_flag?(character) ->
        false

      block_msg_all?(character) ->
        false

      status_dead?(character) ->
        false

      true ->
        true
    end
  end

  def living?(_), do: false

  @doc "反向便捷谓词：LPC `!living(ob)`。"
  @spec non_living?(term()) :: boolean()
  def non_living?(character), do: not living?(character)

  defp dead_flag?(character) do
    case meta_get(character, :combat) do
      combat when is_map(combat) -> Map.get(combat, :dead) == true
      _ -> false
    end
  end

  defp ghost_flag?(character) do
    damage_ghost? =
      case meta_get(character, :damage) do
        damage when is_map(damage) -> Map.get(damage, :ghost) == true
        _ -> false
      end

    env_ghost? =
      case meta_get(character, :env) do
        env when is_map(env) -> Map.get(env, "ghost") == true or Map.get(env, :ghost) == true
        _ -> false
      end

    damage_ghost? or env_ghost?
  end

  defp block_msg_all?(character) do
    case meta_get(character, :temp) do
      temp when is_map(temp) ->
        Map.get(temp, "block_msg/all") == 1 or Map.get(temp, :block_msg_all) == 1

      _ ->
        false
    end
  end

  defp status_dead?(character) do
    id = Map.get(character, :id)

    is_binary(id) and dead_tracker?(id)
  end

  # StatusTracker 的 ETS 表随其 GenServer 存活；测试里可能未启动，故降级为 false。
  defp dead_tracker?(id) do
    Kantele.Character.Combat.StatusTracker.dead?(id)
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  # ---- 快照 → entry ----

  @doc """
  把房间角色快照（`%Kalevala.Character{}` 或裁剪后的 plain map）转成携带条目。

  LPC 侧 `accept_object` 需要读的字段都在这里一次性取齐：`gender` / `age` /
  `per` / `userp` / `born_family` / `sex` / `weight`。
  """
  @spec entry_from(map()) :: map()
  def entry_from(snapshot) when is_map(snapshot) do
    meta = Map.get(snapshot, :meta) || %{}
    env = map_of(meta, :env)
    stats = map_of(meta, :stats)
    family = map_of(meta, :family)

    %{
      id: Map.get(snapshot, :id),
      name: Map.get(snapshot, :name),
      pid: Map.get(snapshot, :pid),
      gender: gender_of(meta, env),
      age: integer_of(Map.get(env, "age") || Map.get(env, :age) || Map.get(meta, :age), 14),
      per: integer_of(Map.get(stats, :per), 0),
      userp: userp?(snapshot, meta),
      born_family: born_family_of(env, family),
      family_name: family_name_of(family),
      sex: sex_map(env),
      weight: integer_of(Map.get(env, "weight") || Map.get(env, :weight), @character_weight),
      status: Map.get(snapshot, :status)
    }
  end

  def entry_from(_), do: %{}

  @doc """
  LPC `obj->query_weight() > 20000`：为真走「背在背上 / 从背上放了下来」文案。

  `inherit/char/fighter.c:11` 让所有活体角色重 1,000,000，故对角色恒真；
  保留判定是为了让「未来接入真实体重」时不用改调用方。
  """
  @spec heavy?(map()) :: boolean()
  def heavy?(entry) when is_map(entry) do
    integer_of(Map.get(entry, :weight), @character_weight) > @heavy_weight
  end

  def heavy?(_), do: true

  @doc "LPC `query(\"sex\")`：把 `env` 里两种写法归一成 `%{名字 => 次数}`。"
  @spec sex_map(map()) :: map()
  def sex_map(env) when is_map(env) do
    base =
      case Map.get(env, "sex") || Map.get(env, :sex) do
        map when is_map(map) -> Map.new(map, fn {k, v} -> {to_string(k), v} end)
        _ -> %{}
      end

    # `sex/欧阳克` 这类扁平写法（`cmds/std/sex.c` 的 set("sex/xxx", n)）
    Enum.reduce(env, base, fn
      {key, value}, acc when is_binary(key) ->
        case String.split(key, "/", parts: 2) do
          ["sex", name] -> Map.put(acc, name, value)
          _ -> acc
        end

      {key, value}, acc when is_atom(key) ->
        case String.split(Atom.to_string(key), "/", parts: 2) do
          ["sex", name] -> Map.put(acc, name, value)
          _ -> acc
        end

      _other, acc ->
        acc
    end)
  end

  def sex_map(_), do: %{}

  @doc "LPC `ob->query(\"sex/名字\")`，缺省 0。"
  @spec sex_count(map(), String.t()) :: integer()
  def sex_count(entry, name) when is_map(entry) and is_binary(name) do
    entry |> Map.get(:sex, %{}) |> Map.get(name, 0) |> integer_of(0)
  end

  def sex_count(_entry, _name), do: 0

  # ---- 内部 ----

  defp get_in_meta(character, key) do
    case Map.get(character, :meta) do
      meta when is_map(meta) -> Map.get(meta, key)
      _ -> nil
    end
  end

  defp put_carrying(character, list) do
    case Map.get(character, :meta) do
      meta when is_map(meta) -> Map.put(character, :meta, Map.put(meta, :carrying, list))
      _ -> character
    end
  end

  defp meta_get(character, key) do
    case Map.get(character, :meta) do
      meta when is_map(meta) -> Map.get(meta, key)
      _ -> nil
    end
  end

  defp map_of(meta, key) do
    case Map.get(meta, key) do
      value when is_map(value) -> value
      _ -> %{}
    end
  end

  defp character_id(character) do
    Map.get(character, :id) || Map.get(character, :name)
  end

  defp gender_of(meta, env) do
    Map.get(env, "gender") || Map.get(env, :gender) || Map.get(meta, :gender)
  end

  defp born_family_of(env, family) do
    Map.get(family, :born_family) || Map.get(env, "born_family") || Map.get(env, :born_family)
  end

  defp family_name_of(family) when is_map(family) and family != %{} do
    Family.name(family) || Map.get(family, :name)
  rescue
    _ -> Map.get(family, :name)
  end

  defp family_name_of(_family), do: nil

  defp userp?(snapshot, meta) do
    cond do
      match?(%Kantele.Character.PlayerMeta{}, meta) -> true
      Map.get(snapshot, :userp) == true -> true
      true -> presence_member?(Map.get(snapshot, :id))
    end
  end

  # 房间快照里的 meta 已被 `Meta.trim` 裁成 plain map，拿不到 struct 名，
  # 故退回在线玩家表（`Presence.characters/0`）。测试环境可能未启动该进程。
  defp presence_member?(id) when is_binary(id) do
    Kantele.Character.Presence.characters()
    |> Enum.any?(&(Map.get(&1, :id) == id))
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  defp presence_member?(_), do: false

  defp integer_of(value, _default) when is_integer(value), do: value
  defp integer_of(value, _default) when is_float(value), do: trunc(value)
  defp integer_of(_value, default), do: default
end
