defmodule Kantele.Character.WizardDiagnostics do
  @moduledoc """
  W1 巫师日常排查命令的纯逻辑层。

  对应 LPC：

    * `cmds/arch/examine.c`
    * `cmds/arch/find.c`
    * `cmds/arch/findusr.c`
    * `cmds/arch/status1.c`
    * `cmds/wiz/cost.c`
    * `cmds/wiz/ff.c`
    * `cmds/wiz/ilist.c`
    * `cmds/wiz/qload.c`
    * `cmds/wiz/ulist.c`
    * `cmds/wiz/weight.c`
    * `cmds/wiz/whohave.c`

  LPC 驱动没有对应概念时（VFS、`eval_cost`、`deep_inherit_list`、
  `query_load_average`），这里以仓库文件、BEAM 单调时钟、Elixir 模块关系和
  OTP 运行队列等价实现，不做「注册了但什么也不做」的空壳命令。
  """

  alias Kalevala.Character
  alias Kantele.Character.Presence

  @hic "\e[1;36m"
  @hiy "\e[1;33m"
  @hir "\e[1;31m"
  @nor "\e[0m"

  @character_weight 1_000_000
  @allowed_roots ["data", "lib", "docs", "scripts", "priv", "test"]
  @max_search_results 2_000
  @max_content_bytes 5_000_000

  # ---- 在线玩家 --------------------------------------------------------

  @doc "LPC `users()` 的 EX 等价：Presence 中登记的角色。"
  def online_characters do
    Presence.characters()
  rescue
    _ -> []
  catch
    _, _ -> []
  end

  @doc "LPC `find_player(name)`：按角色名（大小写不敏感）查在线玩家。"
  def find_player(name) when is_binary(name) do
    key = name |> String.trim() |> String.downcase()

    online_characters()
    |> Enum.find(fn character ->
      to_string(character.name || "") |> String.downcase() == key
    end)
  end

  def find_player(_), do: nil

  @doc "LPC `ulist.c`：线上玩家 id 与对象标识。"
  def ulist_text do
    online_characters()
    |> Enum.reverse()
    |> Enum.map(fn character ->
      "#{pad(character.id, 15)} : #{pad(object_id(character), 30)}\n"
    end)
    |> Enum.join()
  end

  @doc "LPC `findusr.c`：显示对象标识与 uid/euid。"
  def findusr_text(name) do
    case find_player(name) do
      nil ->
        "咦... 没有这个人呀?\n"

      character ->
        uid = fetch_attr(character, "uid", "player")
        euid = fetch_attr(character, "euid", uid)

        "User(#{name}) has found as #{inspect(character)}\n" <>
          "uid = #{uid}  euid = #{euid}\n"
    end
  end

  defp object_id(%Character{} = character) do
    inspect(character.pid || character.id)
  end

  defp object_id(value), do: inspect(value)

  defp fetch_attr(character, key, default) do
    Map.get(character.attributes || %{}, key) ||
      Map.get(character.attributes || %{}, String.to_atom(key)) ||
      default
  end

  # ---- status1 / qload -------------------------------------------------

  @doc "LPC `cmds/arch/status1.c`：系统状态（BEAM 等价数据）。"
  def status_text(arg \\ nil)

  def status_text("object") do
    counts = process_counts()
    total = Enum.sum(Enum.map(counts, &elem(&1, 1)))

    duplicated =
      counts
      |> Enum.filter(fn {_module, count} -> count >= 50 end)
      |> Enum.sort_by(fn {module, count} -> {-count, Atom.to_string(module)} end)
      |> Enum.take(100)
      |> Enum.with_index(1)
      |> Enum.map(fn {{module, count}, index} ->
        "#{String.pad_leading(to_string(index), 3)}. #{pad(Atom.to_string(module), 40)} #{count}\n"
      end)
      |> Enum.join()

    header =
      "#{now_text()}\n目前系统中有 #{total} 个对象（BEAM 进程），" <>
        "其中复制对象超过 50 个的模块如下：\n"

    header <> duplicated
  end

  def status_text(arg) do
    detail? = arg == "detail"
    memory = :erlang.memory(:total)

    text =
      "#{now_text()}\n" <>
        "系统状态（BEAM/EX 等价信息）：\n" <>
        "  运行队列：#{run_queue()}\n" <>
        "  调度器：#{scheduler_count()}\n" <>
        "  进程数：#{length(:erlang.processes())}\n" <>
        "  内存：#{div(memory, 1024 * 1024)} MB\n" <>
        "  线上玩家：#{length(online_characters())}\n"

    if detail? do
      text <>
        "  模块进程分布：\n" <>
        (process_counts()
         |> Enum.sort_by(fn {_module, count} -> -count end)
         |> Enum.take(20)
         |> Enum.map(fn {module, count} -> "    #{pad(Atom.to_string(module), 40)} #{count}\n" end)
         |> Enum.join())
    else
      text
    end
  end

  @doc "LPC `qload.c`：CPU 负担（以 BEAM 运行队列 / 调度器等价表达）。"
  def qload_text do
    "系统负载（BEAM）：run_queue=#{run_queue()} schedulers=#{scheduler_count()} " <>
      "cmds/s=0 comp lines/s=0\n"
  end

  defp process_counts do
    :erlang.processes()
    |> Enum.reduce(%{}, fn pid, acc ->
      case Process.info(pid, :initial_call) do
        {:initial_call, {module, _function, _arity}} when is_atom(module) ->
          Map.update(acc, module, 1, &(&1 + 1))

        _ ->
          acc
      end
    end)
  end

  defp run_queue, do: :erlang.statistics(:run_queue)

  defp scheduler_count, do: :erlang.system_info(:schedulers)

  defp now_text do
    now = DateTime.utc_now()

    "#{now.year}/#{pad2(now.month)}/#{pad2(now.day)}  " <>
      "#{pad2(now.hour)}:#{pad2(now.minute)}:#{pad2(now.second)}"
  end

  # ---- find ------------------------------------------------------------

  @doc """
  LPC `find <文件名|内容> in <目录名|文件名> [-c]` 的仓库文件等价实现。

  LPC 的 VFS 在 EX 中是仓库文件系统；路径限制在仓库内，避免巫师命令变成任意文件读取。
  """
  def search_files(arg) when is_binary(arg) do
    with {:ok, term, path_arg, content?} <- parse_find_arg(arg),
         {:ok, path} <- resolve_project_path(path_arg),
         true <- allowed_path?(path) do
      if File.dir?(path) do
        search_directory(term, path, content?)
      else
        {:ok, search_one_file(term, path)}
      end
    else
      {:error, :bad_args} ->
        {:error, "指令格式：find <文件名|内容> in <目录名|文件名> [-c]\n"}

      {:error, :not_found} ->
        {:error, "并不是一个目录或文件。\n"}

      false ->
        {:error, "只能搜索仓库内的 data/lib/docs/scripts/priv/test 目录。\n"}
    end
  end

  def search_files(_), do: {:error, "指令格式：find <文件名|内容> in <目录名|文件名> [-c]\n"}

  defp parse_find_arg(arg) do
    case Regex.run(~r/^(.+?)\s+in\s+(.+?)(?:\s+(-c))?$/, String.trim(arg)) do
      [_, term, path] -> {:ok, term, path, false}
      [_, term, path, "-c"] -> {:ok, term, path, true}
      _ -> {:error, :bad_args}
    end
  end

  defp resolve_project_path(path) do
    root = File.cwd!()
    path = if String.starts_with?(path, "~"), do: Path.expand(path), else: path
    resolved = Path.expand(path, root)
    relative = Path.relative_to(resolved, root)

    cond do
      File.exists?(resolved) -> {:ok, resolved}
      relative != resolved -> {:ok, resolved}
      true -> {:error, :not_found}
    end
  end

  defp allowed_path?(path) do
    root = File.cwd!()
    relative = Path.relative_to(path, root)

    is_binary(relative) and
      not String.starts_with?(relative, "..") and
      Enum.any?(@allowed_roots, fn allowed ->
        relative == allowed or String.starts_with?(relative, allowed <> "/")
      end)
  end

  defp search_directory(term, dir, content?) do
    files =
      dir
      |> list_files_recursive()
      |> Enum.filter(fn path ->
        if content?,
          do: file_contains?(path, term),
          else: String.contains?(Path.basename(path), term)
      end)
      |> Enum.take(@max_search_results)

    info =
      case files do
        [] ->
          "文件搜索完毕：\n\n目录 #{dir} 下没有找到任何符合要求的文件。\n"

        _ ->
          lines = Enum.map(files, &format_file_line/1)

          "文件搜索完毕：\n\n" <>
            Enum.join(lines, "") <>
            "\n一共找到 #{length(files)} 个文件。\n"
      end

    {:ok, info}
  end

  defp search_one_file(term, path) do
    text = File.read!(path)

    if not String.contains?(text, term) do
      "\n文件 #{path} 内部并无包含“#{term}”字符串。\n"
    else
      lines = String.split(text, "\n")

      blocks =
        lines
        |> Enum.with_index(1)
        |> Enum.filter(fn {line, _} -> String.contains?(line, term) end)
        |> Enum.map(fn {line, number} ->
          "在第 #{number} 行的第 #{byte_offset(line, term) + 1} 字节处找到指定字符。\n" <>
            "............\n#{line}\n............\n\n"
        end)

      "\n正在文件 #{path} 中查找包含 #{term}\n字符串的内容：\n\n" <>
        Enum.join(blocks, "") <>
        "查询完毕，一共找到 #{length(blocks)} 个符合的内容。\n"
    end
  rescue
    _ -> "\n文件 #{path} 打开失败，可能是因为文件过大。\n"
  end

  defp file_contains?(path, term) do
    case File.stat(path) do
      {:ok, %{size: size}} when size <= @max_content_bytes ->
        case File.read(path) do
          {:ok, text} -> String.contains?(text, term)
          _ -> false
        end

      _ ->
        false
    end
  end

  defp list_files_recursive(dir) do
    case File.ls(dir) do
      {:ok, entries} ->
        Enum.flat_map(entries, fn entry ->
          path = Path.join(dir, entry)

          if File.dir?(path) do
            list_files_recursive(path)
          else
            [path]
          end
        end)

      _ ->
        []
    end
  end

  defp format_file_line(path) do
    case File.stat(path) do
      {:ok, stat} ->
        size =
          if stat.size < 1000,
            do: "#{stat.size}b",
            else: "#{div(stat.size, 1000)}k"

        "#{pad(Path.relative_to(path, File.cwd!()), 45)} #{String.pad_leading(size, 4)} " <>
          "#{mtime_text(stat.mtime)}\n"

      _ ->
        "#{pad(path, 45)}      \n"
    end
  end

  defp mtime_text({{year, month, day}, {hour, minute, second}}) do
    "#{year}/#{pad2(month)}/#{pad2(day)} #{pad2(hour)}:#{pad2(minute)}:#{pad2(second)}"
  end

  defp byte_offset(line, term) do
    case :binary.match(line, term) do
      {offset, _} -> offset
      :nomatch -> 0
    end
  end

  # ---- examine ---------------------------------------------------------

  @doc """
  LPC `examine.c::is_illegal/1` 的 EX 等价判定。

  返回 `{reason, marker_updates}`。marker_updates 用于更新 LPC 的
  `last_examine/combat_exp` 与 `last_examine/time` 采样点。
  """
  def examine_character(character) do
    meta = character.meta || %{}
    stats = Map.get(meta, :stats) || %{}
    env = Map.get(meta, :env) || %{}

    exp = Map.get(stats, :combat_exp) || 0
    coins = (meta_coins(character) + meta_bank_coins(character)) |> div(10_000)
    age = Map.get(env, "mud_age") || Map.get(env, :mud_age) || 0
    age_days = div(age, 86_400)

    marks = Map.get(meta, :marks) || %{}
    last_exp = Map.get(marks, "last_examine/combat_exp", 0)
    last_time = Map.get(marks, "last_examine/time", 0)
    now = :os.system_time(:second)
    dt = now - last_time

    updates =
      if dt > 60 do
        %{
          "last_examine/combat_exp" => exp,
          "last_examine/time" => now
        }
      else
        %{}
      end

    reason =
      cond do
        String.length(to_string(character.name || "")) == 1 ->
          @hir <> "姓名只有一个汉字，需要修复。" <> @nor

        coins > 2_000 ->
          @hiy <> "拥有 #{coins} 两黄金" <> @nor

        exp < 1_000_000 and coins >= 1_000 ->
          @hic <> "经验 1M 以内拥有 #{coins} 两黄金" <> @nor

        exp > 1_000 and dt > 60 and exp_speed(exp - last_exp, dt) > 90 ->
          speed = exp_speed(exp - last_exp, dt)

          @hir <>
            "平均经验速度太快(#{speed}/分钟:#{div(dt, 60)}分钟)" <> @nor

        coins >= 100 and age_days < 1 ->
          @hic <> "14岁拥有 #{coins} 两黄金" <> @nor

        true ->
          nil
      end

    {reason, updates}
  end

  @doc "按 LPC 格式渲染一条 examine 异常。"
  def examine_line(id, name, reason) do
    "#{@nor}#{pad(id, 14)}#{pad(name || "", 10)}#{reason}\n"
  end

  defp exp_speed(_dexp, dt) when dt <= 0, do: 0
  defp exp_speed(dexp, dt), do: div(dexp * 60, dt)

  defp meta_coins(%Character{meta: meta}), do: integer(meta && meta.coins)
  defp meta_coins(_), do: 0

  defp meta_bank_coins(%Character{meta: meta}) do
    if meta && function_exported?(meta.__struct__, :bank_coins, 1),
      do: integer(meta.__struct__.bank_coins(meta)),
      else: 0
  end

  defp meta_bank_coins(_), do: 0

  defp integer(value) when is_integer(value), do: value
  defp integer(value) when is_binary(value), do: String.to_integer(value)
  defp integer(_), do: 0

  # ---- weight ----------------------------------------------------------

  @doc """
  LPC `cmds/wiz/weight.c`：调整施法者自身重量。

  返回 `{:ok, new_weight, "轻" | "重"}` 或 `{:error, message}`。
  """
  def weight_change(action, character) do
    current = current_weight(character)

    case action do
      "light" ->
        if current < 2,
          do: {:error, "你已经轻的不能再轻了。\n"},
          else: {:ok, div(current, 2), "轻"}

      "heavy" ->
        cond do
          current >= 128 * 1024 ->
            {:error, "你无法变得更重了。\n"}

          current == 0 ->
            {:ok, 1, "重"}

          true ->
            {:ok, current * 2, "重"}
        end

      "origin" ->
        stats = Map.get(character.meta || %{}, :stats) || %{}
        str = Map.get(stats, :str) || 20
        origin = 40_000 + (str - 10) * 2_000

        cond do
          origin > current -> {:ok, origin, "重"}
          origin < current -> {:ok, origin, "轻"}
          true -> {:error, "你的体重没有任何变化。\n"}
        end

      _ ->
        {:error, :help}
    end
  end

  defp current_weight(character) do
    env = Map.get(character.meta || %{}, :env) || %{}
    value = Map.get(env, "weight") || Map.get(env, :weight)

    if is_integer(value), do: value, else: @character_weight
  end

  # ---- whohave ---------------------------------------------------------

  @doc "LPC `whohave.c`：列出在线玩家携带的目标物品（含背包容器）。"
  def whohave_text(id, characters \\ online_characters()) do
    characters
    |> Enum.map(fn character ->
      items = inventory_items(character) ++ container_items(character)
      matches = Enum.filter(items, &item_matches?(&1, id))

      if matches == [] do
        ""
      else
        "    #{character.name}:\n" <>
          (matches
           |> Enum.map(fn item -> "    #{item_short(item)}\n" end)
           |> Enum.join())
      end
    end)
    |> Enum.join()
  end

  def item_matches?(instance, id) do
    item = item_def(instance)
    wanted = String.downcase(to_string(id))

    ids = [
      instance.item_id,
      item.id,
      item.name,
      Map.get(item, :short),
      Map.get(item.meta || %{}, :id),
      Map.get(item.meta || %{}, "id")
    ]

    ids =
      ids ++
        List.wrap(Map.get(item.meta || %{}, :id_list)) ++
        List.wrap(Map.get(item.meta || %{}, "id_list"))

    Enum.any?(ids, fn value ->
      is_binary(value) and value != "" and String.downcase(value) == wanted
    end)
  end

  defp inventory_items(character), do: character.inventory || []

  defp container_items(character) do
    bag = Map.get(character.meta || %{}, :bag) || []

    Enum.flat_map(List.wrap(bag), fn entry ->
      Map.get(entry, :items) || Map.get(entry, "items") || []
    end)
  end

  defp item_def(%{item: %Kalevala.World.Item{} = item}) when not is_nil(item.id), do: item

  defp item_def(instance) do
    if Map.has_key?(instance, :item_id),
      do: Kantele.World.Item.fetch(instance.item_id),
      else: %Kalevala.World.Item{}
  end

  defp item_short(instance) do
    item = item_def(instance)
    Map.get(item, :short) || item.name || to_string(instance.item_id || "未知物品")
  end

  # ---- ff / ilist ------------------------------------------------------

  @doc "LPC `ff.c::function_exists`：查函数定义所在模块源文件。"
  def function_location(module, function) when is_atom(module) and is_atom(function) do
    with true <- Code.ensure_loaded?(module),
         source when is_binary(source) <- module_source(module),
         true <- function_defined?(module, function, source) do
      {:ok, relative_source(source)}
    else
      _ -> :error
    end
  end

  def function_location(_, _), do: :error

  @doc "LPC `ilist.c::deep_inherit_list`：列出模块直接/间接 use 与 behaviour。"
  def inheritance_list(module) when is_atom(module) do
    walk_inheritance([module], [module], 0)
    |> List.delete_at(0)
  end

  def inheritance_list(_), do: []

  defp walk_inheritance([], visited, _depth), do: visited

  defp walk_inheritance(_queue, visited, depth) when depth >= 12, do: visited

  defp walk_inheritance([module | rest], visited, depth) do
    parents =
      module
      |> module_parents()
      |> Enum.reject(&(&1 in visited))
      |> Enum.take(50)

    walk_inheritance(rest ++ parents, visited ++ parents, depth + 1)
  end

  defp module_parents(module) do
    case module_source(module) do
      nil ->
        []

      source ->
        with {:ok, ast} <- Code.string_to_quoted(File.read!(source)) do
          aliases = collect_aliases(ast, %{})

          ast
          |> collect_modules(aliases)
          |> Enum.uniq()
          |> Enum.filter(&Code.ensure_loaded?/1)
        else
          _ -> []
        end
    end
  rescue
    _ -> []
  end

  defp collect_aliases(ast, acc) do
    {_ast, acc} =
      Macro.prewalk(ast, acc, fn
        {:alias, _, [{:__aliases__, _, parts}, as: {:__aliases__, _, as_parts}]} = node, acc ->
          {node, Map.put(acc, Module.concat(as_parts), Module.concat(parts))}

        node, acc ->
          {node, acc}
      end)

    acc
  end

  defp collect_modules(ast, aliases) do
    {_ast, modules} =
      Macro.prewalk(ast, [], fn
        {:use, _, [{:__aliases__, _, parts} | _]} = node, acc ->
          {node, [resolve_alias(parts, aliases) | acc]}

        {:@, _, [{:behaviour, _, [{:__aliases__, _, parts}]}]} = node, acc ->
          {node, [resolve_alias(parts, aliases) | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reject(modules, &is_nil/1)
  end

  defp resolve_alias(parts, aliases) do
    full = Module.concat(parts)

    if Code.ensure_loaded?(full) do
      full
    else
      Map.get(aliases, full)
    end
  end

  defp function_defined?(module, function, source) do
    exported? =
      module.__info__(:functions)
      |> Enum.any?(fn {name, _arity} -> name == function end)

    exported? or source_defines?(source, function)
  rescue
    _ -> false
  end

  defp source_defines?(source, function) do
    with {:ok, ast} <- Code.string_to_quoted(File.read!(source)) do
      {_ast, found?} =
        Macro.prewalk(ast, false, fn
          {kind, _, [{name, _, _} | _]} = node, _ when kind in [:def, :defp] ->
            {node, name == function}

          {kind, _, [_, [{name, _, _} | _] | _]} = node, _ when kind in [:def, :defp] ->
            {node, name == function}

          node, found? ->
            {node, found?}
        end)

      found?
    else
      _ -> false
    end
  end

  defp module_source(module) do
    info = module.module_info(:compile)
    source = Keyword.get(info, :source)

    case source do
      path when is_list(path) -> List.to_string(path)
      path when is_binary(path) -> path
      _ -> nil
    end
  rescue
    _ -> nil
  end

  defp relative_source(source) do
    Path.relative_to(source, File.cwd!())
  rescue
    _ -> source
  end

  # ---- helpers ---------------------------------------------------------

  defp pad(value, width), do: value |> to_string() |> String.pad_trailing(width)
  defp pad2(value), do: value |> to_string() |> String.pad_leading(2, "0")
end
