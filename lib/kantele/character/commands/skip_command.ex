defmodule Kantele.Character.SkipCommand do
  @moduledoc """
  历史消息跳过：`skip` / `skip all` / `.`（LPC `cmds/usr/skip.c`）。

  LPC 语义：

  - 裸 `skip`：从接收方 `temp["tell_list"]` 移除头条，显示下一条历史消息，
    并把发送者写入 `reply`；若 drain 后缓冲为空，清空 tell_list + reply，
    提示「现在没有任何历史消息了。」
  - `skip all`：把全部历史消息拼接后显示，清空 tell_list + reply。
  - 空缓冲：提示「你现在并收到没有任何消息。」
  - `.` 为 skip 的完全别名。

  EX 用 `character.meta.temp["tell_list"]` 对应 LPC `query_temp("tell_list")`，
  由 `TellEvent.echo/2` 在每条 tell 到达时追记（`maybe_record_tell/4`，上限 12 条）。
  `reply` 走 `meta.reply_to` 字段（与 `tell`/`reply` 现有机制一致）。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView

  @empty_buffer "你现在并收到没有任何消息。\n"
  @drained "现在没有任何历史消息了。\n"
  @all_header "以下是你收到的所有信息：\n"

  def run(conn, params) do
    arg = Map.get(params, "arg", "") |> to_string() |> String.trim()

    cond do
      arg == "all" -> show_all(conn)
      true -> skip_one(conn)
    end
  end

  defp show_all(conn) do
    character = character(conn)
    tell_list = Map.get(character.meta.temp, "tell_list", [])

    cond do
      is_list(tell_list) and length(tell_list) > 0 ->
        msg =
          Enum.reduce(tell_list, @all_header, fn entry, acc ->
            text = Map.get(entry, "text", "")
            acc <> text
          end)

        conn
        |> clear_buffer(character)
        |> render(CommandView, "text", %{text: msg})
        |> prompt(CommandView, "prompt", %{})

      true ->
        conn
        |> render(CommandView, "text", %{text: @empty_buffer})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  defp skip_one(conn) do
    character = character(conn)
    temp = character.meta.temp
    tell_list = Map.get(temp, "tell_list")

    cond do
      # tell_list 存在且非空：取出首条合法条目并消费
      Map.has_key?(temp, "tell_list") and is_list(tell_list) and length(tell_list) > 0 ->
        {next_entry, cleaned} = find_next(tell_list)

        cond do
          next_entry ->
            new_temp = Map.put(temp, "tell_list", cleaned)
            new_meta = Map.put(character.meta, :temp, new_temp)
            new_meta = Map.put(new_meta, :reply_to, Map.get(next_entry, "name"))

            conn = put_character(conn, %{character | meta: new_meta})

            conn
            |> render(CommandView, "text", %{text: Map.get(next_entry, "text", "")})
            |> prompt(CommandView, "prompt", %{})

          true ->
            # 已经没有任何合法消息了：tell_list 设为 []（保留 key，标记"已排空"）
            new_temp = Map.put(temp, "tell_list", [])
            new_meta = Map.put(character.meta, :temp, new_temp)
            new_meta = Map.put(new_meta, :reply_to, nil)

            conn = put_character(conn, %{character | meta: new_meta})

            conn
            |> render(CommandView, "text", %{text: @drained})
            |> prompt(CommandView, "prompt", %{})
        end

      # tell_list 存在但为空（已 drain 过）→ 已无历史消息
      Map.has_key?(temp, "tell_list") ->
        conn = clear_buffer(conn, character)

        conn
        |> render(CommandView, "text", %{text: @drained})
        |> prompt(CommandView, "prompt", %{})

      # tell_list 从未设置过（从未收到过 tell）→ 空缓冲
      true ->
        conn = clear_buffer(conn, character)

        conn
        |> render(CommandView, "text", %{text: @empty_buffer})
        |> prompt(CommandView, "prompt", %{})
    end
  end

  # LPC 逐条校验 info（arrayp && size>=3 && 3 个字符串），非法条目剔除；
  # 找到首条合法的即停。EX 条目为 %{"name", "id", "text"} map。
  defp find_next(list) do
    case list do
      [] ->
        {nil, []}

      [entry | rest] ->
        if valid_entry?(entry) do
          {entry, rest}
        else
          find_next(rest)
        end
    end
  end

  defp valid_entry?(entry) when is_map(entry) do
    is_binary(Map.get(entry, "name")) and
      is_binary(Map.get(entry, "id")) and
      is_binary(Map.get(entry, "text"))
  end

  defp valid_entry?(_), do: false

  defp clear_buffer(conn, character) do
    # LPC skip 会 delete_temp("tell_list") + delete_temp("reply")
    new_temp = Map.delete(character.meta.temp, "tell_list")
    new_meta = Map.put(character.meta, :temp, new_temp)
    new_meta = Map.put(new_meta, :reply_to, nil)
    put_character(conn, %{character | meta: new_meta})
  end
end
