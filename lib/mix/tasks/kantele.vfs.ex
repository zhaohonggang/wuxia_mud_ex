defmodule Mix.Tasks.Kantele.Vfs do
  @moduledoc """
  LPC 巫师文件工具的 Mix 入口（Task #8 W4）。

  ## 用法

      mix kantele.vfs <command> [args] [options]

  ## 命令

    * `pwd`                     —— 显示 LPC 风格 cwd / cwf
    * `cd [path]`               —— 切换当前目录，无参回 `/u/<user>/`
    * `ls [-l] [path]`          —— 列目录，`-l` 显示大小/编译状态/修改时间
    * `cat <file>`              —— 显示文件，超过 32000 字节改用 `more`
    * `more <file>`             —— 30 行分页，支持 `--line N --page N`
    * `mkdir <dir>`             —— 建立单层目录
    * `cp [-R] <src> <dst>`     —— 复制文件；`-R` 递归复制目录（需 `--admin`）
    * `mv <src> <dst>`          —— 改名/移动
    * `rm [-R] <path>`          —— 删除；`-R` 需 `--admin --force`
    * `edit <file>`             —— 记录 cwf/审计并用 `$EDITOR` 打开文件

  ## 选项

    * `--root DIR`         —— LPC 根 `/` 对应的仓库根（默认当前工作目录）
    * `--user ID`          —— LPC `getuid(this_player())` 的等价 ID
    * `--state-dir DIR`    —— cwd/cwf/编辑占用状态目录
    * `--admin`            —— 等价于 LPC `is_root()`，允许 `-R` 与 `edit`
    * `--edit-enabled`     —— 只放开 `edit`，不授予管理员权限
    * `--line N --page N`  —— `more` 起始行与显示行数
    * `--force`            —— `rm -R` 的显式确认

  LPC 的 `start_more_file/1` 是交互式输入；Mix 任务用 `--line/--page` 显式表达同一
  分页状态，`Kantele.Admin.Vfs.more/3` 保留每页行号与提示文案。
  """

  use Mix.Task

  @shortdoc "LPC wizard VFS commands as Mix tasks"

  alias Kantele.Admin.Vfs

  @switches [
    root: :string,
    user: :string,
    state_dir: :string,
    log_file: :string,
    admin: :boolean,
    edit_enabled: :boolean,
    recursive: :boolean,
    long: :boolean,
    line: :integer,
    page: :integer,
    force: :boolean,
    editor: :string,
    help: :boolean
  ]

  @aliases [R: :recursive, l: :long]

  @impl Mix.Task
  def run(args) do
    {command, rest} = extract_command(args)
    {opts, positional, invalid} = OptionParser.parse(rest, strict: @switches, aliases: @aliases)

    cond do
      command in [nil, "help"] or opts[:help] ->
        Mix.shell().info(@moduledoc)

      invalid != [] ->
        Mix.shell().error("未知参数：#{inspect(invalid)}")

      true ->
        dispatch(command, positional, build_opts(opts))
    end
  end

  defp extract_command([]), do: {nil, []}
  defp extract_command([command | rest]), do: {command, rest}

  defp build_opts(opts) do
    opts
    |> Enum.reject(fn {_key, value} -> is_nil(value) or value == false end)
    |> Keyword.put(:admin?, !!opts[:admin])
    |> Keyword.put(:recursive?, !!opts[:recursive])
  end

  defp dispatch("pwd", _args, opts) do
    emit(Vfs.pwd_text(opts))
  end

  defp dispatch("cd", args, opts) do
    case Vfs.cd(List.first(args), opts) do
      {:ok, text, _disk} -> emit(text)
      {:error, text} -> emit(text)
    end
  end

  defp dispatch("ls", args, opts) do
    args = if opts[:long], do: ["-l" | args], else: args

    case Vfs.ls(args, opts) do
      {:ok, dir, entries, long?} -> emit(Vfs.ls_text(dir, entries, long?, opts))
      {:error, text} -> emit(text)
    end
  end

  defp dispatch("cat", args, opts) do
    case Vfs.cat(List.first(args), opts) do
      {:ok, text} -> emit(text)
      {:error, text} -> emit(text)
    end
  end

  defp dispatch("more", args, opts) do
    case args do
      [] ->
        emit("指令格式 : more <档名>|<对象名> \n")

      [path | _] ->
        line = Keyword.get(opts, :line, 1)
        page = Keyword.get(opts, :page, 30)

        case Vfs.more_file(path, line, page, opts) do
          {:ok, text} -> emit(text)
          {:error, text} -> emit(text)
        end
    end
  end

  defp dispatch("mkdir", args, opts) do
    case Vfs.mkdir(List.first(args), opts) do
      {:ok, text} -> emit(text)
      {:error, text} -> emit(text)
    end
  end

  defp dispatch("cp", args, opts) do
    case args do
      [src, dst] ->
        case Vfs.cp(src, dst, opts) do
          {:ok, text} -> emit(text)
          {:error, text} -> emit(text)
        end

      _ ->
        emit("格式错误！\n指令格式 : cp [-R] <文件|路径名> <目的文件|目的路径名>\n")
    end
  end

  defp dispatch("mv", args, opts) do
    case args do
      [src, dst] ->
        case Vfs.mv(src, dst, opts) do
          {:ok, text} -> emit(text)
          {:error, text} -> emit(text)
        end

      _ ->
        emit("指令格式: mv <原档名> <目标档名> \n")
    end
  end

  defp dispatch("rm", [target], opts) do
    if opts[:recursive?] and !opts[:force] do
      emit("使用 rm -R 必须显式加 --force 确认。\n")
    else
      case Vfs.rm(target, opts) do
        {:ok, text} -> emit(text)
        {:error, text} -> emit(text)
      end
    end
  end

  defp dispatch("rm", _args, _opts) do
    emit("指令格式 : rm [-R] 档案名\n")
  end

  defp dispatch("edit", args, opts) do
    case Vfs.edit(List.first(args), opts) do
      {:ok, disk} -> open_editor(disk, opts)
      {:error, text} -> emit(text)
    end
  end

  defp dispatch(command, _args, _opts) do
    Mix.shell().error("未知的 kantele.vfs 命令：#{command}")
  end

  defp open_editor(disk, opts) do
    editor = Keyword.get(opts, :editor) || System.get_env("EDITOR") || "notepad"

    case String.split(editor, ~r/\s+/, trim: true) do
      [] ->
        Vfs.finish_edit(opts)
        emit("没有可用的编辑器。\n")

      [command | tail] ->
        result =
          try do
            {_output, status} =
              System.cmd(command, tail ++ [disk], into: "", stderr_to_stdout: true)

            status
          rescue
            _ -> :error
          end

        Vfs.finish_edit(opts)

        if result == 0 do
          :ok
        else
          emit("编辑器返回错误：#{inspect(result)}\n")
        end
    end
  end

  defp emit(text) when is_binary(text) do
    Mix.shell().info(String.trim_trailing(text, "\n"))
  end
end
