defmodule Kantele.Character.WenxuanCommand do
  @moduledoc """
  文选命令：`wenxuan [new|<年份> [编号]] | add <编号> from <留言板> | del <年份> <编号>`

  对应 LPC `cmds/std/wenxuan.c`（守护进程 `adm/daemons/analectad.c`）。

  语义要点（逐条对齐 LPC）：
  - `wenxuan`：列出本年度文选；本年度为空时列出已有文选的年份。
  - `wenxuan <年份>`：列出该年度文选。
  - `wenxuan <年份> <序号>`：阅读该年度第 `<序号>` 篇（1-based）。
  - `wenxuan new [年份]`：阅读该年度最早一篇**未读**文选（按
    `analecta_last_read/<year>` 与 `add_time` 判定），并更新已读时间。
  - `wenxuan add <序号> from <留言板>`：巫师在房间内找到留言板，把第 `<序号>`
    张留言（1-based）加入本年度文选。
  - `wenxuan del <年份> <序号>`：巫师删除该年度第 `<序号>` 篇文选。
  - `wenxuan convert <目录>`：旧版文件文选导入；EX 以 DB 存储，改由
    `mix kantele.import_analecta` 离线执行，游戏内给出提示。

  已读时间持久化在 `character.meta.env[:analecta_last_read]`（LPC
  `set("analecta_last_read/<year>", add_time)`，随 `Records.save/1` 落盘）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.Records
  alias Kantele.World.AnalectaService
  alias Kantele.World.BoardService
  alias Kantele.World.GameTime.Calendar
  alias Kantele.World.Item
  alias Kantele.World.Room

  @hic "\e[1;36m"
  @hiw "\e[1;37m"
  @wht "\e[37m"
  @cyn "\e[36m"
  @hiy "\e[1;33m"
  @nor "\e[0m"

  @mud_name "炎黃群俠傳"
  @intermud_name "YHMUD"
  @rule String.duplicate("-", 92)

  @help """
  指令格式 : wenxuan [ [ 年度 ] <序号> ]
                      [ add <留言序号> [ from <留言板> ] ]
                      [ del <年度> <序号> ]
                      [ new [ 年度 ] ]
                      [ convert <目录> ]

  本指令提供文选的阅读、增加和删除。阅读时，除本年文选不需要
  指定年度外，其他的都要指定年度。 比如阅读 2000 年第 3 号文
  选，即输入 wenxuan 2000 3。 使用 new 参数可以阅读你尚未阅
  读的新文选。
  巫师可以使用 new 参数来添加文选，del 参数来删除文选。 删除
  文选需要指定年度和序号，添加文选则必须指定所在房间的留言板
  ID，如：
      客栈留言板(board) [ 4 张留言 ]
  使用 wenxuan add 1 from board，就可以把客栈留言板的第一号
  留言添加到本年度文选中。

  可以使用 convert参数将指定目录下所有的旧版本文选数据转换成
  新版本的数据。
  """

  def run(conn, %{"arg" => arg}) do
    arg = String.trim(arg || "")
    year = current_year()

    cond do
      arg == "new" or match?({:ok, _}, parse_new_year(arg)) ->
        new_year = parse_new_year(arg)
        new_year = if new_year == :ok, do: year, else: elem(new_year, 1)
        show_new(conn, new_year)

      match?({:ok, _, _}, parse_add(arg)) ->
        {:ok, index, board_name} = parse_add(arg)
        add_from_board(conn, year, index, board_name)

      match?({:ok, _, _}, parse_del(arg)) ->
        {:ok, del_year, index} = parse_del(arg)
        delete_analecta(conn, del_year, index)

      match?({:ok, _}, parse_convert(arg)) ->
        {:ok, dir} = parse_convert(arg)
        convert_legacy(conn, dir)

      arg == "" ->
        case AnalectaService.query_analecta_list(year) do
          [] -> show_other_years(conn, year)
          list -> list_year(conn, year, list)
        end

      match?({:ok, _, _}, parse_two_numbers(arg)) ->
        {:ok, read_year, index} = parse_two_numbers(arg)
        read_by_ordinal(conn, read_year, index)

      match?({:ok, _}, parse_number(arg)) ->
        {:ok, number} = parse_number(arg)
        show_single_number(conn, number)

      true ->
        # LPC：未识别参数时，若本年度没有文选则走「列出有文选的年份」分支，
        # 否则才显示帮助。
        case AnalectaService.query_analecta_list(year) do
          [] -> show_other_years(conn, year)
          _ -> reply(conn, @help)
        end
    end
  end

  def run(conn, %{}) do
    run(conn, %{"arg" => ""})
  end

  # ---- 参数解析（对应 LPC sscanf 的前缀匹配语义） ----

  defp parse_new_year("new"), do: :ok

  defp parse_new_year(arg) do
    case Regex.run(~r/^new\s+(\d+)/, arg) do
      [_, year] -> {:ok, String.to_integer(year)}
      _ -> :error
    end
  end

  defp parse_add(arg) do
    case Regex.run(~r/^add\s+(\d+)\s+from\s+(\S+)/, arg) do
      [_, index, board_name] -> {:ok, String.to_integer(index), board_name}
      _ -> :error
    end
  end

  defp parse_del(arg) do
    case Regex.run(~r/^del\s+(\d+)\s+(\d+)/, arg) do
      [_, year, index] -> {:ok, String.to_integer(year), String.to_integer(index)}
      _ -> :error
    end
  end

  defp parse_convert(arg) do
    case Regex.run(~r/^convert\s+(\S+)/, arg) do
      [_, dir] -> {:ok, dir}
      _ -> :error
    end
  end

  defp parse_two_numbers(arg) do
    case Regex.run(~r/^(\d+)\s+(\d+)/, arg) do
      [_, year, index] -> {:ok, String.to_integer(year), String.to_integer(index)}
      _ -> :error
    end
  end

  defp parse_number(arg) do
    case Regex.run(~r/^(\d+)/, arg) do
      [_, number] -> {:ok, String.to_integer(number)}
      _ -> :error
    end
  end

  # ---- new：阅读最早一篇未读文选 ----

  defp show_new(conn, year) do
    case AnalectaService.query_analecta_list(year) do
      [] ->
        reply(
          conn,
          "#{@cyn} 现在 #{@wht}#{year}#{@cyn} 没有任何新的文选供你阅读。\n#{@nor}"
        )

      list ->
        last_read = analecta_last_read(conn.character, year)

        unread =
          list
          |> Enum.with_index(1)
          |> Enum.find(fn {analecta, _ordinal} ->
            AnalectaService.add_time(analecta) > last_read
          end)

        case unread do
          nil ->
            reply(
              conn,
              "#{@cyn} 现在 #{@wht}#{year}#{@cyn} 年没有任何新的文选供你阅读。\n#{@nor}"
            )

          {analecta, ordinal} ->
            show_analecta(conn, year, ordinal, analecta)
        end
    end
  end

  # ---- 列表 ----

  defp list_year(conn, year, list) do
    last_read = analecta_last_read(conn.character, year)

    lines =
      list
      |> Enum.with_index(1)
      |> Enum.map(fn {analecta, ordinal} ->
        list_line(analecta, ordinal, last_read)
      end)
      |> Enum.join()

    text =
      "#{@hic}#{@mud_name}(#{@hiw}#{@intermud_name}#{@hic})文章选集：\n" <>
        "#{@nor}#{@wht}#{@rule}\n#{@nor}" <>
        "#{@cyn}年度 #{@wht}#{year}#{@cyn} 的文选有：\n\n#{@nor}" <>
        lines <>
        "#{@wht}#{@rule}#{@nor}\n"

    reply(conn, text)
  end

  defp list_line(analecta, ordinal, last_read) do
    is_new = if AnalectaService.add_time(analecta) > last_read, do: @hiy, else: ""

    "#{@cyn} #{is_new}[#{@nor}#{@wht}#{pad_leading(ordinal, 3)}#{@cyn}#{is_new}]#{@nor}" <>
      "#{@cyn} #{pad_trailing(analecta.subject, 30)} #{@wht}" <>
      "#{pad_leading(author_string(analecta), 20)} [ #{@cyn}#{ctime_date(analecta.time)} " <>
      "#{@wht}]#{@nor}\n"
  end

  # LPC：`sscanf(arg, "%d", i)` —— 单数字按「年份」处理；该年度没有文选时报错。
  # （LPC 源码中「本年度第 i 号」的 else-if 分支因 `sizeof(analectas)` 恒为 0
  #   而不可达，此处不实现。）
  defp show_single_number(conn, number) do
    case AnalectaService.query_analecta_list(number) do
      [] ->
        reply(
          conn,
          "#{@cyn} 没有 #{@wht}#{number}#{@cyn} 这个年度或者本年这个序号的文选。\n#{@nor}"
        )

      list ->
        list_year(conn, number, list)
    end
  end

  defp show_other_years(conn, current_year) do
    years = AnalectaService.list_years() -- [current_year]

    case years do
      [] ->
        reply(conn, "#{@cyn} 现在还没有任何文章被收集。\n#{@nor}")

      years ->
        joined = Enum.map_join(years, "#{@cyn}、#{@wht}", &to_string/1)

        reply(
          conn,
          "#{@cyn} 现在有 #{@wht}#{joined}#{@cyn} 这 #{@wht}#{length(years)}#{@cyn} " <>
            "年的文选供阅读。\n#{@nor}"
        )
    end
  end

  # ---- 阅读 ----

  defp read_by_ordinal(conn, year, index) do
    case AnalectaService.query_analecta_list(year) do
      [] ->
        reply(conn, "#{@cyn} 没有 #{@wht}#{year}#{@cyn} 这个年度的文选。\n#{@nor}")

      list ->
        if index < 1 or length(list) < index do
          reply(
            conn,
            "#{@cyn} 年度 #{@wht}#{year}#{@cyn} 没有 #{@wht}#{index}#{@cyn} 这个序号的文选。\n#{@nor}"
          )
        else
          show_analecta(conn, year, index, Enum.at(list, index - 1))
        end
    end
  end

  defp show_analecta(conn, year, ordinal, analecta) do
    header =
      "#{@cyn} [#{@wht}#{pad_leading(ordinal, 3)}#{@cyn}] " <>
        "#{pad_trailing(analecta.subject, 36)} " <>
        "#{@wht}#{pad_leading(author_string(analecta), 15)} [ " <>
        "#{@cyn}#{ctime_date(analecta.time)} #{@wht}|#{@cyn} #{analecta.board}#{@wht} ]\n\n#{@nor}"

    body =
      case analecta.content do
        content when is_binary(content) and content != "" ->
          if String.ends_with?(content, "\n"), do: content, else: content <> "\n"

        _ ->
          "#{@cyn}此文无任何内容。\n#{@nor}"
      end

    conn = mark_read(conn, year, AnalectaService.add_time(analecta))
    reply(conn, header <> body <> "#{@wht}#{@rule}#{@nor}\n")
  end

  defp mark_read(conn, year, add_time) do
    character = conn.character
    last_read = analecta_last_read(character, year)

    if add_time > last_read do
      meta = character.meta
      env = Map.get(meta, :env) || %{}

      read_map =
        Map.get(env, :analecta_last_read) || Map.get(env, "analecta_last_read") || %{}

      read_map =
        read_map
        |> Map.put(year, add_time)
        |> Map.put(to_string(year), add_time)

      new_env = Map.put(env, :analecta_last_read, read_map)
      new_character = %{character | meta: %{meta | env: new_env}}

      Records.save(new_character)
      put_character(conn, new_character)
    else
      conn
    end
  end

  defp analecta_last_read(character, year) do
    env = Map.get(character.meta, :env) || %{}

    read_map =
      Map.get(env, :analecta_last_read) || Map.get(env, "analecta_last_read") || %{}

    case Map.get(read_map, year) || Map.get(read_map, to_string(year)) do
      value when is_integer(value) -> value
      _ -> 0
    end
  end

  # ---- add：从房间留言板添加留言进入本年度文选 ----

  defp add_from_board(conn, year, index, board_name) do
    if not wizard?(conn.character) do
      reply(conn, "#{@cyn} 你尚无权力添加文选。\n#{@nor}")
    else
      case find_board(conn, board_name) do
        nil ->
          reply(conn, "#{@cyn} 这里没有 #{@wht}#{board_name}#{@cyn} 这块留言板。\n#{@nor}")

        %{board: board} ->
          notes = BoardService.notes(board.board_id)

          if index < 1 or length(notes) < index do
            reply(conn, "#{@cyn} 没有这张留言。\n#{@nor}")
          else
            note = Enum.at(notes, index - 1)
            {author_name, author_id} = split_author(note.author)

            data = %{
              subject: note.title,
              author_name: author_name,
              author_id: author_id,
              time: note.time,
              content: note.msg,
              board: board.name,
              source_board: board.board_id,
              source_note_index: index
            }

            case AnalectaService.add_analecta(year, data) do
              :ok ->
                reply(
                  conn,
                  "#{@cyn} 已经成功的添加了#{board.name}的 #{@wht}#{index}#{@cyn} 号留言进入本年度文选。\n#{@nor}"
                )

              {:error, _reason} ->
                reply(conn, "#{@cyn} 添加文选失败。\n#{@nor}")
            end
          end
      end
    end
  end

  defp find_board(conn, name) do
    conn
    |> room_item_instances()
    |> Enum.find_value(fn instance ->
      item = Item.instance_item(instance)
      board = BoardService.board_of_item(item)

      if board && board_matches?(item, board, name) do
        %{item: item, board: board}
      end
    end)
  end

  defp board_matches?(item, board, name) do
    Item.matches?(item, name) or
      name == board.key or
      name == board.board_id or
      name in (Map.get(board, :aliases) || [])
  end

  defp room_item_instances(conn) do
    case Map.get(conn, :private) do
      %{room: room} when is_map(room) ->
        case Map.get(room, :item_instances) do
          list when is_list(list) -> list
          _ -> room_item_instances_from_process(conn)
        end

      _ ->
        room_item_instances_from_process(conn)
    end
  end

  defp room_item_instances_from_process(conn) do
    case Map.get(conn, :character) do
      %{room_id: room_id} when is_binary(room_id) -> Room.item_instances_by_id(room_id)
      _ -> []
    end
  end

  defp split_author(author) when is_binary(author) do
    case String.split(author, "-", parts: 2) do
      [name, id] -> {name, id}
      [name] -> {name, ""}
      _ -> {author, ""}
    end
  end

  defp split_author(_), do: {"", ""}

  # ---- del：删除指定年度指定序号文选 ----

  defp delete_analecta(conn, year, index) do
    if not wizard?(conn.character) do
      reply(conn, "#{@cyn} 你尚无权力删除文选。\n#{@nor}")
    else
      case AnalectaService.delete_analecta(year, index) do
        :ok ->
          reply(
            conn,
            "#{@cyn} 年度 #{@wht}#{year}#{@cyn} 编号 #{@wht}#{index}#{@cyn} 的文选已经被成功删除。\n#{@nor}"
          )

        {:error, _} ->
          reply(
            conn,
            "#{@cyn} 没有 #{@wht}#{year}#{@cyn} 这个年度的文选或该年度没有 #{@wht}#{index}" <>
              "#{@cyn} 这个序号的文选。\n#{@nor}"
          )
      end
    end
  end

  # ---- convert：旧版文件文选导入（EX 改为离线 Mix 任务） ----

  defp convert_legacy(conn, dir) do
    if File.dir?(dir) do
      reply(
        conn,
        "#{@cyn} EX 的文选存储于数据库，不再使用旧版文件格式；" <>
          "请运行 `mix kantele.import_analecta #{dir}` 完成转换。\n#{@nor}"
      )
    else
      reply(conn, "#{@cyn} 没有 #{@wht}#{dir}#{@cyn} 这个目录可供转换。\n#{@nor}")
    end
  end

  # ---- 工具 ----

  defp current_year do
    Calendar.real_localtime(System.system_time(:second)).year
  end

  defp wizard?(character), do: Access.wizardp(character)

  defp author_string(%{author_name: name, author_id: id}), do: "#{name}-#{id}"

  # 对应 C `ctime(t)[0..9]`：如 "Sat Jan  1"（星期 + 月 + 空格补两位日）
  defp ctime_date(time) when is_integer(time) do
    dt = Calendar.real_datetime(time)
    weekday = Enum.at(~w(Sun Mon Tue Wed Thu Fri Sat), rem(Date.day_of_week(dt), 7))
    month = Enum.at(~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec), dt.month - 1)
    "#{weekday} #{month} #{String.pad_leading(to_string(dt.day), 2)}"
  end

  defp ctime_date(_), do: "Thu Jan  1"

  defp pad_leading(value, width), do: String.pad_leading(to_string(value), width)
  defp pad_trailing(value, width), do: String.pad_trailing(to_string(value), width)

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
