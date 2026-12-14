defmodule Kantele.World.Boards do
  @moduledoc """
  留言板目录（对应 LPC `clone/board/*.c` 的 62 块留言板定义）。

  数据来自 `data/boards.json`（由 `scripts/gen_boards.py` 从 LPC
  `/clone/board/*.c` 全量生成）。本模块只做纯函数：

  - 读取目录并归一化键；
  - 构造留言板物品定义（`board:<key>`）；
  - 把留言板物品实例注入对应房间（对应 LPC 各房间 `create()` 里
    `"/clone/board/xxx"->foo()` 触发 `setup()` → `move(location)`）。

  实际动作（`post`/`read`/`discard`）与持久化见 `Kantele.World.BoardService`。
  """

  alias Kalevala.World.Item

  @data_path Path.expand("../../../data/boards.json", __DIR__)

  @doc "全部留言板目录（按 key 排序，原子键 map 列表）"
  def all(opts \\ []) do
    path = Keyword.get(opts, :path, @data_path)

    case File.read(path) do
      {:ok, text} ->
        case Jason.decode(text, keys: :atoms) do
          {:ok, list} when is_list(list) ->
            list
            |> Enum.map(&normalize/1)
            |> Enum.sort_by(& &1.key)

          _ ->
            []
        end

      {:error, _} ->
        []
    end
  end

  @doc "按 key 查留言板定义"
  def by_key(key, opts \\ []) when is_binary(key) do
    Enum.find(all(opts), &(&1.key == key))
  end

  @doc "按 `board_id` 查留言板定义"
  def by_board_id(board_id, opts \\ []) when is_binary(board_id) do
    Enum.find(all(opts), &(&1.board_id == board_id))
  end

  @doc "留言板物品定义 id"
  def item_id(%{key: key}), do: "board:" <> key
  def item_id(key) when is_binary(key), do: "board:" <> key

  @doc """
  从物品定义取留言板元数据。

  留言板物品的 `meta.board` 是 `%{key, board_id, capacity, name, location, aliases}`。
  """
  def board_of_item(%{meta: meta}) when is_map(meta) do
    case Map.get(meta, :board) do
      %{} = board -> board
      _ -> nil
    end
  end

  def board_of_item(_), do: nil

  @doc "构造全部留言板物品定义（含动态留言板，供 `clone`/未来聊天室链路使用）"
  def item_definitions(opts \\ []) do
    opts
    |> all()
    |> Enum.map(&item_definition/1)
  end

  @doc "构造单块留言板的物品定义"
  def item_definition(board) do
    meta = %Kantele.World.Item.Meta{
      aliases: board.aliases || [],
      no_get: "这个东西拿不起来。\n",
      board: %{
        key: board.key,
        board_id: board.board_id,
        capacity: board.capacity,
        name: board.name,
        location: board.location,
        aliases: board.aliases || []
      },
      actions: [
        %{verb: "post", handler: "board_post"},
        %{verb: "read", handler: "board_read"},
        %{verb: "discard", handler: "board_discard"}
      ]
    }

    %Item{
      id: item_id(board),
      name: board.name,
      description: board.description || "",
      callback_module: Kantele.World.Item,
      meta: meta
    }
  end

  @doc """
  把留言板物品定义与房间实例注入已加载的世界。

  - 物品定义追加到 `world.items`（供 `Kickoff` 缓存到 `Kantele.World.Items`）；
  - 每个非动态且 `location` 对应房间存在的留言板，向该房间追加一个物品实例
    （实例 id 固定为 `board_instance:<key>`，热更重复加载幂等）；
  - 房间不存在（如 `liuxi_b` 位于未移植的 `minimal_world:kedian`）则跳过。
  """
  def attach(world) do
    boards = all()
    definitions = Enum.map(boards, &item_definition/1)

    by_location =
      boards
      |> Enum.reject(fn board -> board.dynamic or board.location in [nil, ""] end)
      |> Enum.group_by(& &1.location)

    rooms =
      Enum.map(world.rooms, fn room ->
        case Map.get(by_location, Map.get(room, :id)) do
          nil ->
            room

          boards ->
            instances = Enum.map(boards, &room_instance/1)

            existing =
              Map.get(room, :item_instances, []) || []

            existing_ids = MapSet.new(existing, & &1.id)

            new_instances =
              Enum.reject(instances, fn inst -> MapSet.member?(existing_ids, inst.id) end)

            Map.put(room, :item_instances, new_instances ++ existing)
        end
      end)

    %{world | rooms: rooms, items: world.items ++ definitions}
  end

  defp room_instance(board) do
    %Kalevala.World.Item.Instance{
      id: "board_instance:" <> board.key,
      item_id: item_id(board),
      created_at: DateTime.utc_now()
    }
  end

  defp normalize(board) when is_map(board) do
    %{
      key: to_string(field(board, :key, "")),
      name: to_string(field(board, :name, "")),
      aliases: List.wrap(field(board, :aliases, [])),
      lpc_location: to_string(field(board, :lpc_location, "")),
      location: to_string(field(board, :location, "")),
      board_id: to_string(field(board, :board_id, "")),
      capacity: int(field(board, :capacity, 100), 100),
      description: to_string(field(board, :description, "")),
      source: to_string(field(board, :source, "")),
      dynamic: field(board, :dynamic, false) == true
    }
  end

  # ---- LPC 颜色/签名工具（`adm/single/simul_efun/ansi.c` 对应） ----

  @ansi_codes %{
    "BLK" => "\e[30m",
    "RED" => "\e[31m",
    "GRN" => "\e[32m",
    "YEL" => "\e[33m",
    "BLU" => "\e[34m",
    "MAG" => "\e[35m",
    "CYN" => "\e[36m",
    "WHT" => "\e[37m",
    "HIR" => "\e[1;31m",
    "HIG" => "\e[1;32m",
    "HIY" => "\e[1;33m",
    "HIB" => "\e[1;34m",
    "HIM" => "\e[1;35m",
    "HIC" => "\e[1;36m",
    "HIW" => "\e[1;37m",
    "NOR" => "\e[0m",
    "BOLD" => "\e[1m",
    "BLINK" => "\e[5m",
    "BBLK" => "\e[40m",
    "BRED" => "\e[41m",
    "BGRN" => "\e[42m",
    "BYEL" => "\e[43m",
    "BBLU" => "\e[44m",
    "BMAG" => "\e[45m",
    "BCYN" => "\e[46m",
    "HBRED" => "\e[101m",
    "HBGRN" => "\e[102m",
    "HBYEL" => "\e[103m",
    "HBBLU" => "\e[104m",
    "HBMAG" => "\e[105m",
    "HBCYN" => "\e[106m"
  }

  @doc """
  LPC `trans_color(arg, 1)`：把 `$COLOR$` 占位符替换成 ANSI 码并追加 `NOR`。
  """
  def trans_color(arg) when is_binary(arg) do
    Enum.reduce(@ansi_codes, arg, fn {name, code}, acc ->
      String.replace(acc, "$#{name}$", code)
    end) <> "\e[0m"
  end

  @doc "LPC `filter_color(arg)`：去掉 ANSI 颜色码。"
  def filter_color(arg) when is_binary(arg) do
    Regex.replace(~r/\e\[[0-9;]*m/, arg, "")
  end

  @doc """
  LPC `bboard.c::done_post` 的签名追加逻辑。

  1. 签名编号 `n` 为 0 时取 `env/default_sign`；
  2. 指定编号未设定时，回退到 `env/sign1..4` 中第一个字符串值；
  3. 签名里的字面 `\\n` 转为换行，再做 `trans_color`；
  4. 按正文末尾换行情况补 `\\n\\n` / `\\n` / 直接拼接。

  环境变量兼容 EX `set` 命令的 `"sign1"` 键与 LPC 风格 `"env/sign1"` 键。
  """
  def apply_sign(text, character, sign_index) when is_binary(text) do
    n =
      case sign_index do
        value when is_integer(value) and value > 0 -> value
        _ -> env_int(character, "default_sign")
      end

    sign = sign_at(character, n)

    sign =
      if is_binary(sign) do
        sign
      else
        Enum.find_value(1..4, fn i -> sign_at(character, i) end)
      end

    if is_binary(sign) do
      sign =
        sign
        |> String.replace("\\n", "\n")
        |> trans_color()

      pure_sign = filter_color(sign)

      sign =
        if String.length(pure_sign) >= 1 and not String.ends_with?(pure_sign, "\n") do
          sign <> "\n"
        else
          sign
        end

      pure_text = filter_color(text)
      pl = String.length(pure_text)

      cond do
        pl >= 1 and not String.ends_with?(pure_text, "\n") ->
          text <> "\n\n" <> sign

        pl >= 2 and String.at(pure_text, pl - 2) != "\n" ->
          text <> "\n" <> sign

        true ->
          text <> sign
      end
    else
      text
    end
  end

  defp sign_at(character, n) when is_integer(n) and n >= 1 do
    key = "sign#{n}"
    env_get(character, key) || env_get(character, "env/#{key}")
  end

  defp sign_at(_character, _n), do: nil

  defp env_int(character, key) do
    case env_get(character, key) || env_get(character, "env/#{key}") do
      value when is_integer(value) ->
        value

      value when is_binary(value) ->
        case Integer.parse(String.trim(value)) do
          {n, _} -> n
          :error -> 0
        end

      _ ->
        0
    end
  end

  defp env_get(character, key) do
    env = get_in_env(character)

    case Map.fetch(env, key) do
      {:ok, value} ->
        value

      :error ->
        # 兼容 `set` 命令可能写入的原子键（如 `:sign1`）；遍历小 map，不动态建原子。
        Enum.find_value(env, fn {k, v} -> if to_string(k) == key, do: v end)
    end
  end

  defp get_in_env(%{meta: meta}) when is_map(meta), do: Map.get(meta, :env) || %{}
  defp get_in_env(_), do: %{}

  @doc "LPC `board_last_read/<board_id>` 读取（不存在返回 nil，对应 LPC undefinedp）。"
  def board_last_read(character, board_id) do
    env = get_in_env(character)

    read_map =
      Map.get(env, :board_last_read) || Map.get(env, "board_last_read") || %{}

    case map_get_key(read_map, board_id) do
      value when is_integer(value) -> value
      _ -> nil
    end
  end

  @doc "写入 `board_last_read/<board_id>`（仅当新时间更大或尚未记录）并落盘。"
  def put_board_last_read(character, board_id, time) when is_integer(time) do
    meta = character.meta
    env = Map.get(meta, :env) || %{}
    read_map = Map.get(env, :board_last_read) || Map.get(env, "board_last_read") || %{}

    current = map_get_key(read_map, board_id)

    if is_nil(current) or time > current do
      new_map = Map.put(read_map, board_id, time)
      new_env = Map.put(env, :board_last_read, new_map)
      %{character | meta: %{meta | env: new_env}}
    else
      character
    end
  end

  # 读取 map 中键（兼容字符串/原子键，不动态建原子）
  defp map_get_key(map, key) when is_map(map) do
    case Map.fetch(map, key) do
      {:ok, value} ->
        value

      :error ->
        Enum.find_value(map, fn {k, v} -> if to_string(k) == to_string(key), do: v end)
    end
  end

  defp map_get_key(_map, _key), do: nil

  @doc "LPC `ctime(t)[0..9]`：如 `\"Sat Jan  1\"`（10 字符）。"
  def ctime_date(time) when is_integer(time) do
    dt = Kantele.World.GameTime.Calendar.real_datetime(time)
    weekday = Enum.at(~w(Sun Mon Tue Wed Thu Fri Sat), rem(Date.day_of_week(dt), 7))
    month = Enum.at(~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec), dt.month - 1)
    "#{weekday} #{month} #{String.pad_leading(to_string(dt.day), 2)}"
  end

  def ctime_date(_), do: "Thu Jan  1"

  @doc "LPC `ctime(t)[0..15]`：如 `\"Sat Jan  1 00:00\"`（16 字符）。"
  def ctime_15(time) when is_integer(time) do
    dt = Kantele.World.GameTime.Calendar.real_datetime(time)

    "#{ctime_date(time)} #{String.pad_leading(to_string(dt.hour), 2)}:#{
      String.pad_leading(to_string(dt.minute), 2)
    }"
  end

  def ctime_15(_), do: "Thu Jan  1 00:00"

  defp field(board, key, default) do
    case Map.fetch(board, key) do
      {:ok, value} -> if is_nil(value), do: default, else: value
      :error -> Map.get(board, Atom.to_string(key), default)
    end
  end

  defp int(value, _default) when is_integer(value), do: value

  defp int(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {n, _} -> n
      :error -> default
    end
  end

  defp int(_value, default), do: default
end
