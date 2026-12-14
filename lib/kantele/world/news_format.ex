defmodule Kantele.World.NewsFormat do
  @moduledoc """
  新闻系统格式化工具（对应 LPC `adm/single/simul_efun/ansi.c` 与
  `adm/daemons/newsd.c::done_post` 的颜色/签名/日期处理）。
  """

  alias Kantele.World.GameTime.Calendar

  @foreground %{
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
    "NOR" => "\e[0m"
  }

  @background %{
    "BBLK" => "\e[40m",
    "BRED" => "\e[41m",
    "BGRN" => "\e[42m",
    "BYEL" => "\e[43m",
    "BBLU" => "\e[44m",
    "BMAG" => "\e[45m",
    "BCYN" => "\e[46m",
    "HBRED" => "\e[1;41m",
    "HBGRN" => "\e[1;42m",
    "HBYEL" => "\e[1;43m",
    "HBBLU" => "\e[1;44m",
    "HBMAG" => "\e[1;45m",
    "HBCYN" => "\e[1;46m"
  }

  @special %{
    "U" => "\e[4m",
    "BLINK" => "\e[5m",
    "REV" => "\e[7m",
    "HIREV" => "\e[1;7m",
    "BOLD" => "\e[1m"
  }

  @nor "\e[0m"

  @doc "LPC `NOR`：重置颜色码。"
  def nor, do: @nor

  @doc "LPC `filter_color(arg)`：去掉 ANSI 颜色码。"
  def filter_color(arg) when is_binary(arg) do
    Regex.replace(~r/\e\[[0-9;]*m/, arg, "")
  end

  @doc "LPC `color_filter(content)`：把 `$XXX$` 占位符替换为 ANSI 码（不追加 NOR）。"
  def color_filter(content) when is_binary(content) do
    content
    |> replace_codes(@foreground)
    |> replace_codes(@background)
    |> replace_codes(@special)
  end

  @doc """
  LPC `trans_color(arg, raw)`：`$XXX$` 转 ANSI 并追加 `NOR`。

  - `raw = 0`：仅前景色
  - `raw = 1`：前景色 + 背景色
  - `raw = 2`：前景色 + 背景色 + 特殊效果
  """
  def trans_color(arg, raw \\ 0) when is_binary(arg) do
    arg = replace_codes(arg, @foreground)

    arg =
      if raw >= 1, do: replace_codes(arg, @background), else: arg

    arg =
      if raw >= 2, do: replace_codes(arg, @special), else: arg

    arg <> @nor
  end

  defp replace_codes(text, codes) do
    Enum.reduce(codes, text, fn {name, code}, acc ->
      String.replace(acc, "$#{name}$", code)
    end)
  end

  @doc """
  LPC `newsd.c::done_post` 的签名追加逻辑（与 `bboard.c::done_post` 相同）。

  1. 签名编号 `n` 为 0 时取 `env/default_sign`；
  2. 指定编号未设定时，回退到 `env/sign1..4` 中第一个字符串值；
  3. 签名里的字面 `\\n` 转为换行，再做 `trans_color(sign, 1)`；
  4. 按正文末尾换行情况补 `\\n\\n` / `\\n` / 直接拼接。
  """
  def apply_sign(text, character, sign_index) when is_binary(text) do
    n =
      case sign_index do
        value when is_integer(value) and value > 0 -> value
        _ -> env_int(character, "default_sign")
      end

    sign =
      case sign_at(character, n) do
        value when is_binary(value) ->
          value

        _ ->
          Enum.find_value(1..4, fn i ->
            case sign_at(character, i) do
              value when is_binary(value) -> value
              _ -> nil
            end
          end)
      end

    if is_binary(sign) do
      sign =
        sign
        |> String.replace("\\n", "\n")
        |> trans_color(1)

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

  @doc "LPC `ctime(t)[0..9]`：如 `\"Sat Jan  1\"`（10 字符）。"
  def ctime_date(time) when is_integer(time) do
    dt = Calendar.real_datetime(time)
    weekday = Enum.at(~w(Sun Mon Tue Wed Thu Fri Sat), rem(Date.day_of_week(dt), 7))
    month = Enum.at(~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec), dt.month - 1)
    "#{weekday} #{month} #{String.pad_leading(to_string(dt.day), 2)}"
  end

  def ctime_date(_), do: "Thu Jan  1"
end
