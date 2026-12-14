defmodule Kantele.Admin.SecurityState do
  @moduledoc """
  Task #8 W3：LPC `BAN_D` / `LOGIN_D` 安全管理状态与数据读取。

  与既有 `Kantele.Admin.Security`（`grant.c` 授权注册表）分开，避免覆盖其 ETS 语义。

  LPC 侧 `ban` 把名单写进 `/adm/etc/banned_sites`，`wizlock` / `madlock`
  是不落盘的运行时状态。EX 侧：

    * 禁止名单写仓库文件 `data/banned_sites`，格式与 LPC 一致（一行一条）。
    * `wizlock` / `madlock` 写 OTP application env，重启即回到 0/false。
    * 留言板目录来自 `data/boards.json`，由 LPC `/clone/board/*.c` 全量生成。
  """

  alias Kantele.Admin.Access
  alias Kantele.Character.{Presence, Records}

  @ban_file "data/banned_sites"
  @boards_file "data/boards.json"
  @wizlock_key :w3_wizlock_level
  @madlock_key :w3_madlock

  # ---- banned sites ----------------------------------------------------

  def ban_sites(opts \\ []) do
    path = Keyword.get(opts, :file, @ban_file)

    case File.read(path) do
      {:ok, text} ->
        text
        |> String.split("\n", trim: true)
        |> Enum.map(&String.trim/1)
        |> Enum.reject(fn line -> line == "" or String.starts_with?(line, "#") end)

      {:error, _} ->
        []
    end
  end

  @doc "LPC `BAN_D->add_site/1`：去重后追加一条 IP / C 段规则。"
  def add_ban_site(site, opts \\ []) when is_binary(site) do
    sites = ban_sites(opts)

    if site in sites do
      :ok
    else
      path = Keyword.get(opts, :file, @ban_file)
      content = Enum.join(sites ++ [site], "\n") <> "\n"
      File.write!(path, content)
      :ok
    end
  end

  @doc "LPC `BAN_D->remove_site/1`：删除一条规则并重写名单。"
  def remove_ban_site(site, opts \\ []) when is_binary(site) do
    path = Keyword.get(opts, :file, @ban_file)
    sites = ban_sites(opts) |> Enum.reject(&(&1 == site))
    File.write!(path, (sites ++ [""]) |> Enum.join("\n"))
    :ok
  end

  @doc "LPC `ban.c`：只接受完整 IP 或最后一段为 `*` 的 C 类网段。"
  def valid_site?(site) when is_binary(site) do
    Regex.match?(~r/^\d+(?:\.\d+){3}$/, site) or
      Regex.match?(~r/^\d+\.\d+\.\d+\.\*$/, site)
  end

  def valid_site?(_), do: false

  @doc "LPC `BAN_D->is_banned/1`：按段匹配，`*` 可匹配任意一段。"
  def banned?(ip, opts \\ [])

  def banned?(nil, _opts), do: false

  def banned?(ip, opts) when is_binary(ip) do
    Enum.any?(ban_sites(opts), &match_site?(&1, ip))
  end

  defp match_site?(pattern, ip) do
    pattern_parts = String.split(pattern, ".")
    ip_parts = String.split(ip, ".")

    length(pattern_parts) == length(ip_parts) and
      Enum.zip(pattern_parts, ip_parts)
      |> Enum.all?(fn
        {"*", _} -> true
        {pattern_part, ip_part} -> pattern_part == ip_part
      end)
  end

  # ---- wizlock / madlock -----------------------------------------------

  def wizlock, do: Application.get_env(:ex_venture, @wizlock_key, 0)

  def set_wizlock(level) when is_integer(level) and level >= 0 do
    Application.put_env(:ex_venture, @wizlock_key, level)
    :ok
  end

  def set_wizlock(_), do: :error

  def madlock?, do: Application.get_env(:ex_venture, @madlock_key, false) == true

  def set_madlock(value) when is_boolean(value) do
    Application.put_env(:ex_venture, @madlock_key, value)
    :ok
  end

  @doc """
  解析 `wizlock` 参数；保留 LPC SECURITY_D 的 0–5 级刻度。

  EX 只有 0–3 级，因此 `immortal/apprentice/wizard` 折到 LPC 的 1/2/3，
  `arch`=4、`admin`=5；数值参数原样保留。
  """
  def parse_level(value) when is_integer(value) and value >= 0, do: {:ok, value}

  def parse_level(value) when is_binary(value) do
    value = String.trim(value)

    cond do
      value in ["player", "(player)"] ->
        {:ok, 0}

      value in ["immortal", "(immortal)"] ->
        {:ok, 1}

      value in ["apprentice", "(apprentice)"] ->
        {:ok, 2}

      value in ["wizard", "(wizard)"] ->
        {:ok, 3}

      value in ["arch", "(arch)"] ->
        {:ok, 4}

      value in ["admin", "(admin)"] ->
        {:ok, 5}

      true ->
        case Integer.parse(value) do
          {level, ""} when level >= 0 -> {:ok, level}
          _ -> :error
        end
    end
  end

  def parse_level(_), do: :error

  @doc "把 EX 的 0–3 级映射到 LPC 0–5 刻度，供 `set_wizlock` 的 level 比较使用。"
  def caller_lpc_level(character) do
    case Access.wiz_level(character) do
      0 -> 0
      1 -> 3
      2 -> 4
      3 -> 5
      level -> level
    end
  end

  # ---- blockade ---------------------------------------------------------

  @doc """
  LPC `blockade.c`：先上 madlock，再逐个保存在线角色；任一个失败就解锁并报错。
  """
  def blockade(opts \\ []) do
    targets = Keyword.get(opts, :targets) || Presence.characters()
    saver = Keyword.get(opts, :saver, &Records.save/1)
    set_madlock(true)

    failures =
      Enum.filter(targets, fn character ->
        case safe_save(saver, character) do
          :ok -> false
          _ -> true
        end
      end)

    if failures == [] do
      {:ok, length(targets)}
    else
      set_madlock(false)
      {:error, length(failures)}
    end
  end

  defp safe_save(saver, character) do
    saver.(character)
  rescue
    _ -> :error
  catch
    _, _ -> :error
  end

  # ---- boards -----------------------------------------------------------

  @doc "LPC `get_dir(\"/clone/board/\")` 的 EX 等价：读取生成好的留言板目录。"
  def boards(opts \\ []) do
    path = Keyword.get(opts, :boards_file, @boards_file)

    case File.read(path) do
      {:ok, text} ->
        case Jason.decode(text, keys: :atoms) do
          {:ok, list} when is_list(list) -> list
          _ -> []
        end

      {:error, _} ->
        []
    end
  end

  def find_board(index, opts \\ []) do
    case Integer.parse(to_string(index)) do
      {number, ""} when number >= 1 -> Enum.at(boards(opts), number - 1)
      _ -> nil
    end
  end

  @doc "LPC `RANK_D->query_rank/1` 的巫师等级部分。"
  def rank(character) do
    case Access.wiz_level(character) do
      level when level >= 3 -> "\e[1;33m【管理员】\e[0m"
      2 -> "\e[1;33m【高级巫师】\e[0m"
      1 -> "\e[1;33m【巫师】\e[0m"
      _ -> ""
    end
  end
end
