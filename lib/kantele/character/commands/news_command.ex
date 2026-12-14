defmodule Kantele.Character.NewsCommand do
  @moduledoc """
  新闻命令：`news [<编号>|new|next|all] | search <title|author|document> <关键词> |
  post <标题> [with <签名编号>] | discard <编号>`

  对应 LPC `cmds/usr/news.c`（守护进程 `adm/daemons/newsd.c`）。

  语义要点（逐条对齐 LPC）：
  - 冷却：仅非巫师受 3 秒限制（`temp/last_news`），通过后统一写入当前时间；
  - `news`：列出未读新闻（从最新向旧，遇已读即停）；`news all`：列出全部新闻；
    两者之后都输出阅读/搜索指令格式提示；
  - `news <编号>`：按 `time` 升序的 1-based 序号阅读，并更新 `last_read_news`；
  - `news new` / `news next`：阅读第一条 `time > last_read_news` 的新闻；
  - `news search <title|author|document> <关键词>`：倒序子串匹配，最多显示 100 条；
  - `news post <标题> [with <n>]`：版本发布站点 + 巫师 + 交互检查，进入
    `NewsEditorController` 编辑正文，完成后追加签名、写入并广播江湖传闻；
  - `news discard <编号>` / `del`：仅作者本人或 admin 可删。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.Controllers.NewsEditorController
  alias Kantele.Character.Records
  alias Kantele.World.NewsFormat
  alias Kantele.World.NewsService

  @hic "\e[1;36m"
  @hig "\e[1;32m"
  @hiy "\e[1;33m"
  @him "\e[1;35m"
  @wht "\e[37m"
  @cyn "\e[36m"
  @nor "\e[0m"

  @c_num ~w(零 一 二 三 四 五 六 七 八 九)
  @rule76 String.duplicate("-", 76)
  @rule78 String.duplicate("-", 78)

  def run(conn, %{"arg" => arg}) do
    arg = arg || ""
    character = current_character(conn)
    now = System.system_time(:second)
    last_news = temp_last_news(character)

    if not Access.wizardp(character) and now - last_news < 3 do
      reply(conn, "系统气喘嘘地叹道：慢慢来 ....\n")
    else
      conn = put_temp_last_news(conn, character, now)
      dispatch(conn, String.trim(arg))
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  # ---- 命令分发 ----

  defp dispatch(conn, arg) do
    cond do
      arg == "" or arg == "all" ->
        conn
        |> show_news(arg != "all")
        |> reply(help_hint())

      String.starts_with?(arg, "discard ") ->
        do_discard(conn, after_prefix(arg, "discard "))

      String.starts_with?(arg, "del ") ->
        do_discard(conn, after_prefix(arg, "del "))

      String.starts_with?(arg, "post ") ->
        do_post(conn, after_prefix(arg, "post "))

      String.starts_with?(arg, "add ") ->
        do_post(conn, after_prefix(arg, "add "))

      String.starts_with?(arg, "search ") ->
        do_search(conn, after_prefix(arg, "search "))

      String.starts_with?(arg, "find ") ->
        do_search(conn, after_prefix(arg, "find "))

      true ->
        do_read(conn, arg)
    end
  end

  defp after_prefix(arg, prefix) do
    String.trim_leading(String.replace_prefix(arg, prefix, ""))
  end

  defp help_hint do
    @hic <>
      "阅读新闻指令格式：" <>
      @hiy <>
      "news " <>
      @nor <>
      "<" <>
      @hiy <>
      "new" <>
      @nor <>
      "|" <>
      @hiy <>
      "all" <>
      @nor <>
      "|" <>
      @hiy <>
      "新闻编号" <>
      @nor <>
      ">\n" <>
      @hic <>
      "搜索新闻指令格式：" <>
      @hig <>
      "news search " <>
      @nor <>
      "<" <>
      @hig <>
      "title" <>
      @nor <>
      "|" <>
      @hig <>
      "author" <>
      @nor <>
      "|" <>
      @hig <>
      "document" <>
      @nor <>
      "> <" <>
      @him <>
      "关键字" <>
      @nor <>
      "|" <>
      @him <>
      "关键词" <>
      @nor <>
      ">\n"
  end

  # ---- 列表 ----

  defp show_news(conn, raw) do
    character = current_character(conn)
    notes = NewsService.all_notes()

    if notes == [] do
      reply(conn, "目前没有任何新闻。\n")
    else
      last_read = last_read_news(character) || 0
      total = length(notes)

      entries =
        notes
        |> Enum.with_index(1)
        |> Enum.reverse()
        |> Enum.reduce_while([], fn {note, ordinal}, acc ->
          cond do
            raw and note.time <= last_read ->
              {:halt, acc}

            true ->
              line = list_line(note, ordinal, last_read)
              {:cont, [line | acc]}
          end
        end)

      cond do
        # LPC：raw 模式第一条（最新）就已读 → 直接输出「没有任何未读过的新闻」
        raw and entries == [] ->
          reply(
            conn,
            @wht <>
              "武林中总共发布过" <>
              @hiy <>
              chinese_number(total) <>
              @nor <>
              @wht <>
              "条新闻，目前没有任何未读过的新闻。\n" <>
              @nor
          )

        true ->
          header =
            @wht <>
              "目前武林中的最新消息如下。\n" <>
              @hic <> "≡" <> @hiy <> @rule76 <> @hic <> "≡\n" <> @nor

          footer = @hic <> "≡" <> @hiy <> @rule76 <> @hic <> "≡\n" <> @nor

          reply(conn, header <> (entries |> Enum.reverse() |> Enum.join()) <> footer)
      end
    end
  end

  defp list_line(note, ordinal, last_read) do
    color = if note.time > last_read, do: @hiy, else: ""

    "#{color} [#{pad_leading(ordinal, 3)}]#{@nor} " <>
      "#{pad_trailing(note.title, 40)} #{author_string(note)}" <>
      "#{@wht}『 #{@cyn}#{NewsFormat.ctime_date(note.time)}#{@nor}#{@wht} 』#{@nor}\n"
  end

  # ---- 阅读 ----

  defp do_read(conn, arg) do
    character = current_character(conn)
    notes = NewsService.all_notes()

    cond do
      notes == [] ->
        reply(conn, "目前没有任何新闻。\n")

      arg == "" ->
        reply(conn, "你想读那一条新闻？\n")

      true ->
        last_read = last_read_news(character) || 0

        case resolve_read_number(arg, notes, last_read) do
          :invalid ->
            reply(conn, "你要读第几条新闻？\n")

          num when num < 1 or num > length(notes) ->
            reply(conn, "没有这条新闻。\n")

          num ->
            note = Enum.at(notes, num - 1)

            header =
              @hic <>
                "≡" <>
                @hiy <>
                @rule76 <>
                @hic <>
                "≡\n" <>
                @nor <>
                " [#{num}] #{pad_trailing(note.title, 40)} #{author_string(note)}" <>
                "#{@wht}『 #{@cyn}#{NewsFormat.ctime_date(note.time)}#{@nor}#{@wht} 』\n" <>
                @hic <> "≡" <> @hiy <> @rule76 <> @hic <> "≡\n\n" <> @nor

            conn = maybe_update_last_read(conn, character, note.time, last_read)
            reply(conn, header <> note.content)
        end
    end
  end

  defp resolve_read_number(arg, notes, last_read) do
    cond do
      arg in ["new", "next"] ->
        if last_read <= 0 do
          1
        else
          case Enum.find_index(notes, fn note -> note.time > last_read end) do
            nil -> length(notes) + 1
            index -> index + 1
          end
        end

      true ->
        case Regex.run(~r/^(\d+)/, arg) do
          [_, n] -> String.to_integer(n)
          _ -> :invalid
        end
    end
  end

  defp maybe_update_last_read(conn, character, note_time, last_read) do
    if note_time > last_read do
      meta = character.meta
      env = Map.get(meta, :env) || %{}
      updated = %{character | meta: %{meta | env: Map.put(env, :last_read_news, note_time)}}
      Records.save(updated)
      put_character(conn, updated)
    else
      conn
    end
  end

  # ---- 搜索 ----

  defp do_search(conn, arg) do
    character = current_character(conn)
    notes = NewsService.all_notes()
    arg = String.trim(arg)

    cond do
      notes == [] ->
        reply(conn, "目前没有任何新闻。\n")

      arg == "" ->
        reply(conn, "你想搜索那一条新闻？\n")

      true ->
        case Regex.run(~r/^(\S+)\s+(\S+)/, arg) do
          [_, topic, keyword] when topic in ["title", "author", "document"] ->
            do_search_with(conn, character, notes, topic, keyword)

          _ ->
            reply(conn, "你只能搜索标题(title)、作者(author)、内容(document)。\n")
        end
    end
  end

  defp do_search_with(conn, character, notes, topic, keyword) do
    label = search_label(topic)
    last_read = last_read_news(character) || 0

    header =
      "根据 #{@hiy}#{keyword}#{@nor} 搜索 #{@hiy}#{label}#{@nor} 得到如下符合条件新闻：\n" <>
        @hic <> "≡" <> @hiy <> @rule78 <> @hic <> "≡\n" <> @nor

    footer = @hic <> "≡" <> @hiy <> @rule78 <> @hic <> "≡\n" <> @nor

    {entries, count, overflow?} =
      notes
      |> Enum.with_index(1)
      |> Enum.reverse()
      |> Enum.reduce_while({[], 0, false}, fn {note, ordinal}, {acc, j, _overflow} ->
        if search_match?(note, topic, keyword) do
          j = j + 1

          line =
            "#{if note.time > last_read, do: @hiy, else: ""}[#{pad_leading(ordinal, 3)}]#{@nor} " <>
              "#{pad_trailing(note.title, 40)} #{pad_leading(author_string(note), 16)} " <>
              "(#{NewsFormat.ctime_date(note.time)})\n"

          acc = [line | acc]

          if j > 99 do
            {:halt, {acc, j, true}}
          else
            {:cont, {acc, j, false}}
          end
        else
          {:cont, {acc, j, false}}
        end
      end)

    cond do
      count == 0 ->
        reply(
          conn,
          "根据 #{@hiy}#{keyword}#{@nor} 搜索 #{@hiy}#{label}#{@nor} 没有找到符合要求的新闻。\n"
        )

      true ->
        overflow =
          if overflow? do
            @hiy <>
              "\n由于搜索到的结果太多，因此只显示一百条新闻，请使用更明确的关键字|词。\n" <> @nor
          else
            ""
          end

        reply(conn, header <> Enum.join(Enum.reverse(entries)) <> overflow <> footer)
    end
  end

  defp search_label("title"), do: "标题"
  defp search_label("author"), do: "作者"
  defp search_label("document"), do: "内容"

  defp search_match?(note, "title", keyword), do: String.contains?(note.title || "", keyword)

  defp search_match?(note, "author", keyword),
    do: String.contains?(author_string(note), keyword)

  defp search_match?(note, "document", keyword),
    do: String.contains?(note.content || "", keyword)

  # ---- 删除 ----

  defp do_discard(conn, arg) do
    character = current_character(conn)
    notes = NewsService.all_notes()

    case Regex.run(~r/^(\d+)/, String.trim(arg)) do
      [_, n] ->
        num = String.to_integer(n)

        if num < 1 or num > length(notes) do
          reply(conn, "没有这条新闻。\n")
        else
          note = Enum.at(notes, num - 1)

          if note.author_id != character.id and not Access.adminp(character) do
            reply(conn, "只有天神才能去掉他人发布的新闻。\n")
          else
            case NewsService.delete_note(num) do
              :ok -> reply(conn, "你删除了第 #{num} 条新闻。\n")
              _ -> reply(conn, "没有这条新闻。\n")
            end
          end
        end

      _ ->
        reply(conn, "你想去掉拿一条新闻？\n")
    end
  end

  # ---- 发布 ----

  defp do_post(conn, arg) do
    character = current_character(conn)
    arg = String.trim(arg)

    cond do
      not release_server?(conn) ->
        reply(conn, "只有在版本发布的站点才能发布新闻。\n")

      not (Access.wizardp(character) and interactive?(character)) ->
        reply(conn, "只有巫师才能发布新闻。\n")

      arg == "" ->
        reply(conn, "发布新闻请指定一个标题。\n")

      true ->
        {title_raw, sign_index} = parse_post_arg(arg)

        title =
          if String.replace(title_raw, " ", "") == "" do
            "无标题"
          else
            NewsFormat.color_filter(title_raw) <> NewsFormat.nor()
          end

        editor = %{
          title: title,
          author_name: character.name,
          author_id: character.id,
          time: System.system_time(:second),
          sign_index: sign_index,
          lines: []
        }

        conn
        |> put_private(:news_editor, editor)
        |> put_controller(NewsEditorController)
        |> assign(:prompt, false)
    end
  end

  # LPC `sscanf(arg, "%s with %d", arg, n) != 2 → n = 0`：
  # 仅单字标题 + ` with <数字>` 才解析出签名编号。
  defp parse_post_arg(arg) do
    case Regex.run(~r/^(\S+)\s+with\s+(\d+)\s*$/, arg) do
      [_, title, n] -> {title, String.to_integer(n)}
      _ -> {arg, 0}
    end
  end

  defp release_server?(conn) do
    Map.get(
      conn.private || %{},
      :release_server,
      Application.get_env(:ex_venture, :release_server, false)
    ) == true
  end

  # LPC `interactive(me)`：在线玩家有连接进程
  defp interactive?(%{pid: pid}), do: is_pid(pid)
  defp interactive?(_), do: false

  # ---- 工具 ----

  defp current_character(conn), do: conn.private.update_character || conn.character

  defp temp_last_news(character) do
    temp = Map.get(character.meta, :temp) || %{}
    Map.get(temp, "last_news") || Map.get(temp, :last_news) || 0
  end

  defp put_temp_last_news(conn, character, now) do
    meta = character.meta
    temp = Map.get(meta, :temp) || %{}
    updated = %{character | meta: %{meta | temp: Map.put(temp, "last_news", now)}}
    put_character(conn, updated)
  end

  defp last_read_news(character) do
    env = Map.get(character.meta, :env) || %{}

    case Map.get(env, :last_read_news) || Map.get(env, "last_read_news") do
      value when is_integer(value) -> value
      _ -> nil
    end
  end

  defp author_string(note), do: "#{note.author_name}-#{note.author_id}"

  defp pad_leading(value, width), do: String.pad_leading(to_string(value), width)
  defp pad_trailing(value, width), do: String.pad_trailing(to_string(value), width)

  defp put_private(conn, key, value) do
    %{conn | private: Map.put(conn.private, key, value)}
  end

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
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
