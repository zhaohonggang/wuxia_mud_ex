defmodule Kantele.Admin.Vfs do
  @moduledoc """
  Task #8 W4：LPC 巫师文件系统命令的仓库内等价层。

  对应 LPC：

    * `cmds/wiz/{cat,cd,cp,edit,ls,mkdir,more,mv,pwd,rm}.c`
    * `adm/single/simul_efun/path.c` 的 `resolve_path/2` / `user_path/1`
    * `feature/more.c` 的 30 行分页与行号格式

  EX 没有 LPC 驱动 VFS，也没有 `me->query("cwd")` 的角色属性，所以：

    * LPC 根 `/` 映射到 Mix 运行时的仓库根（`opts[:root]`）；
    * LPC `/u/<id>/` 映射为仓库根下的 `<root>/data/wizards/<id>/`；
    * `cwd` / `cwf` 与编辑器占用标记存放在 `opts[:state_dir]` 的按 OS 用户分文件中；
    * `SECURITY_D->valid_grant/valid_read/valid_write` 映射到仓库根约束 + OS 文件权限，
      不把 LPC 的巫师授权表复制进操作系统；
    * `is_root()` 才能使用的 `-R` / `edit` 映射到 `opts[:admin?]`。

  所有路径先解析成 LPC 风格绝对路径，再检查是否仍落在 `root` 内；符号链接也会按
  路径段检查，避免越出仓库根。该模块只做纯文件系统操作，不启动编辑器；调用方
  （Mix task）负责交互与 `$EDITOR`。
  """

  @lines_per_page 30
  @max_page 300
  @cat_max_size 32_000
  @hiy "\e[1;33m"
  @hir "\e[1;31m"
  @hig "\e[1;32m"
  @cyn "\e[1;36m"
  @wht "\e[1;37m"
  @nor "\e[0m"

  # ---- path ------------------------------------------------------------

  @doc "LPC `user_path/1`：`/u/<id>/`，EX 落盘为 `<root>/data/wizards/<id>/`。"
  def user_path(id \\ nil, opts \\ []) do
    name = id || current_user(opts)
    "/u/#{name}/"
  end

  @doc "LPC `resolve_path/2`：支持 `~`、`~/...`、`~user`、`.`、`..` 与当前目录。"
  def resolve_path(curr, arg, opts \\ [])

  def resolve_path(curr, nil, _opts), do: curr || "/"

  def resolve_path(curr, ".", _opts), do: curr || "/"

  def resolve_path(_curr, "here", opts) do
    Keyword.get(opts, :here_file, "/")
  end

  def resolve_path(_curr, "~", opts), do: user_path(nil, opts)

  def resolve_path(_curr, "~/", opts), do: user_path(nil, opts)

  def resolve_path(_curr, "~/" <> rest, opts) do
    user_path(nil, opts) <> rest
  end

  def resolve_path(_curr, "~" <> name, opts) do
    user_path(name, opts)
  end

  def resolve_path(curr, arg, _opts) when is_binary(arg) do
    base = curr || "/"

    joined =
      if String.starts_with?(arg, "/") do
        arg
      else
        separator = if String.ends_with?(base, "/"), do: "", else: "/"
        base <> separator <> arg
      end

    normalize(joined)
  end

  defp normalize(path) do
    parts = path |> String.split("/") |> Enum.reject(&(&1 in ["", "."]))

    collapsed =
      Enum.reduce(parts, [], fn
        "..", acc -> Enum.drop(acc, -1)
        part, acc -> acc ++ [part]
      end)

    "/" <> Enum.join(collapsed, "/")
  end

  @doc "LPC `file_size/1`：不存在返回 -1，目录返回 -2，普通文件返回字节数。"
  def file_size(path, opts \\ []) do
    with {:ok, disk} <- disk_path(path, opts) do
      cond do
        File.dir?(disk) -> -2
        File.regular?(disk) -> stat_size(disk)
        true -> -1
      end
    else
      _ -> -1
    end
  end

  @doc "把 LPC 绝对路径转为仓库内 OS 路径，并拒绝越出 root 的符号链接。"
  def disk_path(path, opts \\ []) do
    root = root(opts)

    cond do
      not is_binary(path) or not String.starts_with?(path, "/") ->
        {:error, :outside_root}

      true ->
        relative =
          cond do
            path in ["/u", "/u/"] ->
              "data/wizards"

            String.starts_with?(path, "/u/") ->
              "data/wizards/" <>
                (path |> String.replace_prefix("/u/", "") |> String.trim_leading("/"))

            true ->
              path |> String.trim_leading("/") |> String.replace("\\", "/")
          end

        candidate = if relative == "", do: root, else: Path.expand(Path.join(root, relative))

        if inside?(root, candidate) do
          check_symlinks(root, candidate)
        else
          {:error, :outside_root}
        end
    end
  end

  defp check_symlinks(root, candidate) do
    relative = Path.relative_to(candidate, root)

    parts =
      if relative == "." do
        []
      else
        String.split(relative, "/") |> Enum.reject(&(&1 == ""))
      end

    {_, ok?} =
      Enum.reduce_while(parts, {root, true}, fn part, {current, _} ->
        next = Path.join(current, part)

        case File.read_link(next) do
          {:ok, target} ->
            normalized = String.replace(target, "\\", "/")

            absolute? =
              String.starts_with?(normalized, "/") or Regex.match?(~r/^[A-Za-z]:\//, normalized)

            resolved =
              if absolute? do
                Path.expand(normalized)
              else
                Path.expand(Path.join(current, normalized))
              end

            if inside?(root, resolved) do
              {:cont, {next, true}}
            else
              {:halt, {next, false}}
            end

          {:error, reason} when reason in [:einval, :enoent] ->
            {:cont, {next, true}}

          {:error, _} ->
            {:halt, {next, false}}
        end
      end)

    if ok?, do: {:ok, candidate}, else: {:error, :outside_root}
  end

  defp inside?(root, path) do
    path == root or String.starts_with?(path, root <> "/") or
      String.starts_with?(path, root <> "\\")
  end

  defp stat_size(disk) do
    case File.stat(disk) do
      {:ok, %{size: size}} -> size
      _ -> -1
    end
  end

  # ---- per-user cwd / cwf state ----------------------------------------

  def root(opts \\ []), do: Keyword.get(opts, :root, File.cwd!()) |> Path.expand()

  def current_user(opts \\ []) do
    Keyword.get(opts, :user) ||
      System.get_env("USER") ||
      System.get_env("USERNAME") ||
      "default"
  end

  def cwd(opts \\ []) do
    state_file(opts, "cwd")
    |> read_state()
    |> case do
      nil -> user_path(nil, opts)
      path -> path
    end
  end

  def cwf(opts \\ []) do
    state_file(opts, "cwf")
    |> read_state()
    |> case do
      nil -> ""
      path -> path
    end
  end

  def put_cwd(path, opts \\ []) do
    write_state(state_file(opts, "cwd"), path)
  end

  def put_cwf(path, opts \\ []) do
    write_state(state_file(opts, "cwf"), path)
  end

  def editing?(opts \\ []) do
    state_file(opts, "editing")
    |> File.read()
    |> case do
      {:ok, "1"} -> true
      _ -> false
    end
  end

  def put_editing(value, opts \\ []) do
    write_state(state_file(opts, "editing"), if(value, do: "1", else: "0"))
  end

  defp state_dir(opts) do
    Keyword.get(opts, :state_dir, Path.join(System.tmp_dir!(), "kantele_vfs"))
    |> Path.expand()
  end

  defp state_file(opts, suffix) do
    user = current_user(opts) |> String.replace(~r/[^A-Za-z0-9_-]/, "_")
    Path.join(state_dir(opts), "#{user}.#{suffix}")
  end

  defp read_state(path) do
    case File.read(path) do
      {:ok, text} ->
        text = String.trim(text)
        if text == "", do: nil, else: text

      {:error, _} ->
        nil
    end
  end

  defp write_state(path, value) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, value)
    :ok
  end

  # ---- cat / more ------------------------------------------------------

  @doc "LPC `cat.c`：超过 32000 字节时改用 more。"
  def cat(path, opts \\ []) do
    case file_size(path, opts) do
      -1 -> {:error, "没有这个档案。\n"}
      -2 -> {:error, "没有这个档案。\n"}
      size when size > @cat_max_size -> {:error, "文件太长，请用 more 指令查看。\n"}
      _ -> read_text(path, opts)
    end
  end

  defp read_text(path, opts) do
    with {:ok, disk} <- disk_path(path, opts), {:ok, text} <- File.read(disk) do
      {:ok, text}
    else
      _ -> {:error, "没有这个档案。\n"}
    end
  end

  @doc "LPC `feature/more.c`：30 行一页，带行号、顶部标题与未完提示。"
  def more(lines, start_line \\ 1, page_size \\ @lines_per_page)

  def more(_lines, _start_line, page_size) when page_size > @max_page do
    {:error, "连续显示的行数必须小于等于300。\n"}
  end

  def more(lines, start_line, page_size) do
    total = length(lines)
    start = max(start_line, 1)
    size = max(page_size, 1)
    selected = lines |> Enum.drop(start - 1) |> Enum.take(size)

    header =
      if start == 1 do
        "#{@wht}-------- 文件的顶部 --------\n#{@nor}"
      else
        "#{@hir}-------- 从第 #{start} 行开始 #{length(selected)} 行 --------\n#{@nor}"
      end

    body =
      selected
      |> Enum.with_index(start)
      |> Enum.map_join("\n", fn {line, number} ->
        "#{@nor}#{String.pad_leading(to_string(number), 8)}#{line}"
      end)

    text = header <> body <> "\n"

    if start + size > total do
      {:ok, text <> "#{@wht}阅读完毕。\n#{@nor}"}
    else
      prompt =
        "#{@nor}#{@wht}- 未完(#{@hir}#{total}#{@nor}#{@wht}) - " <>
          "(回车继续，#{@hiy}q#{@nor}#{@wht} 离开，#{@hiy}b#{@nor}#{@wht} 前一页，" <>
          "#{@cyn}<num>#{@nor}#{@wht} 到第 #{@cyn}n#{@nor}#{@wht} 行，" <>
          "#{@hiy}n#{@cyn}<num>#{@nor}#{@wht}显示接下 #{@cyn}n#{@nor}#{@wht} 行)#{@nor}\n"

      {:ok, text <> prompt}
    end
  end

  @doc "按 LPC `more <file>` 读取指定行段；Mix 无交互输入，用 `--line/--page` 表达。"
  def more_file(path, start_line \\ 1, page_size \\ @lines_per_page, opts \\ []) do
    case read_text(path, opts) do
      {:ok, text} ->
        lines = String.split(text, "\n")
        last = if List.last(lines) == "", do: List.delete_at(lines, -1), else: lines
        more(last, start_line, page_size)

      {:error, _} = error ->
        error
    end
  end

  # ---- cd / pwd / mkdir -------------------------------------------------

  @doc "LPC `cd.c`：无参回自己的 `/u/<id>/`，目录不存在时保留 LPC 文案。"
  def cd(arg, opts \\ []) do
    current = cwd(opts)
    target = if arg in [nil, ""], do: user_path(nil, opts), else: resolve_path(current, arg, opts)

    case file_size(target, opts) do
      -2 ->
        with {:ok, disk} <- disk_path(target, opts) do
          put_cwd(ensure_trailing_slash(target), opts)
          {:ok, "当前目录变更为：#{ensure_trailing_slash(target)}\n", disk}
        else
          _ -> {:error, "没有这个目录。\n"}
        end

      _ ->
        {:error, "没有这个目录。\n"}
    end
  end

  def pwd_text(opts \\ []) do
    "Cwd: #{cwd(opts)}\nCwf: #{cwf(opts)}\n"
  end

  def ensure_trailing_slash(path) do
    if String.ends_with?(path, "/"), do: path, else: path <> "/"
  end

  @doc "LPC `mkdir.c`：单层建目录，不静默 `mkdir_p`。"
  def mkdir(arg, opts \\ []) do
    path = resolve_path(cwd(opts), arg, opts)

    with {:ok, disk} <- disk_path(path, opts), :ok <- File.mkdir(disk) do
      {:ok, "Ok.\n"}
    else
      _ -> {:error, "你没有在这里建子目录的权利。\n"}
    end
  end

  # ---- ls ---------------------------------------------------------------

  @doc """
  LPC `ls.c`：解析 `-l` 与路径/通配符，返回排序后的条目。

  目录在前、同名按字典序，与 `ls.c` 的 `sort_list/2` 一致。
  """
  def ls(args, opts \\ []) when is_list(args) do
    {long?, path_arg} = parse_ls_args(args)
    path = resolve_path(cwd(opts), path_arg || ".", opts)

    with {:ok, entries, dir} <- collect_entries(path, opts) do
      if entries == [] and file_size(path, opts) == -2 do
        {:error, "目录(#{ensure_trailing_slash(path)})是空的。\n"}
      else
        entries =
          entries
          |> Enum.sort_by(fn entry -> {not entry.dir?, entry.name} end)

        {:ok, dir, entries, long?}
      end
    end
  end

  defp parse_ls_args(args) do
    long? = Enum.any?(args, &(&1 == "-l"))
    path = args |> Enum.reject(&(&1 == "-l")) |> List.first()
    {long?, path}
  end

  defp collect_entries(path, opts) do
    if String.contains?(path, ["*", "?"]) do
      collect_glob(path, opts)
    else
      with {:ok, disk} <- disk_path(path, opts) do
        cond do
          File.dir?(disk) ->
            entries =
              case File.ls(disk) do
                {:ok, names} -> Enum.map(names, &entry_from_disk(disk, &1, opts))
                {:error, _} -> []
              end

            {:ok, entries, ensure_trailing_slash(path)}

          File.regular?(disk) ->
            dir = path |> Path.dirname() |> ensure_trailing_slash()
            {:ok, [entry_from_disk(Path.dirname(disk), Path.basename(disk), opts)], dir}

          true ->
            {:error, "没有这个目录(#{path})。\n"}
        end
      else
        _ -> {:error, "没有这个目录(#{path})。\n"}
      end
    end
  end

  defp collect_glob(path, opts) do
    with {:ok, disk} <- disk_path(path, opts) do
      matches = Path.wildcard(disk)

      if matches == [] do
        {:error, "没有这个目录(#{path})。\n"}
      else
        dir = path |> Path.dirname() |> ensure_trailing_slash()
        entries = Enum.map(matches, &entry_from_disk(Path.dirname(&1), Path.basename(&1), opts))
        {:ok, entries, dir}
      end
    else
      _ -> {:error, "没有这个目录(#{path})。\n"}
    end
  end

  defp entry_from_disk(parent, name, opts) do
    disk = Path.join(parent, name)
    is_dir = File.dir?(disk)

    size =
      if is_dir do
        -2
      else
        case File.stat(disk) do
          {:ok, stat} -> stat.size
          {:error, _} -> 0
        end
      end

    modified =
      case File.stat(disk) do
        {:ok, %{mtime: mtime}} -> format_ctime(mtime)
        {:error, _} -> ""
      end

    %{
      name: if(is_dir, do: name <> "/", else: name),
      raw_name: name,
      size: size,
      dir?: is_dir,
      writable?: writable?(disk),
      compiled?: compiled?(name, opts),
      modified: modified
    }
  end

  defp writable?(disk) do
    case File.stat(disk) do
      {:ok, %{access: access}} when access in [:read_write, :write] -> true
      _ -> false
    end
  end

  defp compiled?(name, opts) do
    base = name |> Path.rootname()
    build = Path.join(root(opts), "_build")

    case File.ls(build) do
      {:ok, envs} ->
        Enum.any?(envs, fn env ->
          ebin = Path.join([build, env, "lib", "ex_venture", "ebin", base <> ".beam"])
          File.regular?(ebin)
        end)

      {:error, _} ->
        false
    end
  end

  defp format_ctime({{year, month, day}, {hour, minute, second}}) do
    pad = fn value, size -> to_string(value) |> String.pad_leading(size, "0") end

    "#{pad.(year, 4)}-#{pad.(month, 2)}-#{pad.(day, 2)} " <>
      "#{pad.(hour, 2)}:#{pad.(minute, 2)}:#{pad.(second, 2)}"
  end

  defp format_ctime(mtime) when is_integer(mtime) do
    case DateTime.from_unix(mtime) do
      {:ok, datetime} -> DateTime.to_string(datetime)
      {:error, _} -> ""
    end
  end

  defp format_ctime(_mtime), do: ""

  @doc "LPC `ls.c` 的两种输出格式：普通列与 `-l` 详细表。"
  def ls_text(dir, entries, long?, opts \\ [])

  def ls_text(dir, [], _long?, _opts) do
    "目录：#{dir}\n    没有任何档案。\n\n"
  end

  def ls_text(dir, entries, true, _opts) do
    width = entries |> Enum.map(&(String.length(&1.name) + 1)) |> Enum.max(fn -> 5 end)
    syntax = "~s~-#{width}s  ~-8s  ~-8s  ~s\n"

    lines =
      Enum.map(entries, fn entry ->
        color = if entry.writable?, do: @wht, else: @hir
        size = if entry.dir?, do: "<dir>", else: to_string(entry.size)
        loading = if entry.dir? or not entry.compiled?, do: "--------", else: "compiled"

        :io_lib.format(syntax, [
          color,
          entry.name,
          size,
          loading,
          entry.modified
        ])
        |> IO.iodata_to_binary()
      end)

    header =
      :io_lib.format(syntax, [@hiy, "NAME", "SIZE", "LOADING", "MODIFIED TIME"])
      |> IO.iodata_to_binary()

    "目录：#{dir}\n" <> header <> Enum.join(lines) <> @nor
  end

  def ls_text(dir, entries, false, _opts) do
    width = entries |> Enum.map(&(String.length(&1.name) + 1)) |> Enum.max(fn -> 5 end)
    columns = max(1, div(70, width + 6))

    lines =
      entries
      |> Enum.with_index(1)
      |> Enum.map_join(fn {entry, index} ->
        size = if entry.dir?, do: "<dir>", else: "#{div(entry.size + 1023, 1024)}k"

        color =
          cond do
            not entry.writable? -> @hir
            entry.dir? or entry.compiled? -> @wht
            true -> @cyn
          end

        suffix = if rem(index, columns) == 0, do: "\n", else: "  "
        "#{color}#{String.pad_leading(size, 4)} #{entry.name}#{suffix}"
      end)

    "目录：#{dir}\n#{lines}#{@nor}"
  end

  # ---- cp / mv / rm -----------------------------------------------------

  @doc "LPC `cp.c`：单文件复制；`-R` 需要管理员并禁止复制到自身子路径。"
  def cp(src_arg, dst_arg, opts \\ []) do
    recursive? = Keyword.get(opts, :recursive?, false)

    cond do
      recursive? and not Keyword.get(opts, :admin?, false) ->
        {:error, "只有管理员才能使用 -R 参数。\n"}

      true ->
        src = resolve_path(cwd(opts), src_arg, opts)
        dst = resolve_path(cwd(opts), dst_arg, opts)
        copy_resolved(src, dst, recursive?, opts)
    end
  end

  defp copy_resolved(src, dst, recursive?, opts) do
    case file_size(src, opts) do
      -1 ->
        {:error, "没有这个(#{src})文件或目录，无法复制。\n"}

      -2 when not recursive? ->
        {:error, "没有指定 -R 参数，不能复制目录(#{src})。\n"}

      -2 ->
        copy_dir_resolved(src, dst, opts)

      _ ->
        copy_file_resolved(src, dst, opts)
    end
  end

  defp copy_file_resolved(src, dst, opts) do
    dst =
      if file_size(dst, opts) == -2 do
        ensure_trailing_slash(dst) <> Path.basename(src)
      else
        dst
      end

    with {:ok, src_disk} <- disk_path(src, opts),
         {:ok, dst_disk} <- disk_path(dst, opts),
         :ok <- File.cp(src_disk, dst_disk) do
      {:ok, "Ok.\n"}
    else
      _ -> {:error, "你没有足够的读写权利。\n"}
    end
  end

  defp copy_dir_resolved(src, dst, opts) do
    src_prefix = ensure_trailing_slash(src)

    if dst == src or String.starts_with?(dst, src_prefix) do
      {:error, "你不能将一个路径复制到自身或者是子路径中。\n"}
    else
      case file_size(dst, opts) do
        -2 ->
          do_copy_dir(src, ensure_trailing_slash(dst) <> Path.basename(src), opts)

        -1 ->
          do_copy_dir(src, dst, opts)

        _ ->
          {:error, "目录不能复制到文件内，请修正你的目的路径。\n"}
      end
    end
  end

  defp do_copy_dir(src, dst, opts) do
    with {:ok, src_disk} <- disk_path(src, opts),
         {:ok, dst_disk} <- disk_path(dst, opts),
         :ok <- File.mkdir_p(dst_disk) do
      {count, text} = copy_tree(src_disk, dst_disk, src, dst, opts, 0, [])
      {:ok, "#{text}#{@hiy}总共有#{count}个文件被成功复制。\n#{@nor}"}
    else
      _ -> {:error, "你没有足够的读写权利。\n"}
    end
  end

  defp copy_tree(src_disk, dst_disk, src_lpc, dst_lpc, opts, count, stack) do
    if src_lpc in stack do
      {count, ""}
    else
      {:ok, names} = File.ls(src_disk)

      {file_count, file_text} =
        Enum.reduce(names, {count, ""}, fn name, {acc_count, acc_text} ->
          src_child = Path.join(src_disk, name)
          dst_child = Path.join(dst_disk, name)

          if File.dir?(src_child) do
            {acc_count, acc_text}
          else
            case File.cp(src_child, dst_child) do
              :ok -> {acc_count + 1, acc_text}
              {:error, _} -> {acc_count, acc_text}
            end
          end
        end)

      lines =
        Enum.reduce(names, {file_count, file_text}, fn name, {acc_count, acc_text} ->
          src_child = Path.join(src_disk, name)

          if File.dir?(src_child) do
            src_lpc_child = ensure_trailing_slash(src_lpc) <> name
            dst_lpc_child = ensure_trailing_slash(dst_lpc) <> name

            case disk_path(dst_lpc_child, opts) do
              {:ok, verified} ->
                File.mkdir_p(verified)

                {next_count, next_text} =
                  copy_tree(
                    src_child,
                    verified,
                    src_lpc_child,
                    dst_lpc_child,
                    opts,
                    acc_count,
                    [src_lpc | stack]
                  )

                {next_count, acc_text <> next_text}

              {:error, _} ->
                {acc_count, acc_text}
            end
          else
            {acc_count, acc_text}
          end
        end)

      text = "#{@hig}复制目录(#{src_lpc}) -- > (#{dst_lpc})。\n#{@nor}" <> elem(lines, 1)
      {elem(lines, 0), text}
    end
  end

  @doc "LPC `mv.c`：成功返回 Ok，失败保留权限提示。"
  def mv(src_arg, dst_arg, opts \\ []) do
    src = resolve_path(cwd(opts), src_arg, opts)
    dst = resolve_path(cwd(opts), dst_arg, opts)

    if file_size(src, opts) == -1 do
      {:error, "源文件名字错误。\n"}
    else
      with {:ok, src_disk} <- disk_path(src, opts),
           {:ok, dst_disk} <- disk_path(dst, opts),
           :ok <- File.rename(src_disk, dst_disk) do
        {:ok, "Ok.\n"}
      else
        _ -> {:error, "你没有足够的读写权利。\n"}
      end
    end
  end

  @doc "LPC `rm.c`：`-R` 需要管理员、禁止通配符与根目录。"
  def rm(arg, opts \\ []) do
    recursive? = Keyword.get(opts, :recursive?, false)

    cond do
      recursive? and not Keyword.get(opts, :admin?, false) ->
        {:error, "只有管理员才能使用 -R 参数。\n"}

      recursive? and String.contains?(arg, "*") ->
        {:error, "为了安全起见，使用 -R 的参数的时候不能使用通配符。\n"}

      recursive? and resolve_path(cwd(opts), arg, opts) == "/" ->
        {:error, "你不能删除根目录。\n"}

      true ->
        path = resolve_path(cwd(opts), arg, opts)
        remove_resolved(path, recursive?, opts)
    end
  end

  defp remove_resolved(path, true, opts) do
    case disk_path(path, opts) do
      {:ok, disk} when is_binary(disk) ->
        if File.dir?(disk) do
          {count, text} = remove_tree(disk, path, opts, 0)
          {:ok, text <> count_text(count)}
        else
          {:error, "没有这个文件。\n"}
        end

      _ ->
        {:error, "没有这个文件。\n"}
    end
  end

  defp remove_resolved(path, false, opts) do
    with {:ok, disk} <- disk_path(path, opts) do
      cond do
        File.dir?(disk) ->
          case File.rmdir(disk) do
            :ok -> {:ok, count_text(1)}
            {:error, _} -> {:error, "你没有删除该目录的权限或者试图删除一个非空的目录(#{path})。\n"}
          end

        File.regular?(disk) ->
          case File.rm(disk) do
            :ok -> {:ok, count_text(1)}
            {:error, _} -> {:error, "你没有删除(#{path})的权限。\n"}
          end

        true ->
          {:error, "没有这个文件。\n"}
      end
    else
      _ -> {:error, "没有这个文件。\n"}
    end
  end

  defp remove_tree(disk, lpc_path, opts, count) do
    {:ok, names} = File.ls(disk)

    {file_count, text} =
      Enum.reduce(names, {count, ""}, fn name, {acc_count, acc_text} ->
        child = Path.join(disk, name)

        if File.dir?(child) do
          child_lpc = ensure_trailing_slash(lpc_path) <> name

          case disk_path(child_lpc, opts) do
            {:ok, _} ->
              {next_count, next_text} = remove_tree(child, child_lpc, opts, acc_count)
              {next_count, acc_text <> next_text}

            {:error, _} ->
              {acc_count, acc_text}
          end
        else
          case File.rm(child) do
            :ok -> {acc_count + 1, acc_text}
            {:error, _} -> {acc_count, acc_text}
          end
        end
      end)

    text = "#{@hir}删除目录(#{ensure_trailing_slash(lpc_path)})。\n#{@nor}" <> text
    File.rmdir(disk)
    {file_count, text}
  end

  defp count_text(0), do: "没有删除任何文件。\n"
  defp count_text(count), do: "#{@hiy}总共有#{count}个文件被成功删除。\n#{@nor}"

  # ---- edit -------------------------------------------------------------

  @doc "LPC `edit.c`：记录 cwf、占用编辑器并写审计日志；不在这里启动外部编辑器。"
  def edit(path_arg, opts \\ []) do
    admin? = Keyword.get(opts, :admin?, false)
    edit_enabled? = admin? or Keyword.get(opts, :edit_enabled?, false)

    cond do
      not edit_enabled? -> {:error, "你不能编辑这个文件。\n"}
      editing?(opts) -> {:error, "你已经在使用编辑器了。\n"}
      true -> prepare_edit(path_arg, opts)
    end
  end

  defp prepare_edit(nil, _opts), do: {:error, "指令格式：edit <档名>\n"}

  defp prepare_edit(path_arg, opts) do
    path = resolve_path(cwd(opts), path_arg, opts)

    with {:ok, disk} <- disk_path(path, opts) do
      put_cwf(path, opts)
      put_editing(true, opts)
      log_edit(path, opts)
      {:ok, disk}
    else
      _ -> {:error, "你不能编辑这个文件。\n"}
    end
  end

  def finish_edit(opts \\ []) do
    put_editing(false, opts)
  end

  def audit_log(opts \\ []) do
    Keyword.get(opts, :log_file, Path.join(state_dir(opts), "edit.log"))
  end

  def log_edit(path, opts \\ []) do
    log = audit_log(opts)
    File.mkdir_p!(Path.dirname(log))

    entry =
      "{{#{log_time()}} #{current_user(opts)} edit #{path} " <>
        "from #{Keyword.get(opts, :from, "mix")}.\n"

    File.write!(log, entry, [:append])
    :ok
  end

  defp log_time do
    DateTime.utc_now() |> DateTime.to_string()
  end
end
