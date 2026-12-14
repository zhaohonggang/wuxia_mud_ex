defmodule Kantele.World.NewsPrompt do
  @moduledoc """
  登录新闻提示（对应 LPC `adm/daemons/newsd.c::prompt_user`）。

  LPC `logind.c::enter_world` 在玩家登录后调用 `NEWS_D->prompt_user(user)`：
  - 首次（无 `last_read_news`）：输出欢迎语并把 `last_read_news` 置为当前时间；
  - 已有记录：统计未读条数（从最新向旧，遇已读即停），
    全部已读提示「你目前没有未曾阅读过的新闻。」，否则提示未读条数。

  说明：LPC 在已有记录的登录分支里还会 `start_call_out` 安排 `auto_notice`
  定时提醒；EX 由 `Kantele.Character.NewsAutoNoticeEvent` 承接（登录流程在
  本模块返回后启动首次提醒）。
  """

  alias Kantele.World.NewsService

  @hig "\e[1;32m"
  @hiy "\e[1;33m"
  @wht "\e[37m"
  @nor "\e[0m"

  @mud_name "炎黃群俠傳"
  @c_num ~w(零 一 二 三 四 五 六 七 八 九)

  @doc """
  处理玩家登录时的新闻提示。

  返回 `{text_or_nil, character}`：`text_or_nil` 为需要输出给玩家的文本
  （无提示时为 `nil`）；`character` 在首次登录写入 `last_read_news` 时已更新，
  调用方负责落盘（`Records.save/1`）。
  """
  def on_login(character) do
    now = System.system_time(:second)

    case last_read_news(character) do
      nil ->
        text =
          @hig <>
            "\n欢迎您进入" <>
            @mud_name <>
            @hig <>
            "，今后请使用" <>
            @hiy <>
            " news " <>
            @hig <>
            "命令查阅发布的新闻信息。\n" <> @nor

        {text, put_last_read_news(character, now)}

      last_read ->
        notes = NewsService.all_notes()
        total = count_unread(notes, last_read)

        cond do
          notes == [] ->
            {nil, character}

          total == 0 ->
            {@wht <> "\n你目前没有未曾阅读过的新闻。\n" <> @nor, character}

          true ->
            text =
              @wht <>
                "\n你目前一共有" <>
                @hiy <>
                chinese_number(total) <>
                @nor <>
                @wht <>
                "条新闻还没有阅读，请使用(" <>
                @hiy <>
                "news" <>
                @nor <>
                @wht <>
                ")命令阅读。\n" <> @nor

            {text, character}
        end
    end
  end

  @doc "读取 `last_read_news`（不存在返回 nil）。"
  def last_read_news(character) do
    env = get_in_env(character)

    case Map.get(env, :last_read_news) || Map.get(env, "last_read_news") do
      value when is_integer(value) and value > 0 -> value
      _ -> nil
    end
  end

  defp put_last_read_news(character, time) do
    meta = character.meta
    env = Map.get(meta, :env) || %{}
    %{character | meta: %{meta | env: Map.put(env, :last_read_news, time)}}
  end

  defp get_in_env(%{meta: meta}) when is_map(meta), do: Map.get(meta, :env) || %{}
  defp get_in_env(_), do: %{}

  # LPC：`num = sizeof(notes); while (num--) if (notes[num]["time"] > last_read_time) total++; else break;`
  defp count_unread(notes, last_read) do
    notes
    |> Enum.reverse()
    |> Enum.reduce_while(0, fn note, total ->
      if note.time > last_read, do: {:cont, total + 1}, else: {:halt, total}
    end)
  end

  # chinesed.c chinese_number 逐条移植（0..<10000 覆盖新闻条数）
  defp chinese_number(i) when i < 0, do: "负" <> chinese_number(-i)
  defp chinese_number(i) when i < 11, do: Enum.at(@c_num, i)
  defp chinese_number(i) when i < 20, do: "十" <> Enum.at(@c_num, i - 10)

  defp chinese_number(i) when i < 100 do
    if rem(i, 10) != 0 do
      Enum.at(@c_num, div(i, 10)) <> "十" <> Enum.at(@c_num, rem(i, 10))
    else
      Enum.at(@c_num, div(i, 10)) <> "十"
    end
  end

  defp chinese_number(i) when i < 1000 do
    case rem(i, 100) do
      0 -> Enum.at(@c_num, div(i, 100)) <> "百"
      r when r < 10 -> Enum.at(@c_num, div(i, 100)) <> "百零" <> chinese_number(r)
      r -> Enum.at(@c_num, div(i, 100)) <> "百" <> chinese_number(r)
    end
  end

  defp chinese_number(i) when i < 10_000 do
    case rem(i, 1000) do
      0 -> Enum.at(@c_num, div(i, 1000)) <> "千"
      r when r < 100 -> Enum.at(@c_num, div(i, 1000)) <> "千零" <> chinese_number(r)
      r -> Enum.at(@c_num, div(i, 1000)) <> "千" <> chinese_number(r)
    end
  end

  defp chinese_number(i) do
    case rem(i, 10_000) do
      0 -> chinese_number(div(i, 10_000)) <> "万"
      r when r < 1000 -> chinese_number(div(i, 10_000)) <> "万零" <> chinese_number(r)
      r -> chinese_number(div(i, 10_000)) <> "万" <> chinese_number(r)
    end
  end
end
