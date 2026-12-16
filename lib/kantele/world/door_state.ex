defmodule Kantele.World.DoorState do
  @moduledoc """
  房间门状态运行时层（对应 LPC `mudcore/inherit/room.c` 的
  `query_doors/0`、`open_door/2`、`close_door/2`、`check_door/2`）。

  LPC 门表是房间对象上的 nosave mapping：

      doors[dir] = %{name: <门名>, id: [dir, name, "door"],
                     other_side_dir: <对岸方向>, status: <位标志>}

  `create_door(dir, data, other_side_dir, status)` 建门（data 为字符串时
  id 自动 = `({dir, data, "door"})`）；`check_door/2` 建门时把对岸已存的
  status 同步进新门的 d（双侧同态）。`open_door/close_door` 的语义：

  - 无此门 → notify_fail 「这个方向没有门。\n」；
  - 已是开着的（open）/ 已是关着的（close）→ notify_fail
    「<name>已经是开着的了。\n」/「<name>已经是关着的了。\n」；
  - 本侧开/关时递归对岸 `other_side_dir`（from_other_side=1）：
    对岸发 vision「有人从另一边将<name>打开了。/关上了。」并同态；
    对岸若已是目标态则返回 0，本侧**不写**（双侧必须同态才落笔）；
  - 成功后本侧 status 位翻转并 return 1。

  ## EX 口径

  - 门表存结构体字段 `state.data.doors`（`Kantele.World.Room` 的 `:doors`
    键，与 `exits`/`data` 同路，经 `Room.update_data/2` 的
    `:sys.replace_state/2` 写入，任意进程可调）。**不可**用
    `Map.put(data, :doors, ...)` 往 struct 塞新键 —— 字段缺失时那会把
    `state.data` 变 plain map 毁掉协议分发；字段已在结构体上声明，
    `write_status/4` 的写路径始终走字段更新。
  - 门条目保留 LPC 形状：`%{name, plain_name, id, other_side_dir, status}`。
    `name` 为展示名（`ansi` 回填时已包色码，与 LPC
    `YEL "铜门" NOR` 一致）；`plain_name` 为裸名，供 movement 拦截
    文案用（notify_fail 的渲染会剥色）。status 为 LPC 位值原样：
    `@door_closed = 1`（`include/room.h` 与 `mudcore/inherit/room.c`
    双处一致：DOOR_CLOSED=1，LOCKED=2，SMASHED=4）。一期勋章值 2
    是误读，二期回填时已统一回 1。
  - 对岸房间通过 `Room.snapshot/1` 的 `attrs["exits"]`（方向→room_id）
    定位；对岸通知经 `Communication.announce("rooms:<other_room_id>", text)`
    直发房间频道（与 `Kantele.World.Story.Challenger.broadcast_vision/2`
    同路：订阅者收到 vision 由 VisionEvent 分流；无订阅者时无害；
    rescue+catch 双保护，失败仅降级为不通知）。
  - movement 拦截是**进程内判定**，不走本模块的 snapshot 读路
    （`movement_request/4` 在房进程内执行，`DoorState.doors/1` 的
    `:sys.get_state(self)` 会自调死锁）——拦截直接读 `movement_request`
    传入的 `room.doors` 字段，本模块 `closed?/1` 只做位判定与文案零件。

  ## 数据来源

  UCL `doors` 块由 `scripts/tmp/backfill_doors.py` 从 LPC
  `create_door/4` 96 处唯一调用回填（16 区、59 房，含 3 处
  `!DOOR_CLOSED` 开门格），经 `loader.parse_room_doors/1` 转运行态
  门表并合成 `id`（`[dir, plain_name, "door"]`）。无 `doors` 块的
  房间恒为 `%{}`，行为与回填前一致（P7）。
  """

  alias Kantele.Communication
  alias Kantele.World.Room

  # LPC include/room.h 与 mudcore/inherit/room.c 双对齐：
  # DOOR_CLOSED=1，DOOR_LOCKED=2，DOOR_SMASHED=4。一期写的 2 是误读
  # LOCKED 位的值，二期回填后统一回 1（数据侧 status 亦存 LPC 原值）。
  @door_closed 1

  @doc "门表（对应 LPC `query_doors/0`）：读房间运行态 `data[:doors]`，无则 `%{}`"
  def doors(room_id) when is_binary(room_id) do
    room_id
    |> Room.snapshot()
    |> doors_from_snapshot()
  end

  def doors(_room_id), do: %{}

  defp doors_from_snapshot(%{data: data}) when is_map(data) do
    case Map.get(data, :doors) do
      doors when is_map(doors) -> doors
      _ -> %{}
    end
  end

  defp doors_from_snapshot(_snapshot), do: %{}

  @doc """
  门条目解析（对应 close.c/open.c 的参数匹配）：

  1. `arg` 精确等于方向 key（doors 的键）；
  2. 否则遍历门表，`arg == door["name"]` 或 `arg ∈ door["id"]` 数组。

  返回 `{:ok, dir, door}` 或 `:not_found`。遍历顺序无定义（LPC 依
  `keys(doors)` 顺序，mapping 顺序本就未定义），命中第一个即可。
  """
  def resolve(room_id, arg) when is_binary(room_id) and is_binary(arg) do
    resolve_in(doors(room_id), arg)
  end

  def resolve(_room_id, _arg), do: :not_found

  # 门表内的纯解析（方向精确优先，其次 name/id 别名遍历）。
  defp resolve_in(doors, arg) when is_map(doors) do
    case Map.fetch(doors, arg) do
      {:ok, door} ->
        {:ok, arg, door}

      :error ->
        find_alias(doors, arg)
    end
  end

  defp resolve_in(_doors, _arg), do: :not_found

  defp find_alias(doors, arg) do
    Enum.find_value(doors, :not_found, fn {dir, door} ->
      if matches?(door, arg), do: {:ok, dir, door}, else: nil
    end)
  end

  @doc """
  门条目别名匹配（`name` 精确或 `id` 数组成员），供命令层夹具路径复用。

  门名带 ANSI 色码时（如 `\e[33m铜门\e[0m`），玩家输入裸名「铜门」
  也应命中：展示名与 `plain_name` 双路比对（LPC 玩家输入侧的
  `query_id` 匹配的是 id 组元，组元存裸名）。
  """
  def matches?(door, arg) when is_map(door) do
    Map.get(door, :name) == arg or Map.get(door, :plain_name) == arg or
      arg in List.wrap(Map.get(door, :id, []))
  end

  def matches?(_door, _arg), do: false

  @doc "门是否关着（status 含 DOOR_CLOSED 位），供命令层与测试判定"
  def closed?(door) when is_map(door) do
    Bitwise.band(Map.get(door, :status, 0) || 0, @door_closed) != 0
  end

  def closed?(_door), do: false

  @doc "开门（对应 LPC `open_door(dir)`）：成功返回 `{:ok, dir, door}`"
  def open(room_id, dir), do: set_door(room_id, dir, :open)

  @doc "关门（对应 LPC `close_door(dir)`）：成功返回 `{:ok, dir, door}`"
  def close(room_id, dir), do: set_door(room_id, dir, :closed)

  # LPC open_door/close_door 合流：notify_fail 语义以 {:error, msg} 返回
  # （由调用命令层渲染给玩家，对应 LPC notify_fail 的消息通道）。
  defp set_door(room_id, dir, target) when is_binary(room_id) and is_binary(dir) do
    doors = doors(room_id)

    with {:ok, door} <- fetch_door(doors, dir),
         :ok <- ensure_not_target(door, target),
         :ok <- sync_other_side(room_id, dir, door, target) do
      write_status(room_id, dir, door, target)
      {:ok, dir, door}
    end
  end

  defp set_door(_room_id, _dir, _target), do: {:error, "这个方向没有门。\n"}

  defp fetch_door(doors, dir) do
    case Map.fetch(doors, dir) do
      {:ok, door} -> {:ok, door}
      :error -> {:error, "这个方向没有门。\n"}
    end
  end

  # LPC：已是目标态 → notify_fail（「已经是关着的了」/「已经是开着的了」）
  defp ensure_not_target(door, :closed) do
    if closed?(door), do: {:error, already_message(door, :closed)}, else: :ok
  end

  defp ensure_not_target(door, :open) do
    if closed?(door), do: :ok, else: {:error, already_message(door, :open)}
  end

  # 对岸同步（LPC from_other_side 递归）：
  # - 无 other_side_dir / 对岸定位失败 / 对岸无此门 → 跳过（LPC 仅在
  #   find_object 命中时递归；对岸未加载时本侧直接写）。EX 房间未启动
  #   时 snapshot 为空快照、无 exits，回落「跳过」同义；
  # - 对岸已是目标态 → {:error, msg}（LPC return 0 且 notify_fail 已设为
  #   对岸的「已经是关着的了/开着的了」文案，本侧不写）；
  # - 否则写对岸 status 并发通知。
  defp sync_other_side(room_id, dir, door, target) do
    other_dir = Map.get(door, :other_side_dir)

    with other_dir when is_binary(other_dir) and other_dir != "" <- other_dir,
         {:ok, other_room_id} <- other_room_id(room_id, dir) do
      sync_other_room(other_room_id, other_dir, door, target)
    else
      _ -> :ok
    end
  end

  defp sync_other_room(other_room_id, other_dir, door, target) do
    other_doors = doors(other_room_id)

    case Map.fetch(other_doors, other_dir) do
      {:ok, other_door} ->
        if target_status?(other_door, target) do
          {:error, already_message(other_door, target)}
        else
          write_status(other_room_id, other_dir, other_door, target)
          announce_other_side(other_room_id, door, target)
          :ok
        end

      :error ->
        :ok
    end
  end

  # 「已经是…的了」文案（本侧/对岸共用，LPC room.c:339/366）。
  defp already_message(door, :closed), do: door_name(door) <> "已经是关着的了。\n"
  defp already_message(door, :open), do: door_name(door) <> "已经是开着的了。\n"

  # 对岸定位：本房 exits[dir] → 对岸 room_id（snapshot.attrs["exits"]）。
  defp other_room_id(room_id, dir) do
    exits =
      room_id
      |> Room.snapshot()
      |> Map.get(:attrs, %{})
      |> Map.get("exits", %{})

    case Map.get(exits, dir) do
      other when is_binary(other) and other != "" -> {:ok, other}
      _ -> :error
    end
  end

  # 对岸 vision（LPC message("vision", "有人从另一边将<name>打开了。/关上了。", this_object())）；
  # 名称用本侧门的 name（LPC 两行均为本侧 doors[dir]["name"]）。
  defp announce_other_side(other_room_id, door, target) do
    verb = if target == :closed, do: "关上了", else: "打开了"
    text = "有人从另一边将" <> door_name(door) <> verb <> "。"

    Communication.announce("rooms:#{other_room_id}", text)
    :ok
  rescue
    _e -> :ok
  catch
    :exit, _reason -> :ok
  end

  defp write_status(room_id, dir, door, target) do
    new_status = apply_status(Map.get(door, :status, 0), target)

    Room.update_data(room_id, fn data ->
      data = data || %{doors: %{}}
      doors = Map.get(data, :doors, %{})

      updated =
        case Map.fetch(doors, dir) do
          {:ok, current} -> Map.put(current, :status, new_status)
          :error -> Map.put(door, :status, new_status)
        end

      put_doors_field(data, Map.put(doors, dir, updated))
    end)

    :ok
  end

  # 字段在位则字段更新（保 `__struct__`）；老夹具的 plain-map data
  # （无 `:doors` 键的测试替身）走 `Map.put/3` 建键——那类 data 本就
  # 不是协议分发对象，无毁协议风险。绝不混用两路写同一房间。
  defp put_doors_field(%_{} = data, doors), do: %{data | doors: doors}
  defp put_doors_field(data, doors) when is_map(data), do: Map.put(data, :doors, doors)
  defp put_doors_field(_data, doors), do: %{doors: doors}

  defp apply_status(status, :closed), do: Bitwise.bor(status || 0, @door_closed)
  defp apply_status(status, :open), do: Bitwise.band(status || 0, Bitwise.bnot(@door_closed))

  defp target_status?(door, :closed), do: closed?(door)
  defp target_status?(door, :open), do: not closed?(door)

  defp door_name(door) when is_map(door) do
    case Map.get(door, :name) do
      name when is_binary(name) -> name
      _ -> ""
    end
  end

  defp door_name(_door), do: ""
end
