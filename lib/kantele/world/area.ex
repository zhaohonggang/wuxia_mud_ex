defmodule Kantele.World.Area do
  @moduledoc """
  坐标区域（LPC `inherit AREA` 的一张坐标地图）。

  对应 LPC：
  - `mudcore/inherit/area/area.c`（is_area / set_loads / reset / setup）
  - `mudcore/inherit/area/map.c`（check_scope / move_in / move_out / query_inventory /
    set_area_exit / set_area_detail / query_area_detail）
  - `mudcore/system/kernel/simul_efun/area.c`（area_move / area_move_side / area_environment）

  A1（数据基础）：Area 结构 + 纯网格函数（坐标校验、格内对象增删、loads、detail、area_exit）
  + 入口传送门数据。

  A2（移动与坐标）：每个**有人的格**按需注册成一个普通 Kalevala Room
  （`area:<area_id>:<x>:<y>`），因此 `look`/`get` 的目标查找、房间订阅与广播
  天然就是「同格可见」，等价于 LPC 重写的 `present()`；玩家身上的 `area_info`
  四字段落在 `meta.env[:area_info]`（LPC `set("area_info/x_axis", ...)` 的属性仓库），
  随既有 `character_metadata.env` 列存档/恢复。

  ## 与 Room.x/y/z 的区别
  Room 的 x/y/z 是房间在世界地图上的**展示坐标**（UCL `rooms "x" { x = 1 y = 3 }`）；
  Area 的坐标是**单对象内部网格格**（一张 100×100 的地图是一个对象，玩家站在某格）。
  两者概念不同，不可复用。

  ## 格数据结构（对齐 LPC `area[y][x]` mapping）
  `%Area.cell{objects: [对象 id], loads: %{文件 => 数量}, detail: %{标题 => 正文}, area_exit: nil | %{...}}`
  """

  alias Kantele.World.ZoneCache

  import Bitwise

  defstruct [
    :id,
    :name,
    :x_size,
    :y_size,
    :no_fight,
    # A5：`area` 命令展示的静态全图（对应 LPC 预生成的 <area>.ansi 文件）
    :map_ansi,
    # %{{x, y} => %__MODULE__.Cell{}}
    cells: %{},
    # 入口传送门：%{room_id, exit_name, area_id, x_axis, y_axis}
    portals: []
  ]

  defmodule Cell do
    @moduledoc "LPC `area[y][x]` 的一格，字段对齐 map.c 的 mapping 键。"
    defstruct objects: [], loads: %{}, detail: %{}, data: %{}, area_exit: nil
  end

  @doc "构造一张空地图（按 x_size×y_size 初始化所有格）。"
  def new(opts) when is_list(opts), do: new(Map.new(opts))

  def new(opts) when is_map(opts) do
    x_size = Map.get(opts, :x_size, 0)
    y_size = Map.get(opts, :y_size, 0)

    cells =
      for y <- 0..(y_size - 1), x <- 0..(x_size - 1), into: %{} do
        {{x, y}, %Cell{}}
      end

    %__MODULE__{
      id: Map.get(opts, :id),
      name: Map.get(opts, :name),
      x_size: x_size,
      y_size: y_size,
      no_fight: Map.get(opts, :no_fight, false),
      map_ansi: Map.get(opts, :map_ansi),
      cells: cells,
      portals: Map.get(opts, :portals, [])
    }
  end

  @doc "LPC `check_scope(x, y)`：坐标是否在地图范围内。"
  def check_scope(%__MODULE__{x_size: xs, y_size: ys}, x, y)
      when is_integer(x) and is_integer(y) do
    x >= 0 and y >= 0 and x < xs and y < ys
  end

  def check_scope(_area, _x, _y), do: false

  @doc "LPC `query_inventory(x, y)`：该格的对象 id 列表（越界返回 []）。"
  def query_inventory(%__MODULE__{} = area, x, y) do
    case cell(area, x, y) do
      %Cell{objects: objects} -> objects
      nil -> []
    end
  end

  @doc "LPC `query_loaded(x, y)`：该格的 loads 映射。"
  def query_loads(%__MODULE__{} = area, x, y) do
    case cell(area, x, y) do
      %Cell{loads: loads} -> loads
      nil -> %{}
    end
  end

  @doc "LPC `set_loads(x, y, filename, amount)`：设置某格要载入的对象档与数量。"
  def set_loads(%__MODULE__{} = area, x, y, filename, amount)
      when amount > 0 do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      {:ok, put_in(area.cells[{x, y}], %{c | loads: Map.put(c.loads, filename, amount)})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  def set_loads(_area, _x, _y, _filename, _amount), do: {:error, :invalid}

  @doc "LPC `move_in(x, y, ob)`：把对象 id 加入该格（已在格中则幂等返回）。"
  def move_in(%__MODULE__{} = area, x, y, object_id) do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      objects = if object_id in c.objects, do: c.objects, else: [object_id | c.objects]
      {:ok, put_in(area.cells[{x, y}], %{c | objects: objects})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  @doc "LPC `move_out(x, y, ob)`：把对象 id 从该格移出（不在格中则幂等返回）。"
  def move_out(%__MODULE__{} = area, x, y, object_id) do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      {:ok, put_in(area.cells[{x, y}], %{c | objects: List.delete(c.objects, object_id)})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  @doc "LPC `set_area_detail(x, y, title, detail)`：设置某格的描述。"
  def set_detail(%__MODULE__{} = area, x, y, title, detail) do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      {:ok, put_in(area.cells[{x, y}], %{c | detail: Map.put(c.detail, title, detail)})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  @doc "LPC `query_area_detail(x, y)`：取某格描述映射。"
  def query_detail(%__MODULE__{} = area, x, y) do
    case cell(area, x, y) do
      %Cell{detail: detail} -> detail
      nil -> %{}
    end
  end

  @doc "LPC `set_area_exit(x, y, filename, exit_x, exit_y)`：设置格内到另一格的传送门。"
  def set_area_exit(%__MODULE__{} = area, x, y, filename, exit_x, exit_y) do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      exit = %{filename: filename, x_axis: exit_x, y_axis: exit_y}
      {:ok, put_in(area.cells[{x, y}], %{c | area_exit: exit})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  @doc "LPC `query_exits(x, y)` 的 area_exit 部分：格的传送门。"
  def query_area_exit(%__MODULE__{} = area, x, y) do
    case cell(area, x, y) do
      %Cell{area_exit: exit} -> exit
      nil -> nil
    end
  end

  @doc "LPC `area_environment(ob1, ob2)`：两对象是否同地图同格。"
  def area_environment(%__MODULE__{} = area, {x1, y1}, {x2, y2}) do
    check_scope(area, x1, y1) and check_scope(area, x2, y2) and x1 == x2 and y1 == y2
  end

  @doc "按 room_id + exit_name 找入口传送门（A5 命令入口用）。"
  def portal(%__MODULE__{} = area, room_id, exit_name) do
    Enum.find(area.portals, fn p ->
      Map.get(p, :room_id) == room_id and Map.get(p, :exit_name) == exit_name
    end)
  end

  # ---- A2：坐标房间、area_info 与移动 ----

  @directions %{
    "north" => {0, -1},
    "south" => {0, 1},
    "east" => {1, 0},
    "west" => {-1, 0},
    "northeast" => {1, -1},
    "northwest" => {-1, -1},
    "southeast" => {1, 1},
    "southwest" => {-1, 1}
  }

  # LPC `query_exits()` 的固定遍历顺序（西北→北→东北→西南→南→东南→东→西）。
  @direction_order [
    "northwest",
    "north",
    "northeast",
    "southwest",
    "south",
    "southeast",
    "east",
    "west"
  ]

  # map.c 使用的 ANSI 码（mudcore/include/ansi.h）。
  @ansi_bblu "\e[44m"
  @ansi_hik "\e[1;30m"
  @ansi_hiy "\e[1;33m"
  @ansi_hiw "\e[1;37m"
  @ansi_underline "\e[4m"
  @ansi_nor "\e[0m"

  # A6：sa save_ansi / save_html 的地图档目录（对齐 LPC area base_name 旁落盘）。
  @area_map_path "data/area_map"

  # LPC simul_efun/color.c::color_to_html() 的逐字色码表。
  @html_colors [
    {"\e[30m", "<span style=\"color: #000000\">"},
    {"\e[31m", "<span style=\"color: #990000\">"},
    {"\e[32m", "<span style=\"color: #009900\">"},
    {"\e[33m", "<span style=\"color: #999900\">"},
    {"\e[34m", "<span style=\"color: #000099\">"},
    {"\e[35m", "<span style=\"color: #990099\">"},
    {"\e[36m", "<span style=\"color: #669999\">"},
    {"\e[37m", "<span style=\"color: #EEEEEE\">"},
    {"\e[1;30m", "<span style=\"color: #BBBBBB\">"},
    {"\e[1;31m", "<span style=\"color: #FF0000\">"},
    {"\e[1;32m", "<span style=\"color: #00FF00\">"},
    {"\e[1;33m", "<span style=\"color: #FFFF00\">"},
    {"\e[1;34m", "<span style=\"color: #0000FF\">"},
    {"\e[1;35m", "<span style=\"color: #FF00FF\">"},
    {"\e[1;36m", "<span style=\"color: #00FFFF\">"},
    {"\e[1;37m", "<span style=\"color: #FFFFFF\">"},
    {"\e[40m", "<span style=\"background-color: #FFFF00\">"},
    {"\e[41m", "<span style=\"background-color: #990000\">"},
    {"\e[42m", "<span style=\"background-color: #009900\">"},
    {"\e[43m", "<span style=\"background-color: #999900\">"},
    {"\e[44m", "<span style=\"background-color: #000099\">"},
    {"\e[45m", "<span style=\"background-color: #990099\">"},
    {"\e[46m", "<span style=\"background-color: #669999\">"},
    {"\e[47m", "<span style=\"background-color: #EEEEEE\">"},
    {"\e[0m", "</span>"},
    {"\e[4m", "<span>"},
    {"\e[5m", "<span>"},
    {"\e[7m", "<span>"}
  ]

  @doc "LPC `default_dirs` 的方向增量（含八向）。"
  def direction_delta(dir) when is_binary(dir), do: Map.get(@directions, dir)
  def direction_delta(_), do: nil

  @doc "格对应的 Kalevala room id；一个格 = 一个普通 Room 进程（按需启动）。"
  def room_id(area_id, x, y) when is_binary(area_id), do: "area:#{area_id}:#{x}:#{y}"

  @doc "room id 是否属于 area 坐标房间。"
  def room_id?(room_id) when is_binary(room_id),
    do: match?({:ok, _, _, _}, parse_room_id(room_id))

  def room_id?(_), do: false

  @doc "解析 `area:<area_id>:<x>:<y>`；area_id 自身可含 `:`（如 `city:world`）。"
  def parse_room_id("area:" <> rest) when is_binary(rest) do
    parts = String.split(rest, ":")

    case Enum.split(parts, -2) do
      {area_parts, [x, y]} when area_parts != [] ->
        case {Integer.parse(x), Integer.parse(y)} do
          {{nx, ""}, {ny, ""}} -> {:ok, Enum.join(area_parts, ":"), nx, ny}
          _ -> :error
        end

      _ ->
        :error
    end
  end

  def parse_room_id(_), do: :error

  @doc "LPC `query_exits(x, y)`：八向中可通行的方向出口。"
  def exits(area, x, y), do: exits(area, x, y, %{})

  def exits(%__MODULE__{} = area, x, y, opts) when is_map(opts) do
    room_id = room_id(area.id, x, y)

    @direction_order
    |> Enum.map(fn dir ->
      {dx, dy} = Map.fetch!(@directions, dir)
      nx = x + dx
      ny = y + dy

      if is_move(area, nx, ny, opts) do
        %Kalevala.World.Exit{
          id: "#{room_id}:#{dir}",
          exit_name: dir,
          start_room_id: room_id,
          end_room_id: room_id(area.id, nx, ny)
        }
      end
    end)
    |> Enum.reject(&is_nil/1)
  end

  @doc "LPC `moveObject(ob, dir)` 的坐标换算；越界/障碍/未知方向返回错误。"
  def move_coords(area, x, y, dir), do: move_coords(area, x, y, dir, %{})

  def move_coords(%__MODULE__{} = area, x, y, dir, opts) when is_map(opts) do
    case direction_delta(dir) do
      {dx, dy} ->
        nx = x + dx
        ny = y + dy

        if is_move(area, nx, ny, opts),
          do: {:ok, nx, ny},
          else: {:error, :out_of_scope}

      nil ->
        {:error, :bad_direction}
    end
  end

  @doc """
  LPC `is_move(x, y)`：坐标可通行。

  `opts.map_through` 对应 LPC  wizard `option/map_through`，穿墙模式越过 block 检查。
  """
  def is_move(%__MODULE__{} = area, x, y, opts \\ %{}) when is_map(opts) do
    cond do
      area_option_truthy?(opts, :map_through) -> true
      not check_scope(area, x, y) -> false
      true -> not area_option_truthy?(cell_data(area, x, y), "block")
    end
  end

  @doc """
  LPC `query_exits(x, y, option)`：八向文字出口表。

  `formatted? = true` 返回 `北(\e[1;30mn\e[0m)` 形式，对应 `map.c:528-557`。
  """
  def query_exits(area, x, y, formatted? \\ false, opts \\ %{})

  def query_exits(%__MODULE__{} = area, x, y, formatted?, opts) when is_map(opts) do
    labels = %{
      "northwest" => {"西北", "nw"},
      "north" => {"北", "n"},
      "northeast" => {"東北", "ne"},
      "southwest" => {"西南", "sw"},
      "south" => {"南", "s"},
      "southeast" => {"東南", "se"},
      "east" => {"東", "e"},
      "west" => {"西", "w"}
    }

    @direction_order
    |> Enum.flat_map(fn dir ->
      {dx, dy} = Map.fetch!(@directions, dir)
      nx = x + dx
      ny = y + dy

      if is_move(area, nx, ny, opts) do
        {label, short} = Map.fetch!(labels, dir)

        if formatted? do
          ["#{label}(#{@ansi_hik}#{short}#{@ansi_nor})"]
        else
          [dir]
        end
      else
        []
      end
    end)
  end

  @doc "LPC `show_area(x, y, type)`：按角色 option 生成 11×38 即时地图。"
  def show_area(area, x, y, type \\ 0, opts \\ %{})

  def show_area(%__MODULE__{} = area, x, y, type, opts) when is_integer(type) and is_map(opts) do
    y_size = area.y_size
    x_size = area.x_size

    y_start =
      cond do
        y <= 5 or y_size <= 11 -> 0
        y >= y_size - 6 -> y_size - 11
        true -> y - 5
      end

    x_start =
      cond do
        x <= 19 or x_size <= 38 -> 0
        x >= x_size - 19 -> x_size - 38
        true -> x - 19
      end

    short = query_data(area, x, y, "short")
    base_name = area.name || ""
    display_name = base_name <> if is_binary(short) and short != "", do: " - #{short}", else: ""
    safe? = area_option_truthy?(cell_data(area, x, y), "no_fight") or area.no_fight == true
    zone_label = if safe?, do: "安全区", else: "戰鬥區"

    header =
      @ansi_bblu <>
        "╲" <>
        @ansi_underline <>
        " " <>
        String.pad_trailing(display_name, 59) <>
        " " <>
        zone_label <>
        " (#{pad_coord(x)},#{pad_coord(y)}) " <>
        @ansi_nor <>
        @ansi_bblu <> "╱\n" <> @ansi_nor

    body =
      y_start..(y_start + 10)
      |> Enum.filter(&(&1 < y_size))
      |> Enum.map_join("", fn row ->
        cells =
          x_start..(x_start + 37)
          |> Enum.filter(&(&1 < x_size))
          |> Enum.map_join("", fn col -> cell_icon(area, col, row, x, y, type, opts) end)

        @ansi_bblu <> " |" <> @ansi_nor <> cells <> @ansi_bblu <> "| " <> @ansi_nor <> "\n"
      end)

    footer = @ansi_bblu <> "╱" <> String.duplicate("￣", 39) <> "╲" <> @ansi_nor

    header <> body <> footer
  end

  @doc "LPC `do_look()` 根据 option 计算出的地图 type 位掩码。"
  def map_type(opts \\ %{}) when is_map(opts) do
    type = if area_option_truthy?(opts, :map_unfreeze), do: 1, else: 0
    type = if area_option_truthy?(opts, :map_obj_icon_hidden), do: type, else: type ||| 2
    type = if area_option_truthy?(opts, :map_block), do: type ||| 4, else: type
    if area_option_truthy?(opts, :map_build), do: type ||| 8, else: type
  end

  @doc "LPC `do_look()` 的完整区域文本（长描述/出口/对象/即时地图）。"
  def look_text(%__MODULE__{} = area, x, y, opts \\ %{}) when is_map(opts) do
    long =
      if area_option_truthy?(opts, :map_long_hidden) do
        ""
      else
        text = query_data(area, x, y, "long") || query_data(area, x, y, "description")
        if is_binary(text) and text != "", do: text <> "\n", else: ""
      end

    exits_text =
      if area_option_truthy?(opts, :map_exits_hidden) do
        ""
      else
        case query_exits(area, x, y, true, opts) do
          [] -> "这里沒有任何出口。\n"
          exits -> "这里的出口有 " <> Enum.join(exits, "、") <> "。\n"
        end
      end

    objects_text =
      if area_option_truthy?(opts, :map_obj_hidden), do: "", else: show_objects(area, x, y)

    map =
      if area_option_truthy?(opts, :map_hidden),
        do: "",
        else: show_area(area, x, y, map_type(opts), opts)

    long <> exits_text <> objects_text <> map
  end

  @doc "LPC `show_objects(x, y)`：格内对象列表（EX 对象以 id 作 short）。"
  def show_objects(%__MODULE__{} = area, x, y) do
    query_inventory(area, x, y)
    |> Enum.map(fn object_id -> "  #{object_id}\n" end)
    |> Enum.join()
  end

  @doc """
  读取角色（或 meta）身上的 `area_info` 四字段。

  LPC 用 `me->query("area_info/x_axis")`；ex 统一落在 `meta.env[:area_info]`，
  同时兼容从 JSONB 恢复的 string key，避免旧档/手工数据读不到。
  """
  def area_info(%{meta: meta}) when is_map(meta), do: area_info(meta)

  def area_info(meta) when is_map(meta) do
    case raw_area_info(meta) do
      %{} = raw ->
        info = %{
          area_id: info_get(raw, :area_id),
          x_axis: info_get(raw, :x_axis),
          y_axis: info_get(raw, :y_axis),
          x_axis_old: info_get(raw, :x_axis_old),
          y_axis_old: info_get(raw, :y_axis_old)
        }

        if is_binary(info.area_id) and is_integer(info.x_axis) and is_integer(info.y_axis),
          do: info,
          else: nil

      _ ->
        nil
    end
  end

  def area_info(_), do: nil

  @doc "写入 `area_info`；`x_axis_old/y_axis_old` 按 LPC `area_move` 同步为当前格。"
  def put_area_info(%{meta: meta} = character, area_id, x, y) when is_map(meta) do
    %{character | meta: put_area_info(meta, area_id, x, y)}
  end

  def put_area_info(meta, area_id, x, y) when is_map(meta) do
    env = Map.get(meta, :env) || %{}
    info = %{area_id: area_id, x_axis: x, y_axis: y, x_axis_old: x, y_axis_old: y}
    %{meta | env: Map.put(env, :area_info, info)}
  end

  @doc "离开 area 时删除 `area_info`（LPC `feature/move.c` 的 `me->delete`）。"
  def delete_area_info(%{meta: meta} = character) when is_map(meta) do
    %{character | meta: delete_area_info(meta)}
  end

  def delete_area_info(meta) when is_map(meta) do
    env = Map.get(meta, :env) || %{}
    %{meta | env: env |> Map.delete(:area_info) |> Map.delete("area_info")}
  end

  @doc """
  按 from/to room id 同步 `area_info`：进 area 写四字段，area 内换格更新，
  离开 area 删除。供 `MoveEvent.commit/2` 与 `Teleport.teleport/2` 共用。
  """
  def sync_area_info(character, from_room_id, to_room_id) when is_map(character) do
    cond do
      match?({:ok, _, _, _}, parse_room_id(to_room_id)) ->
        {:ok, area_id, x, y} = parse_room_id(to_room_id)
        put_area_info(character, area_id, x, y)

      match?({:ok, _, _, _}, parse_room_id(from_room_id)) ->
        delete_area_info(character)

      true ->
        character
    end
  end

  @doc "LPC `area_move(area, who, x, y)` 的 ex 形态：返回目标格 room id + 已写 area_info 的对象。"
  def area_move(target, %__MODULE__{} = area, x, y) when is_map(target) do
    if check_scope(area, x, y) do
      {:ok, room_id(area.id, x, y), put_area_info(target, area.id, x, y)}
    else
      {:error, :out_of_scope}
    end
  end

  @doc "LPC `area_move_side(who, me)`：把 who 放到 me 的同格。"
  def area_move_side(target, reference) when is_map(target) and is_map(reference) do
    case area_info(reference) do
      %{area_id: area_id, x_axis: x, y_axis: y} ->
        {:ok, room_id(area_id, x, y), put_area_info(target, area_id, x, y)}

      nil ->
        :error
    end
  end

  @doc """
  LPC `tell_area(area, x, y, str, exclude)`：只发给指定格的 occupants。

  LPC 用 `area->query_inventory(x, y)` 取同格对象再 `message("tell_area", ...)`；
  ex 的每个格已是普通 Room，订阅频道为 `rooms:<cell room id>`，所以这里直接复用
  `Room.tell_room/3` 的 `{:room_message, text}` 投递链，天然不会串到相邻格。

  `exclude` 接受 pid、`%{pid: pid}` / `%Kalevala.Character{}` 或它们的列表，
  对应 LPC 的 `object *exclude`。
  """
  def tell_area(area, x, y, text, exclude \\ [])

  def tell_area(%__MODULE__{} = area, x, y, text, exclude)
      when is_integer(x) and is_integer(y) and is_binary(text) do
    if check_scope(area, x, y) do
      tell_cell(room_id(area.id, x, y), text, exclude)
    else
      :ok
    end
  end

  def tell_area(area_id, x, y, text, exclude)
      when is_binary(area_id) and is_integer(x) and is_integer(y) and is_binary(text) do
    tell_cell(room_id(area_id, x, y), text, exclude)
  end

  @doc "按角色 `area_info` 向其所处格广播（LPC 调用方常先 query area_info/x_axis）。"
  def tell_area(character, text, exclude \\ [])

  def tell_area(character, text, exclude) when is_map(character) and is_binary(text) do
    case area_info(character) do
      %{area_id: area_id, x_axis: x, y_axis: y} ->
        tell_area(area_id, x, y, text, exclude)

      nil ->
        :ok
    end
  end

  @doc """
  构造某格的虚拟 Room（真实 Room 结构，复用全部 look/get/广播回调）。

  A4 消费点接线：
  - `detail["long"]` 对应 LPC `query_data(x, y, "long")`（look 的长描述）；
  - 其余 detail 条目映射成 Room `item_desc`，使 `look <标题>` 走通用
    `Room.LookEvent` 的 `item_desc_entry/2`，等价 LPC `query_area_detail_arug`；
  - `no_fight` 同时写 flags（命令侧 `room_flags/1`、`Room.flag?/2`）与
    `state["no_fight"]`（技能侧 `get_state_by_id/2`），覆盖 LPC
    `environment(me)->query("no_fight")` 的两条消费通道。
  """
  def virtual_room(%__MODULE__{} = area, x, y) when is_integer(x) and is_integer(y) do
    detail = query_detail(area, x, y)

    detail_text =
      detail_value(detail, "long") || detail_value(detail, :long) ||
        detail_value(detail, "description") || detail_value(detail, :description) ||
        detail |> Map.values() |> Enum.find(&is_binary/1)

    description = detail_text || "这里是一张坐标地图上的格子（#{x}, #{y}）。"

    item_desc =
      detail
      |> Enum.reject(fn {key, _value} ->
        key in ["long", :long, "description", :description]
      end)
      |> Enum.into(%{}, fn {key, value} ->
        {to_string(key), value}
      end)

    state = %{"is_area" => true}
    state = if area.no_fight, do: Map.put(state, "no_fight", true), else: state
    flags = if area.no_fight, do: ["no_fight"], else: []

    %Kantele.World.Room{
      id: room_id(area.id, x, y),
      key: "#{area.id}:#{x}:#{y}",
      zone_id: area_id_zone(area.id),
      name: "#{area.name}（#{x}, #{y}）",
      description: description,
      # 不是 ZoneCache.mini_map 里的房间；x/y/z 留空，LookEvent 会跳过小地图。
      x: nil,
      y: nil,
      z: nil,
      exits: exits(area, x, y),
      flags: flags,
      item_desc: item_desc,
      state: state
    }
  end

  # ---- A5：命令入口所需的格数据读写与运行期刷新 ----

  @doc "LPC `query_data(x, y, type)`：格的其它属性（icon/short/long/block 等）。"
  def query_data(%__MODULE__{} = area, x, y, key) do
    case cell(area, x, y) do
      %Cell{data: data} -> Map.get(data, to_string(key))
      nil -> nil
    end
  end

  @doc "LPC `set_data(x, y, type, value)`。"
  def set_data(%__MODULE__{} = area, x, y, key, value) do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      data = Map.put(c.data, to_string(key), value)
      {:ok, put_in(area.cells[{x, y}], %{c | data: data})}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  @doc "LPC `delete_data(x, y, type)`；同时兼容 detail/loads/area_exit 三种专用集。"
  def delete_data(%__MODULE__{} = area, x, y, key) do
    with true <- check_scope(area, x, y),
         %Cell{} = c <- cell(area, x, y) do
      key = to_string(key)

      # LPC `sa loads delete` 走 `del_loads()`（整表清空），`sa detail delete`
      # 同理删掉整个 detail 映射；其它 type 才是按名字删一个 data 键。
      updated = %{
        c
        | data: Map.delete(c.data, key),
          detail: if(key == "detail", do: %{}, else: Map.delete(c.detail, key)),
          loads: if(key == "loads", do: %{}, else: Map.delete(c.loads, key)),
          area_exit: if(key == "area_exit", do: nil, else: c.area_exit)
      }

      {:ok, put_in(area.cells[{x, y}], updated)}
    else
      _ -> {:error, :out_of_scope}
    end
  end

  @doc """
  更新 ZoneCache 中的 area 结构（`sa` 管理命令的写入口）。

  `fun` 接收 `%Area{}` 并返回 `{:ok, new_area}`；成功后同步刷新 ZoneCache，
  使后续 `find_by_room_id/1` 与格 Room 预览读到同一份数据。
  """
  def update_area(area_id, fun)
      when is_binary(area_id) and is_function(fun, 1) do
    zone_id = area_id |> String.split(":") |> hd()

    with {:ok, zone} <- ZoneCache.get(zone_id),
         areas when is_list(areas) <- Map.get(zone, :areas, []),
         %__MODULE__{} = area <- Enum.find(areas, &(&1.id == area_id)),
         {:ok, %__MODULE__{} = updated} <- fun.(area) do
      new_areas = Enum.map(areas, fn a -> if a.id == area_id, do: updated, else: a end)
      :ok = ZoneCache.put(zone.id, %{zone | areas: new_areas})
      {:ok, updated}
    else
      _ -> {:error, :not_found}
    end
  end

  def update_area(_, _), do: {:error, :invalid}

  @doc "把已更新的 area 格数据同步到运行中的格 Room（仅改展示字段，不动私有状态）。"
  def refresh_room(%__MODULE__{} = area, x, y) do
    room_id = room_id(area.id, x, y)
    preview = virtual_room(area, x, y)

    Kantele.World.Room.update_data(room_id, fn current ->
      current
      |> Map.put(:description, preview.description)
      |> Map.put(:item_desc, preview.item_desc)
      |> Map.put(:flags, preview.flags)
      |> Map.put(:state, Map.merge(current.state || %{}, preview.state))
      |> Map.put(:exits, preview.exits)
    end)
  end

  @doc "`area` 命令展示的全图文本；无静态地图档时返回 nil。"
  def map_text(%__MODULE__{} = area) do
    case area.map_ansi do
      text when is_binary(text) and text != "" -> text
      _ -> nil
    end
  end

  # ---- A6：执行期落盘（map.c::save / map_ansi_save / map_html_save） ----

  @doc "把 area 的持久格数据序列化成 UCL overlay（LPC `save()` 去掉 objects/loaded）。"
  def to_ucl(%__MODULE__{} = area) do
    key = area_key(area.id)
    portals = Enum.map_join(area.portals, ", ", &portal_ucl/1)
    cells = Enum.map_join(persistent_cells(area), ",\n", &cell_ucl/1)

    lines = [
      "  areas \"#{escape_ucl(key)}\" {",
      "    name_code = \"#{b64(area.name || "")}\"",
      "    x_axis_size = #{area.x_size}",
      "    y_axis_size = #{area.y_size}",
      "    no_fight = \"#{if area.no_fight, do: "true", else: "false"}\""
    ]

    lines =
      if is_binary(area.map_ansi),
        do: lines ++ ["    map_ansi_code = \"#{b64(area.map_ansi)}\""],
        else: lines

    lines = lines ++ ["    portal = [#{portals}]"]

    lines =
      if cells == "" do
        lines
      else
        lines ++ ["    cells = [", cells, "    ]"]
      end

    (lines ++ ["  }"]) |> Enum.join("\n")
  end

  @doc "把 UCL overlay 的 `cells` 还原进 area（loader 使用）。"
  def restore_cells(%__MODULE__{} = area, cells) when is_list(cells) do
    Enum.reduce(cells, area, fn cell_data, acc ->
      x = int_value(Map.get(cell_data, :x))
      y = int_value(Map.get(cell_data, :y))

      if is_integer(x) and is_integer(y) do
        base = Map.get(acc.cells, {x, y}, %Cell{})

        updated = %{
          base
          | data: decode_value_map(Map.get(cell_data, :data)),
            loads: decode_loads(Map.get(cell_data, :loads)),
            detail: decode_value_map(Map.get(cell_data, :detail)),
            area_exit: decode_area_exit(Map.get(cell_data, :area_exit))
        }

        put_in(acc.cells[{x, y}], updated)
      else
        acc
      end
    end)
  end

  def restore_cells(area, _), do: area

  @doc "LPC `map_ansi_save()`：返回写出的文件路径列表。"
  def map_ansi_save(%__MODULE__{} = area, dir \\ @area_map_path) do
    {left, right} = map_ansi_text(area)
    base = Path.join(dir, area_file_stem(area))
    File.mkdir_p!(dir)

    files =
      if area.x_size <= 49 do
        path = base <> ".ansi"
        :ok = File.write!(path, left)
        [path]
      else
        left_path = base <> "_left.ansi"
        right_path = base <> "_right.ansi"
        :ok = File.write!(left_path, left)
        :ok = File.write!(right_path, right)
        [left_path, right_path]
      end

    {:ok, files}
  end

  @doc "LPC `map_ansi_save()` 的文本部分：宽图按 49 列拆左右两半。"
  def map_ansi_text(%__MODULE__{} = area) do
    {left, right} =
      Enum.reduce(0..(area.y_size - 1), {"", ""}, fn y, {left_acc, right_acc} ->
        {line_left, line_right} =
          Enum.reduce(0..(area.x_size - 1), {"", ""}, fn x, {l, r} ->
            icon =
              case query_data(area, x, y, "icon") do
                text when is_binary(text) -> text
                _ -> "  "
              end

            if x <= 49, do: {l <> icon, r}, else: {l, r <> icon}
          end)

        {left_acc <> line_left <> "\n", right_acc <> line_right <> "\n"}
      end)

    {left, right}
  end

  @doc "LPC `map_html_save()`：返回写出的 HTML 路径。"
  def map_html_save(%__MODULE__{} = area, dir \\ @area_map_path) do
    path = Path.join(dir, area_file_stem(area) <> ".html")
    File.mkdir_p!(dir)
    :ok = File.write!(path, map_html_text(area))
    {:ok, path}
  end

  @doc "LPC `map_html_save()` 的 HTML 文本；色码按 `color_to_html()` 转换。"
  def map_html_text(%__MODULE__{} = area) do
    body =
      Enum.map_join(0..(area.y_size - 1), "", fn y ->
        row =
          Enum.map_join(0..(area.x_size - 1), "", fn x ->
            case query_data(area, x, y, "icon") do
              nil -> "　"
              text -> color_to_html(String.replace(text, "  ", "　"))
            end
          end)

        row <> "<br>\n"
      end)

    [
      "<html>\n",
      "<head>\n",
      "<title>#{escape_html(area.name || "")}</title>\n",
      "</head>\n",
      "<body style=\"background-color: #000\">\n",
      body,
      "\n</body>\n</html>"
    ]
    |> Enum.join()
  end

  @doc "A4：供 `Kantele.World.room_flags/1` 在 Zone.rooms 查不到时回退到 area 格 flags。"
  def flags_for_room(room_id) when is_binary(room_id) do
    case find_by_room_id(room_id) do
      {:ok, %__MODULE__{} = area, x, y} ->
        if check_scope(area, x, y),
          do: Map.get(virtual_room(area, x, y), :flags, []),
          else: []

      _ ->
        []
    end
  end

  def flags_for_room(_), do: []

  # ---- A6：即时地图辅助（map.c / prompt_icon.c） ----

  defp cell_data(%__MODULE__{} = area, x, y) do
    case cell(area, x, y) do
      %Cell{data: data} -> data
      _ -> %{}
    end
  end

  defp pad_coord(value) when is_integer(value), do: String.pad_leading("#{value}", 3)

  defp cell_icon(%__MODULE__{} = area, x, y, px, py, type, _opts) do
    data = cell_data(area, x, y)
    icon = Map.get(data, "icon")

    cond do
      x == px and y == py ->
        if (type &&& 4) == 4, do: @ansi_hiy <> "你" <> @ansi_nor, else: "😃"

      is_nil(icon) and (query_area_exit(area, x, y) != nil or Map.has_key?(data, "room_exit")) ->
        if (type &&& 4) == 4, do: @ansi_hiw <> "◎" <> @ansi_nor, else: "🌀"

      (type &&& 2) == 2 and not area_option_truthy?(data, "nonprompt_icon") and
          query_inventory(area, x, y) != [] ->
        "❔"

      (type &&& 8) == 8 and area_option_truthy?(data, "_BUILDING_") ->
        if area_option_truthy?(data, "_BUILDING_FILE_"), do: icon || "  ", else: "十"

      (type &&& 4) == 4 ->
        if area_option_truthy?(data, "block"), do: "口", else: "  "

      true ->
        if is_binary(icon), do: icon, else: "  "
    end
  end

  defp area_option_truthy?(opts, key) when is_map(opts) do
    value =
      cond do
        Map.has_key?(opts, key) -> Map.get(opts, key)
        Map.has_key?(opts, to_string(key)) -> Map.get(opts, to_string(key))
        true -> nested_option(opts, key)
      end

    truthy_lpc?(value)
  end

  defp area_option_truthy?(_, _), do: false

  defp nested_option(opts, key) do
    nested = Map.get(opts, :option) || Map.get(opts, "option")

    if is_map(nested) do
      cond do
        Map.has_key?(nested, key) -> Map.get(nested, key)
        Map.has_key?(nested, to_string(key)) -> Map.get(nested, to_string(key))
        true -> nil
      end
    else
      nil
    end
  end

  defp truthy_lpc?(value) when value in [nil, false, 0, "0", ""], do: false
  defp truthy_lpc?(_value), do: true

  # ---- A6：UCL overlay 序列化 / 地图档辅助 ----

  defp area_key(area_id) when is_binary(area_id) do
    case String.split(area_id, ":") do
      [_zone | rest] when rest != [] -> Enum.join(rest, ":")
      _ -> area_id
    end
  end

  defp area_file_stem(%__MODULE__{id: id}),
    do: id |> String.replace(":", "_") |> String.replace("/", "_")

  defp b64(value) when is_binary(value), do: "b64:" <> Base.encode64(value)
  defp b64(value), do: "b64:" <> Base.encode64(to_string(value))

  defp unb64("b64:" <> encoded) when is_binary(encoded), do: Base.decode64!(encoded)
  defp unb64(value), do: value

  defp escape_ucl(value) when is_binary(value) do
    value |> String.replace("\\", "\\\\") |> String.replace("\"", "\\\"")
  end

  defp escape_ucl(value), do: escape_ucl(to_string(value))

  defp escape_html(value) when is_binary(value) do
    value
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
  end

  defp portal_ucl(portal) do
    room_id = to_string(Map.get(portal, :room_id, ""))
    exit_name = to_string(Map.get(portal, :exit_name, "enter"))

    "{ room_id = \"#{escape_ucl(room_id)}\" exit_name = \"#{escape_ucl(exit_name)}\" " <>
      "x_axis = #{int_value(Map.get(portal, :x_axis))} y_axis = #{int_value(Map.get(portal, :y_axis))} }"
  end

  defp persistent_cells(%__MODULE__{} = area) do
    area.cells
    |> Enum.reject(fn {_coord, cell} -> empty_cell?(cell) end)
    |> Enum.sort_by(fn {{x, y}, _cell} -> {y, x} end)
  end

  defp empty_cell?(%Cell{} = cell) do
    map_size(cell.data) == 0 and map_size(cell.loads) == 0 and map_size(cell.detail) == 0 and
      is_nil(cell.area_exit)
  end

  defp cell_ucl({{x, y}, %Cell{} = cell}) do
    [
      "      { x = #{x} y = #{y}",
      value_map_ucl(:data, cell.data),
      value_map_ucl(:loads, cell.loads),
      value_map_ucl(:detail, cell.detail),
      area_exit_ucl(cell.area_exit),
      "}"
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" ")
  end

  defp value_map_ucl(_key, map) when map_size(map) == 0, do: nil

  defp value_map_ucl(key, map) do
    entries =
      map
      |> Enum.sort_by(fn {k, _v} -> to_string(k) end)
      |> Enum.map(fn {k, value} ->
        "{ key = \"#{b64(to_string(k))}\" #{encode_ucl_value(value)} }"
      end)
      |> Enum.join(", ")

    "#{key} = [#{entries}]"
  end

  defp area_exit_ucl(nil), do: nil

  defp area_exit_ucl(exit) do
    "area_exit = { filename = \"#{b64(to_string(Map.get(exit, :filename, "")))}\" " <>
      "x_axis = #{int_value(Map.get(exit, :x_axis))} y_axis = #{int_value(Map.get(exit, :y_axis))} }"
  end

  defp encode_ucl_value(value) when is_integer(value), do: "kind = \"int\" int_value = #{value}"

  defp encode_ucl_value(value) when is_boolean(value),
    do: "kind = \"bool\" bool_value = \"#{value}\""

  defp encode_ucl_value(value), do: "kind = \"str\" str_value = \"#{b64(to_string(value))}\""

  defp decode_value_map(nil), do: %{}

  defp decode_value_map(entries) when is_list(entries) do
    Enum.reduce(entries, %{}, fn entry, acc ->
      key = unb64(to_string(Map.get(entry, :key, "")))
      Map.put(acc, key, decode_ucl_value(entry))
    end)
  end

  defp decode_value_map(_), do: %{}

  defp decode_loads(entries) do
    decode_value_map(entries)
    |> Map.new(fn {file, amount} -> {file, int_value(amount)} end)
  end

  defp decode_ucl_value(entry) do
    case Map.get(entry, :kind) do
      "int" -> int_value(Map.get(entry, :int_value))
      "bool" -> Map.get(entry, :bool_value) == "true"
      _ -> unb64(Map.get(entry, :str_value, ""))
    end
  end

  defp decode_area_exit(nil), do: nil

  defp decode_area_exit(exit) when is_map(exit) do
    %{
      filename: unb64(to_string(Map.get(exit, :filename, ""))),
      x_axis: int_value(Map.get(exit, :x_axis)),
      y_axis: int_value(Map.get(exit, :y_axis))
    }
  end

  defp int_value(value) when is_integer(value), do: value

  defp int_value(value) when is_binary(value) do
    case Integer.parse(value) do
      {int, ""} -> int
      _ -> 0
    end
  end

  defp int_value(_), do: 0

  defp color_to_html(text) when is_binary(text) do
    Enum.reduce(@html_colors, text, fn {ansi, html}, acc -> String.replace(acc, ansi, html) end)
  end

  defp detail_value(detail, key) do
    case Map.get(detail, key) do
      text when is_binary(text) and text != "" -> text
      _ -> nil
    end
  end

  @doc "按 room id 查找 area 定义（从 ZoneCache 的 zone.areas）。"
  def find_by_room_id(room_id) do
    with {:ok, area_id, x, y} <- parse_room_id(room_id),
         [zone_id | _] <- String.split(area_id, ":"),
         {:ok, zone} <- ZoneCache.get(zone_id),
         %__MODULE__{} = area <-
           Enum.find(Map.get(zone, :areas, []) || [], &(&1.id == area_id)) do
      {:ok, area, x, y}
    else
      _ -> :error
    end
  end

  @doc """
  确保某格对应的 Room 进程已启动（按需，不为 2 万格全部预建进程）。

  线上由 Zone 的 RoomSupervisor 托管；测试/热更场景没有监督树时返回 error，
  不抛异常，避免把移动链路炸掉。
  """
  def ensure_room_started(room_id) when is_binary(room_id) do
    name = {Kalevala.World.Room, room_id}

    case :global.whereis_name(name) do
      pid when is_pid(pid) ->
        {:ok, pid}

      _ ->
        with {:ok, area, x, y} <- find_by_room_id(room_id) do
          room = virtual_room(area, x, y)

          config = %{
            supervisor_name: Kalevala.World.RoomSupervisor.global_name(room.zone_id),
            callback_module: Kantele.World.Room
          }

          try do
            case Kalevala.World.start_room(room, [], config) do
              {:ok, pid} ->
                register_room_name(name, pid)
                {:ok, pid}

              {:error, {:already_started, pid}} ->
                register_room_name(name, pid)
                {:ok, pid}

              {:error, reason} ->
                {:error, reason}
            end
          catch
            :exit, reason -> {:error, reason}
          end
        end
    end
  end

  def ensure_room_started(_), do: {:error, :invalid_room_id}

  defp register_room_name(name, pid) do
    case :global.whereis_name(name) do
      pid when is_pid(pid) -> :ok
      _ -> :global.register_name(name, pid)
    end
  end

  defp area_id_zone(area_id) do
    area_id |> String.split(":") |> hd()
  end

  defp tell_cell(cell_room_id, text, exclude) do
    exclude_pids =
      exclude
      |> List.wrap()
      |> Enum.flat_map(fn
        pid when is_pid(pid) -> [pid]
        %{pid: pid} when is_pid(pid) -> [pid]
        _ -> []
      end)

    %Kantele.World.Room{id: cell_room_id}
    |> Kantele.World.Room.tell_room(text, exclude_pids)

    :ok
  end

  # area_info 既可能是 Room/Context 上的直属键，也可能是角色 meta.env 里的
  # LPC 属性仓库；JSONB 恢复后 key 会变成字符串，两种形状都要能读。
  defp raw_area_info(meta) do
    Map.get(meta, :area_info) || Map.get(meta, "area_info") ||
      case Map.get(meta, :env) || Map.get(meta, "env") do
        %{} = env -> Map.get(env, :area_info) || Map.get(env, "area_info")
        _ -> nil
      end
  end

  defp info_get(map, key) do
    Map.get(map, key) || Map.get(map, Atom.to_string(key))
  end

  defp cell(%__MODULE__{} = area, x, y), do: Map.get(area.cells, {x, y})
end
