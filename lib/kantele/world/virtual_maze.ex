defmodule Kantele.World.VirtualMaze do
  @moduledoc """
  LPC `mudcore/inherit/vrm.c`（940 行）的移植：虚拟随机迷宫（Virtual Random Maze）。

  ## 对应关系

  | LPC | 本模块 |
  |---|---|
  | `create_maze/0` | `generate/2` |
  | `random_out/3` | `random_out/5` |
  | `link_to_west/east/north/south` | `link/7` |
  | `query_maze_room/1` | `virtual_room/2` |
  | `set_*` 接口 | UCL `virtual_mazes` 块的字段 |
  | `paint_vrm_map/0` | `map_text/1`（只返回文本，不写 `.map` 文件） |
  | `clean_up/1` / `remove/1` | 无（EX 的 Room 进程模型不回收房间，见「已知差异」） |

  ## 位标志

  LPC 用 4 个 bit 表示「该格有哪个方向的出口」：

      #define N 8   #define S 4   #define W 2   #define E 1   #define ALL 15

  坐标约定与 LPC 完全一致：`north` 是 `y + 1`，`south` 是 `y - 1`，
  `east` 是 `x + 1`，`west` 是 `x - 1`。**不要**改成屏幕坐标习惯。

  ## 房间 id

  LPC 的虚拟房间文件名是 `<maze>/entry`、`<maze>/exit`、`<maze>/<x>-<y>`。
  EX 里房间 id 是字符串，本模块用（与 `Kantele.World.Area` 的 `area:` 前缀同构）：

      maze:death:heisenlin:entry
      maze:death:heisenlin:exit
      maze:death:heisenlin:5-0

  迷宫定义本身（`%__MODULE__{}`）挂在 `zone.virtual_mazes` 上，随 `ZoneCache`
  一起缓存 —— 运行期 `ensure_room_started/1` 靠它把 id 还原成房间。

  ## 按需启动

  LPC 的虚拟房间由 `VIRTUAL_D` 在「玩家走到」时才 `new()` 出来。EX 对应做法是
  `Kantele.World.Room` 的 `movement_request/4` 里在 `Zone.confirm_movement/2`
  之前调 `ensure_room_started/1`（与 A2 `Kantele.World.Area` 完全同一套模式）。

  ## 已知差异（保真度说明）

  1. **不回收**：LPC `clean_up/1` 在迷宫无人引用时销毁全部房间、下次访问重建新迷宫。
     EX 的 Room 是常驻 GenServer，无等价回收机制（普通 UCL 房间也不回收），
     因此迷宫在本次启动内固定不变，重启才重新随机。
  2. **地图不落盘**：LPC `paint_vrm_map/0` 写 `<maze>.map` 文件；EX 无 VFS，
     `map_text/1` 只返回与 LPC 逐字相同的文本。
  3. **`set_maze_npcs` 不生成怪物**：LPC 在 `query_maze_room` 里 `ob->setup()`
     实例化怪物。EX 的角色定义不在 `ZoneCache` 里（`Loader.strip_zone/1` 已清空），
     `ensure_room_started/1` 拿不到角色定义，故暂不生成。`npcs` 字段照常解析保留，
     非空时 `build/4` 会打 warning —— 目前 LPC 世界唯一启用 VRM 的
     `d/death/heisenlin.c` 把 `set_maze_npcs` 注释掉了，实际为零影响。
     缺口登记见 `docs/黑森林虚拟迷宫VRM移植计划.zh-CN.md` §七。
  """

  import Bitwise

  require Logger

  alias Kalevala.World.Exit
  alias Kantele.World.Room
  alias Kantele.World.ZoneCache

  @north 8
  @south 4
  @west 2
  @east 1
  @all 15

  # LPC `MAX_LONG` / `set_maze_long/1` 的下限。
  @max_size 100
  @min_size 5

  @prefix "maze:"

  @reverse %{"north" => "south", "south" => "north", "east" => "west", "west" => "east"}

  # 顺序与 LPC `query_maze_room` 的 `if (exits & W) ... if (exits & E) ...` 一致。
  @exit_dirs [
    {"west", @west, {-1, 0}},
    {"east", @east, {1, 0}},
    {"north", @north, {0, 1}},
    {"south", @south, {0, -1}}
  ]

  # `Loader.key_to_atom/1` 走 `String.to_existing_atom/1`（未知 key 会抛），
  # 所以 `virtual_mazes` 块用到的 UCL key 必须先在代码里 intern 一次。
  # 本属性只为「让这些 atom 存在于 atom 表」，不参与运行期逻辑。
  @ucl_keys [
    :virtual_mazes,
    :size,
    :entry_dir,
    :link_entry_dir,
    :link_entry_room,
    :link_exit_dir,
    :link_exit_room,
    :entry_short,
    :entry_description,
    :exit_short,
    :exit_description,
    :room_short,
    :room_descriptions,
    :outdoors,
    :draw_map,
    :npcs,
    :extra_info
  ]

  defstruct [
    :id,
    :zone_id,
    :key,
    :size,
    :grid,
    :enter,
    :leave,
    :entry_dir,
    :link_entry_dir,
    :link_entry_room,
    :link_exit_dir,
    :link_exit_room,
    :entry_short,
    :entry_description,
    :exit_short,
    :exit_description,
    :room_short,
    :room_descriptions,
    outdoors: false,
    draw_map: false,
    npcs: [],
    extra_info: %{}
  ]

  @type coords() :: :entry | :exit | {non_neg_integer(), non_neg_integer()}
  @type t() :: %__MODULE__{}

  @doc """
  `virtual_mazes` 块允许的 UCL key（见 `@ucl_keys` 的注释）。
  """
  def ucl_keys, do: @ucl_keys

  @doc "方向 → bit 值（LPC 的 `#define`）。"
  def dir_bit("north"), do: @north
  def dir_bit("south"), do: @south
  def dir_bit("east"), do: @east
  def dir_bit("west"), do: @west
  def dir_bit(_), do: nil

  @doc "LPC `reverse_dir` mapping。"
  def reverse_dir(dir), do: Map.get(@reverse, dir)

  def north_bit, do: @north
  def south_bit, do: @south
  def east_bit, do: @east
  def west_bit, do: @west
  def all_bits, do: @all

  # ------------------------------------------------------------------
  # 构建
  # ------------------------------------------------------------------

  @doc """
  从 UCL `virtual_mazes "<key>" { ... }` 块构建迷宫。

  `resolve` 是一个把 UCL 引用（`rooms.jimiesi.id`）解析成房间 id 的函数 ——
  由 `Kantele.World.Loader` 传 `&dereference(zones, zone, &1)`，避免本模块
  反向依赖 Loader。

  参数不合法时返回 `{:error, reason}`（对应 LPC `check_vars()` 返回 0 →
  `create_maze()` 直接返回、迷宫永不建成）。
  """
  def build(zone, key, data, resolve) when is_map(data) do
    with {:ok, size} <- check_size(Map.get(data, :size)),
         {:ok, entry_dir} <- check_dir(Map.get(data, :entry_dir)),
         {:ok, link_entry_dir} <- check_link_dir(Map.get(data, :link_entry_dir)),
         {:ok, link_exit_dir} <- check_link_dir(Map.get(data, :link_exit_dir)),
         {:ok, link_entry_room} <- check_room_ref(Map.get(data, :link_entry_room), resolve),
         {:ok, link_exit_room} <- check_room_ref(Map.get(data, :link_exit_room), resolve),
         {:ok, entry_short} <- check_text(Map.get(data, :entry_short)),
         {:ok, entry_description} <- check_text(Map.get(data, :entry_description)),
         {:ok, exit_short} <- check_text(Map.get(data, :exit_short)),
         {:ok, exit_description} <- check_text(Map.get(data, :exit_description)),
         {:ok, room_short} <- check_text(Map.get(data, :room_short)),
         {:ok, room_descriptions} <- check_descriptions(Map.get(data, :room_descriptions)),
         {:ok, enter, leave, grid} <- generate(size, entry_dir) do
      npcs = npc_refs(Map.get(data, :npcs), resolve)

      if npcs != [] do
        Logger.warning(
          "VirtualMaze #{zone.id}:#{key} 声明了 npcs #{inspect(npcs)}，" <>
            "但 EX 侧尚未实现迷宫怪物生成（见模块文档「已知差异」第 3 条）"
        )
      end

      {:ok,
       %__MODULE__{
         id: "#{zone.id}:#{key}",
         zone_id: zone.id,
         key: to_string(key),
         size: size,
         grid: grid,
         enter: enter,
         leave: leave,
         entry_dir: entry_dir,
         link_entry_dir: link_entry_dir,
         link_entry_room: link_entry_room,
         link_exit_dir: link_exit_dir,
         link_exit_room: link_exit_room,
         entry_short: entry_short,
         entry_description: entry_description,
         exit_short: exit_short,
         exit_description: exit_description,
         room_short: room_short,
         room_descriptions: room_descriptions,
         outdoors: truthy?(Map.get(data, :outdoors)),
         draw_map: truthy?(Map.get(data, :draw_map)),
         npcs: npcs,
         extra_info: extra_info(Map.get(data, :extra_info))
       }}
    end
  end

  def build(_zone, _key, _data, _resolve), do: {:error, :invalid_block}

  defp check_size(value) do
    case to_int(value) do
      size when is_integer(size) and size >= @min_size and size <= @max_size -> {:ok, size}
      _ -> {:error, :invalid_size}
    end
  end

  defp check_dir(value) when is_binary(value) do
    case dir_bit(value) do
      nil -> {:error, :invalid_entry_dir}
      _ -> {:ok, value}
    end
  end

  defp check_dir(_), do: {:error, :invalid_entry_dir}

  # LPC `set_link_entry_dir/1` 只拒空串（不校验是否合法方向）。
  defp check_link_dir(value) when is_binary(value) and value != "", do: {:ok, value}
  defp check_link_dir(_), do: {:error, :invalid_link_dir}

  defp check_room_ref(value, resolve) when is_binary(value) and value != "" do
    case resolve.(value) do
      room_id when is_binary(room_id) -> {:ok, room_id}
      _ -> {:error, {:unresolved_room, value}}
    end
  end

  defp check_room_ref(_value, _resolve), do: {:error, :invalid_link_room}

  defp check_text(value) when is_binary(value) and value != "", do: {:ok, value}
  defp check_text(_), do: {:error, :invalid_text}

  defp check_descriptions(value) when is_list(value) do
    descriptions = Enum.filter(value, &(is_binary(&1) and &1 != ""))

    if descriptions == [] or length(descriptions) != length(value) do
      {:error, :invalid_room_descriptions}
    else
      {:ok, descriptions}
    end
  end

  defp check_descriptions(value) when is_binary(value) and value != "", do: {:ok, [value]}
  defp check_descriptions(_), do: {:error, :invalid_room_descriptions}

  # LPC `set_maze_npcs` 只收「能 load_object 的档案」；EX 侧只保留能解析到 id 的项。
  defp npc_refs(value, resolve) when is_list(value) do
    value
    |> Enum.map(&resolve_ref(&1, resolve))
    |> Enum.reject(&is_nil/1)
  end

  defp npc_refs(value, resolve) when is_binary(value), do: npc_refs([value], resolve)
  defp npc_refs(_value, _resolve), do: []

  defp resolve_ref(value, resolve) when is_binary(value) do
    case resolve.(value) do
      resolved when is_binary(resolved) -> resolved
      _ -> nil
    end
  end

  defp resolve_ref(_value, _resolve), do: nil

  defp extra_info(value) when is_map(value) do
    Map.new(value, fn {key, item} -> {to_string(key), item} end)
  end

  defp extra_info(_), do: %{}

  defp truthy?(true), do: true
  defp truthy?(value) when is_integer(value), do: value != 0
  defp truthy?("1"), do: true
  defp truthy?("true"), do: true
  defp truthy?(_), do: false

  defp to_int(value) when is_integer(value), do: value

  defp to_int(value) when is_binary(value) do
    case Integer.parse(value) do
      {int, ""} -> int
      _ -> nil
    end
  end

  defp to_int(_), do: nil

  # ------------------------------------------------------------------
  # 迷宫生成（LPC create_maze / random_out / link_to_*）
  # ------------------------------------------------------------------

  @doc """
  LPC `create_maze/0` 的纯函数形态：返回 `{:ok, enter, leave, grid}`。

  `grid` 是 `%{{x, y} => bitmask}`；未出现的坐标视为 0（LPC 的 `all[x][y] == 0`
  即「未连通、未被访问」）。
  """
  def generate(size, entry_dir)
      when is_integer(size) and size >= @min_size and size <= @max_size do
    {enter, grid} = place_enter(size, entry_dir)
    grid = walk([enter], size, grid)

    case valid_leaves(size, entry_dir, grid) do
      [] ->
        # LPC `if (!(i = sizeof(valid_leaves))) { call_other(this_object(), "create_maze"); return; }`
        # —— 递归重建，直到出口那一侧至少有一格。
        generate(size, entry_dir)

      leaves ->
        leave = Enum.random(leaves)
        {:ok, enter, leave, open_leave(grid, entry_dir, leave)}
    end
  end

  def generate(_size, _entry_dir), do: {:error, :invalid_size}

  # LPC `create_maze` 开头的 switch：入口落在 entry_dir 那一侧的中点上。
  # `to_int(l / 2)` 是整数除法。
  defp place_enter(size, "south") do
    coords = {div(size, 2), 0}
    {coords, Map.put(%{}, coords, @south)}
  end

  defp place_enter(size, "north") do
    coords = {div(size, 2), size - 1}
    {coords, Map.put(%{}, coords, @north)}
  end

  defp place_enter(size, "west") do
    coords = {0, div(size, 2)}
    {coords, Map.put(%{}, coords, @west)}
  end

  defp place_enter(size, "east") do
    coords = {size - 1, div(size, 2)}
    {coords, Map.put(%{}, coords, @east)}
  end

  # 主循环：从待处理队列里随机取一格，打通它的随机出口，把新格入队。
  # 列表元素互不相同 —— `link/7` 只在目标格 bitmask 为 0 时入队，入队同时立刻置位。
  defp walk([], _size, grid), do: grid

  defp walk(pending, size, grid) do
    coords = Enum.random(pending)
    remaining = List.delete(pending, coords)
    {x, y} = coords

    # LPC `out = ALL ^ (all[x][y])` —— bitmask 恒为 ALL 的子集，异或即取反。
    candidates = bxor(@all, Map.get(grid, coords, 0))
    out = random_out(x, y, candidates, size, grid)

    {grid, pending} =
      case out do
        0 ->
          {grid, remaining}

        _ ->
          {linked_grid, linked} = link_all(x, y, out, size, grid)
          {linked_grid, remaining ++ linked}
      end

    walk(pending, size, grid)
  end

  # LPC `random_out/3`：只保留「在界内且目标格尚未连通」的方向；
  # 有 3 个以上候选时随机关掉一个（`TWO_VALID_LEAVES`），避免四通八达的十字路口。
  defp random_out(x, y, bits, size, grid) do
    outs =
      Enum.reduce([{@west, {-1, 0}}, {@east, {1, 0}}, {@south, {0, -1}}, {@north, {0, 1}}], [], fn
        {bit, {dx, dy}}, acc ->
          nx = x + dx
          ny = y + dy

          if band(bits, bit) != 0 and in_bounds?(nx, ny, size) and Map.get(grid, {nx, ny}, 0) == 0 do
            [bit | acc]
          else
            acc
          end
      end)
      |> Enum.reverse()

    outs =
      if length(outs) >= 3 do
        List.delete_at(outs, :rand.uniform(length(outs)) - 1)
      else
        outs
      end

    Enum.reduce(outs, 0, &bor/2)
  end

  defp in_bounds?(x, y, size), do: x >= 0 and x < size and y >= 0 and y < size

  # LPC create_maze 里的顺序是 W → E → N → S，保持一致（只影响 newpath 入队顺序）。
  defp link_all(x, y, out, size, grid) do
    [{@west, {-1, 0}}, {@east, {1, 0}}, {@north, {0, 1}}, {@south, {0, -1}}]
    |> Enum.reduce({grid, []}, fn {bit, {dx, dy}}, {grid, pending} ->
      if band(out, bit) == 0 do
        {grid, pending}
      else
        link(x, y, dx, dy, bit, size, {grid, pending})
      end
    end)
  end

  # LPC `link_to_*`：越界或目标已连通则什么都不做；否则双向置位并入队。
  defp link(x, y, dx, dy, bit, size, {grid, pending}) do
    {tx, ty} = {x + dx, y + dy}

    if in_bounds?(tx, ty, size) and Map.get(grid, {tx, ty}, 0) == 0 do
      grid =
        grid
        |> Map.update({x, y}, bit, &bor(&1, bit))
        |> Map.put({tx, ty}, opposite_bit(bit))

      {grid, pending ++ [{tx, ty}]}
    else
      {grid, pending}
    end
  end

  defp opposite_bit(@west), do: @east
  defp opposite_bit(@east), do: @west
  defp opposite_bit(@north), do: @south
  defp opposite_bit(@south), do: @north

  # LPC create_maze 收尾的 switch：出口取「入口对面那一侧」上已连通的格。
  defp valid_leaves(size, entry_dir, grid) do
    coords =
      case entry_dir do
        "west" -> for y <- 0..(size - 1), do: {size - 1, y}
        "east" -> for y <- 0..(size - 1), do: {0, y}
        "south" -> for x <- 0..(size - 1), do: {x, size - 1}
        "north" -> for x <- 0..(size - 1), do: {x, 0}
      end

    Enum.filter(coords, fn coords -> Map.get(grid, coords, 0) != 0 end)
  end

  # LPC 收尾：给出口格补上朝外的那个 bit（该 bit 的坐标越界，随后被
  # `query_maze_room` 的 `exits/<reverse_dir>` 覆盖成 `<maze>/exit`）。
  defp open_leave(grid, "south", leave), do: Map.update(grid, leave, @north, &bor(&1, @north))
  defp open_leave(grid, "north", leave), do: Map.update(grid, leave, @south, &bor(&1, @south))
  defp open_leave(grid, "west", leave), do: Map.update(grid, leave, @east, &bor(&1, @east))
  defp open_leave(grid, "east", leave), do: Map.update(grid, leave, @west, &bor(&1, @west))

  @doc """
  LPC `paint_vrm_map/0` 的文本部分（不写文件）。

  `#` 普通格、`x` 入口/出口格、`--` 横向连通、`|` 纵向连通。
  行序与 LPC 一致：从 `y = size - 1` 往下画（北在上）。
  """
  def map_text(%__MODULE__{size: size, grid: grid, enter: enter, leave: leave}) do
    (size - 1)..0//-1
    |> Enum.map_join("", fn y ->
      row =
        0..(size - 1)
        |> Enum.map_join("", fn x ->
          mark = if {x, y} == enter or {x, y} == leave, do: "x", else: "#"
          east = if band(Map.get(grid, {x, y}, 0), @east) != 0, do: "--", else: "  "
          mark <> east
        end)

      under =
        0..(size - 1)
        |> Enum.map_join("", fn x ->
          if band(Map.get(grid, {x, y}, 0), @south) != 0, do: "|  ", else: "   "
        end)

      "       " <> row <> "\n       " <> under <> "\n"
    end)
  end

  # ------------------------------------------------------------------
  # 房间 id
  # ------------------------------------------------------------------

  @doc "迷宫内部房间 / 入口 / 出口的房间 id。"
  def room_id(maze_id, coords), do: @prefix <> maze_id <> ":" <> coord_key(coords)

  def coord_key(:entry), do: "entry"
  def coord_key(:exit), do: "exit"
  def coord_key({x, y}), do: "#{x}-#{y}"

  @doc "该字符串是否（语法上）是虚拟迷宫房间 id。纯字符串判定，不查缓存。"
  def room_id?(room_id) when is_binary(room_id), do: match?({:ok, _, _}, parse_room_id(room_id))
  def room_id?(_), do: false

  @doc """
  解析 `maze:<zone>:<key>:<coord>` → `{:ok, "<zone>:<key>", coords}`。

  迷宫 id 自身可以含 `:`（与 `Kantele.World.Area` 的 `area:` 同构），
  所以按「最后一段是坐标」从右往左切。
  """
  def parse_room_id(@prefix <> rest) do
    case String.split(rest, ":") do
      parts when length(parts) >= 2 ->
        {maze_parts, [coord]} = Enum.split(parts, -1)

        with {:ok, coords} <- parse_coord(coord) do
          {:ok, Enum.join(maze_parts, ":"), coords}
        end

      _ ->
        :error
    end
  end

  def parse_room_id(_), do: :error

  defp parse_coord("entry"), do: {:ok, :entry}
  defp parse_coord("exit"), do: {:ok, :exit}

  defp parse_coord(coord) do
    case String.split(coord, "-") do
      [x, y] ->
        with {nx, ""} <- Integer.parse(x),
             {ny, ""} <- Integer.parse(y) do
          {:ok, {nx, ny}}
        else
          _ -> :error
        end

      _ ->
        :error
    end
  end

  # ------------------------------------------------------------------
  # 虚拟房间构造（LPC query_maze_room）
  # ------------------------------------------------------------------

  @doc """
  把迷宫定义 + 坐标还原成 `%Kantele.World.Room{}`（LPC `query_maze_room/1`）。
  """
  def virtual_room(%__MODULE__{} = maze, coords) do
    base = %Room{
      id: room_id(maze.id, coords),
      key: "#{maze.key}:#{coord_key(coords)}",
      zone_id: maze.zone_id,
      # 不是 ZoneCache.mini_map 里的房间；x/y/z 留空，与 A2 area 格一致，
      # `look` 的小地图会跳过它。
      x: nil,
      y: nil,
      z: nil,
      flags: room_flags(maze),
      exits: room_exits(maze, coords),
      state: room_state(maze, coords)
    }

    %{base | name: room_name(maze, coords), description: room_description(maze, coords)}
  end

  defp room_flags(%__MODULE__{outdoors: true}), do: ["outdoors"]
  defp room_flags(_maze), do: []

  defp room_name(maze, :entry), do: maze.entry_short
  defp room_name(maze, :exit), do: maze.exit_short
  defp room_name(maze, _coords), do: maze.room_short

  defp room_description(maze, :entry), do: maze.entry_description
  defp room_description(maze, :exit), do: maze.exit_description
  defp room_description(maze, _coords), do: Enum.random(maze.room_descriptions)

  # LPC 给每个迷宫房间 `ob->set("maze_room", 1)`；内部房间另有
  # `ob->set("zone", (["x":x,"y":y]))` 与 `extra_info` 的逐项 `ob->set(key, value)`。
  defp room_state(maze, :entry), do: extra_state(maze, nil)
  defp room_state(maze, :exit), do: extra_state(maze, nil)
  defp room_state(maze, {x, y}), do: extra_state(maze, %{"x" => x, "y" => y})

  defp extra_state(maze, zone_coords) do
    state = Map.put(maze.extra_info, "maze_room", 1)
    if zone_coords, do: Map.put(state, "zone", zone_coords), else: state
  end

  # LPC `query_maze_room` 的入口/出口分支：一条连外部房间、一条连迷宫内部格。
  defp room_exits(maze, :entry) do
    room_id = room_id(maze.id, :entry)

    [
      exit(room_id, maze.link_entry_dir, maze.link_entry_room),
      exit(room_id, reverse_dir(maze.entry_dir), room_id(maze.id, maze.enter))
    ]
  end

  defp room_exits(maze, :exit) do
    room_id = room_id(maze.id, :exit)

    [
      exit(room_id, maze.link_exit_dir, maze.link_exit_room),
      exit(room_id, maze.entry_dir, room_id(maze.id, maze.leave))
    ]
  end

  defp room_exits(maze, {x, y} = coords) do
    room_id = room_id(maze.id, coords)
    bits = Map.get(maze.grid, coords, 0)

    @exit_dirs
    |> Enum.flat_map(fn {name, bit, {dx, dy}} ->
      if band(bits, bit) != 0 do
        [exit(room_id, name, room_id(maze.id, {x + dx, y + dy}))]
      else
        []
      end
    end)
    # LPC 先按 bitmask 设出口，再用入口/出口覆盖同名方向 —— 顺序不能反。
    |> override_exit(maze, room_id, {x, y} == maze.enter, maze.entry_dir, :entry)
    |> override_exit(maze, room_id, {x, y} == maze.leave, reverse_dir(maze.entry_dir), :exit)
  end

  defp override_exit(exits, _maze, _room_id, false, _dir, _target), do: exits

  defp override_exit(exits, maze, room_id, true, dir, target) do
    [exit(room_id, dir, room_id(maze.id, target)) | Enum.reject(exits, &(&1.exit_name == dir))]
  end

  defp exit(room_id, name, target) do
    %Exit{id: "#{room_id}:#{name}", exit_name: name, start_room_id: room_id, end_room_id: target}
  end

  # ------------------------------------------------------------------
  # 按需启动
  # ------------------------------------------------------------------

  @doc """
  确保某个虚拟迷宫房间已启动（LPC `VIRTUAL_D::compile_object` 的等价动作）。

  与 `Kantele.World.Area.ensure_room_started/1` 同一套做法：先查 `:global`
  注册名，未启动则在本区 `RoomSupervisor` 下起一个 `Kantele.World.Room`。
  """
  def ensure_room_started(room_id) when is_binary(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        {:ok, pid}

      _ ->
        with {:ok, maze, coords} <- lookup(room_id) do
          start_room(virtual_room(maze, coords))
        end
    end
  end

  def ensure_room_started(_), do: {:error, :invalid_room_id}

  defp start_room(room) do
    config = %{
      supervisor_name: Kalevala.World.RoomSupervisor.global_name(room.zone_id),
      callback_module: Kantele.World.Room
    }

    try do
      case Kalevala.World.start_room(room, [], config) do
        {:ok, pid} -> {:ok, pid}
        {:error, {:already_started, pid}} -> {:ok, pid}
        {:error, reason} -> {:error, reason}
      end
    catch
      :exit, reason -> {:error, reason}
    end
  end

  @doc "按房间 id 找到所属迷宫定义与坐标（不启动房间）。"
  def lookup(room_id) when is_binary(room_id) do
    with {:ok, maze_id, coords} <- parse_room_id(room_id),
         {:ok, zone} <- safe_zone_get(zone_id_of(maze_id)),
         %__MODULE__{} = maze <- Enum.find(mazes(zone), &(&1.id == maze_id)) do
      {:ok, maze, coords}
    else
      _ -> {:error, :not_found}
    end
  end

  def lookup(_), do: {:error, :not_found}

  defp zone_id_of(maze_id), do: maze_id |> String.split(":") |> hd()

  defp mazes(zone) when is_map(zone), do: Map.get(zone, :virtual_mazes) || []
  defp mazes(_), do: []

  # 测试/脚本里可能没起 ZoneCache；ETS 表不存在时 `:ets.lookup` 抛 ArgumentError。
  defp safe_zone_get(zone_id) do
    ZoneCache.get(zone_id)
  rescue
    _ -> {:error, :not_found}
  end
end
