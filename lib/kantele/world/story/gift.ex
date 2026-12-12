defmodule Kantele.World.Story.Gift do
  @moduledoc """
  剧情赠礼（对应 `adm/daemons/story/storyd.c:164-227` 的 `give_gift/3`）

  LPC 原文流程：

      foreach (pob in all_interactive())
          if (wizardp(pob) || !pob->query("born") || !living(pob) ||
              !environment(pob) || pob->is_ghost() ||
              environment(pob)->is_chat_room())
              continue;
          ip = query_ip_number(pob);        // 按 IP 分组
          ips[ip] += ({pob});
      ip = random(keys(ips));               // 随机 IP
      pob = random(ips[ip]);                // 该 IP 下随机玩家
      env = environment(pob);
      while (env && env->is_character()) env = environment(env);   // 上溯到非角色环境
      if (!objectp(env)) return;
      ob = new(gift); ob->move(env); tell_room(env, msg);
      CHANNEL_D->do_channel(this_object(), "sys",
          "赠品" + ob->name() + "掉到了" + env->short() + "(" + env + ")。");

  本模块提供：

  - `pick_drop_target/1`：上述候选过滤 + 分组抽签，返回 `{:ok, player} | :none`；
  - `drop_to_target/3`：抽中后落物品到该玩家房间并发 `sys` 播报；
  - `random_player/1`：不过滤的随机在线玩家（剧情「选人」用，另见各 story 的筛选）；
  - `drop_to_room/3`：底层「把物品放进指定房间并 tell_room」。

  **IP 分组的 Ex 等价**：ex 没有 `query_ip_number`，无法复刻 IP 语义。这里按
  `attributes["ip"]` 分组；该字段缺失时每个玩家自成一组——等价于「全体随机」。
  这是**已知差异**（不是静默简化）：ex 无法阻止同一人多角色刷赠品。

  **`is_area()` 分支（A4 已对齐）**：area 的每一格是按需启动的普通 Kalevala Room
  （`area:<area_id>:<x>:<y>`），因此 `drop_to_room(player.room_id, ...)` 天然把赠品
  放到玩家所在格，`Room.tell_room/2` 也只投该格——等价于 LPC 的
  `area_move_side(ob, pob) + tell_area(env, x, y, msg)`，无需单独分支。
  """

  require Logger

  alias Kantele.Character.Presence
  alias Kantele.Communication
  alias Kantele.World.{Item, Room}

  @doc "在线玩家列表（Presence 中的角色结构）"
  def online_players() do
    Presence.characters()
  end

  @doc "随机在线玩家；过滤条件返回 false 的排除；无人可选返回 nil"
  def random_player(filter \\ fn _player -> true end) do
    Presence.characters()
    |> Enum.filter(filter)
    |> Enum.take_random(1)
    |> List.first()
  end

  @doc """
  按 `storyd.c:164-227` 抽赠礼目标：过滤不可领取者（未出生/幽灵/无房间/聊天室），
  按 `attributes["ip"]` 分组后「随机组 → 组内随机」。

  返回 `{:ok, player} | :none`。`filter/1` 为调用方附加条件（如剧情选人）。
  """
  def pick_drop_target(filter \\ fn _player -> true end) do
    pick_drop_target_from(safe_characters(), filter)
  end

  @doc false
  # 导出以便定向测试注入玩家列表（默认路径走 Presence）。
  def pick_drop_target_from(players, filter \\ fn _player -> true end) do
    eligible =
      players
      |> Enum.filter(&eligible_for_drop?/1)
      |> Enum.filter(filter)

    case group_by_origin(eligible) do
      [] -> :none
      groups -> {:ok, groups |> Enum.random() |> Enum.random()}
    end
  end

  @doc """
  抽一个目标并把 `item_id` 落到其所在房间，同时发 `sys` 频道播报。

  返回 `{:ok, player} | :none`（无人可选，对应 LPC `if (!objectp(env)) return;`）。
  """
  def drop_to_target(item_id, tell_msg, filter \\ fn _player -> true end) do
    case pick_drop_target(filter) do
      {:ok, player} ->
        case drop_to_room(player.room_id, item_id, tell_msg) do
          :ok ->
            sys_announce(item_id, player.room_id)
            {:ok, player}

          other ->
            other
        end

      :none ->
        :none
    end
  end

  @doc """
  把 `item_id` 物品落到 `room_id` 地上，并向房间发 `tell_msg`。

  `room_id` 为 area 坐标格（`area:<area_id>:<x>:<y>`）时语义自动等价 LPC
  `area_move_side` + `tell_area`：格 Room 负责收物品与广播，不会串到邻格。
  """
  def drop_to_room(room_id, item_id, tell_msg \\ "") do
    with {:ok, instance} <- build_instance(item_id),
         {:ok, room_pid} <- room_pid(room_id),
         :ok <- append_to_room(room_pid, instance) do
      if tell_msg != "" do
        Room.tell_room(%Room{id: room_id}, tell_msg)
      end

      :ok
    else
      other -> other
    end
  end

  @doc """
  随机抽一个在线玩家，把物品落到其所在房间；返回 `{:ok, player} | :none`。

  走 `drop_to_target/3`，因此带 `storyd.c` 的候选过滤与 `sys` 播报。
  """
  def drop_to_random_room(item_id, tell_msg, filter \\ fn _player -> true end) do
    drop_to_target(item_id, tell_msg, filter)
  end

  # ---- 候选过滤（storyd.c:174-178）----

  @doc false
  def eligible_for_drop?(player) do
    born?(player) and not ghost?(player) and present_room?(player) and
      not chat_room?(player)
  end

  defp born?(player) do
    env = player_meta(player, :env) || %{}
    value = Map.get(env, :born) || Map.get(env, "born")
    value not in [nil, "", 0, false]
  end

  # LPC `is_ghost()`：ex 把死亡态放 character.attributes["ghost"]（见 feature_damage）
  defp ghost?(player), do: Map.get(Map.get(player, :attributes) || %{}, "ghost") == true

  defp present_room?(player), do: is_binary(Map.get(player, :room_id))

  defp chat_room?(player) do
    case Map.get(player, :room_id) do
      nil ->
        false

      room_id ->
        Room.snapshot(room_id).attrs
        |> Map.get("chat_room", false)
    end
  rescue
    # 房间进程不在（纯测试/启动期）时按「非聊天室」处理，避免赠礼整条链路崩掉
    _ -> false
  end

  # ---- IP 分组（ex 无 IP，按 attributes["ip"]；缺失则每人一组）----

  defp group_by_origin(players) do
    players
    |> Enum.group_by(fn player ->
      Map.get(Map.get(player, :attributes) || %{}, "ip") || Map.get(player, :id)
    end)
    |> Map.values()
  end

  # ---- sys 频道播报（storyd.c:220-226）----

  defp sys_announce(item_id, room_id) do
    name = item_name(item_id)
    short = room_short(room_id)

    Communication.announce("sys", "赠品#{name}掉到了#{short}(#{room_id})。\n")
  rescue
    e -> Logger.warn("story sys announce failed - #{inspect(e)}")
  catch
    :exit, reason -> Logger.warn("story sys announce failed - #{inspect(reason)}")
  end

  defp item_name(item_id) do
    case Item.fetch(item_id) do
      %{name: name} when is_binary(name) -> name
      _ -> item_id
    end
  rescue
    _ -> item_id
  end

  defp room_short(room_id) do
    Room.snapshot(room_id).attrs |> Map.get("short", room_id)
  rescue
    _ -> room_id
  end

  defp safe_characters do
    Presence.characters()
  rescue
    ArgumentError -> []
  end

  defp player_meta(player, key) do
    case Map.get(player, :meta) do
      nil -> nil
      meta -> Map.get(meta, key)
    end
  end

  defp build_instance(item_id) do
    instance = %Kalevala.World.Item.Instance{
      id: Kalevala.World.Item.Instance.generate_id(),
      item_id: item_id,
      created_at: DateTime.utc_now()
    }

    {:ok, instance}
  rescue
    e -> {:error, {:build_instance, e}}
  end

  defp room_pid(room_id) do
    # Kalevala.World.Room.global_name/1 返回 GenServer 的 via 元组
    # `{:global, {Kalevala.World.Room, id}}`；`:global.whereis_name/1` 要的是
    # 注册键 `{Kalevala.World.Room, id}` 本身，不能把 via 元组再传进去。
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      nil -> {:error, {:room_not_running, room_id}}
      :undefined -> {:error, {:room_not_running, room_id}}
      pid -> {:ok, pid}
    end
  end

  defp append_to_room(room_pid, instance) do
    room = :sys.get_state(room_pid)
    # Room.private 是 `%Kalevala.World.Room.Private{}` 结构体，不实现 Access；
    # `get_in/2` 会抛 UndefinedFunctionError。用 Map.get 兼容 struct 与裸 map。
    private = Map.get(room, :private) || %{}
    instances = Map.get(private, :item_instances) || []

    Kalevala.World.Room.update_items(room_pid, instances ++ [instance])
    :ok
  rescue
    e ->
      Logger.warn("story gift drop failed - #{inspect(e)}")
      {:error, {:append_to_room, e}}
  catch
    :exit, reason ->
      Logger.warn("story gift drop failed (exit) - #{inspect(reason)}")
      {:error, {:append_to_room_exit, reason}}
  end
end
