defmodule Kantele.Character.Quest2Command do
  @moduledoc """
  任务日志：`quest2 [<编号> | <编号> -d | -s | <编号> -s]`

  对应 LPC `cmds/usr/quest2.c`。列表、详情、放弃、已解决详情和巫师查看他人
  分支按原版顺序与文案实现；静态任务的任务名、等级、说明、奖励和击杀/物品
  要求来自 `Kantele.Quest.Static`。
  """

  use Kalevala.Character.Command

  alias Kalevala.Character.Conn
  alias Kantele.Admin.Access
  alias Kantele.Character.{CommandView, PlayerMeta}
  alias Kantele.Character.Presence
  alias Kantele.Character.Records
  alias Kantele.Quest
  alias Kantele.Quest.Static

  @sep String.duplicate("─", 60)
  @double String.duplicate("═", 60)

  def run(conn, %{"arg" => arg}) do
    arg = String.trim(arg || "")

    cond do
      match = Regex.run(~r/^(\S+)\s+(\d+)\s+-s$/, arg) ->
        [_, id, index] = match
        solved_detail_for(conn, id, String.to_integer(index))

      match = Regex.run(~r/^(\d+)\s+-([ds])$/, arg) ->
        [_, index, control] = match
        handle_control(conn, String.to_integer(index), control)

      match = Regex.run(~r/^(\S+)\s+-s$/, arg) ->
        [_, id] = match

        if wizard?(conn) do
          solved_list_for(conn, id)
        else
          fail(conn, "沒有這個控制項哦。\n")
        end

      match = Regex.run(~r/^(\S+)\s+(\d+)$/, arg) ->
        [_, id, index] = match

        if wizard?(conn) do
          detail_for(conn, id, String.to_integer(index))
        else
          fail(conn, "你要查哪一個编号的任务？\n")
        end

      Regex.match?(~r/^\d+$/, arg) ->
        detail(conn, String.to_integer(arg))

      arg == "-s" ->
        solved_list(conn)

      Regex.match?(~r/^\S+$/, arg) ->
        if wizard?(conn) do
          list_for(conn, arg)
        else
          fail(conn, "你要查哪一個编号的任务？\n")
        end

      true ->
        fail(conn, "你要查哪一個编号的任务？\n")
    end
  end

  def run(conn, _params), do: list(conn, current_character(conn))

  def run_bare(conn, _params), do: list(conn, current_character(conn))

  # ---- LPC list ----

  defp list(conn, character) do
    todo = quest_state(character) |> Quest.get_todo_list()
    rows = build_list_rows(todo)

    text =
      "╭" <>
        @double <>
        "╮\n" <>
        "║" <>
        String.duplicate(" ", 60) <>
        "║\n" <>
        "║" <>
        pad_right("笑傲江湖·任务日志", 54) <>
        " " <>
        pad_left("#{map_size(todo)}", 2) <>
        "/40║\n" <>
        "║" <>
        String.duplicate(" ", 60) <>
        "║\n" <>
        "╠" <>
        @double <>
        "╣\n" <>
        "║" <>
        String.duplicate(" ", 60) <>
        "║\n" <>
        "║编号  等级  任务                                            ║\n" <>
        "║" <>
        @sep <>
        "║\n" <>
        rows <>
        "║" <>
        @sep <>
        "║\n" <>
        "║" <>
        pad_left("#{character.name} ＠", 60) <>
        "║\n" <>
        "╰" <> @double <> "╯\n"

    render_msg(conn, text)
  end

  defp build_list_rows(todo) do
    todo
    |> Enum.with_index(1)
    |> Enum.map_join("", fn {{file, _progress}, i} ->
      level = Static.level(file)
      name = quest_name(file)

      "║ " <>
        pad_left("#{i}", 2) <>
        "    " <>
        pad_left("#{level}", 2) <>
        "   " <>
        pad_right(name, 48) <> "║\n"
    end)
  end

  # ---- LPC detail ----

  defp detail(conn, index), do: detail(conn, index, wizard?(conn))

  defp detail(conn, index, show_file?) do
    character = current_character(conn)
    todo = quest_state(character) |> Quest.get_todo_list()

    case Enum.at(Enum.to_list(todo), index - 1) do
      nil ->
        conn

      {file, progress} ->
        name =
          if show_file?,
            do: quest_name(file) <> " " <> to_string(file),
            else: quest_name(file)

        text =
          @sep <>
            "\n" <>
            pad_right(name, 60) <>
            "\n" <>
            @sep <>
            "\n\n" <>
            static_detail(file) <>
            build_progress(:kill, file, progress) <>
            build_progress(:item, file, progress) <>
            "\n任务奖励：\n" <> static_reward_text(file) <> @sep <> "\n"

        render_msg(conn, text)
    end
  end

  defp build_progress(:kill, file, progress),
    do: build_progress("已殺死：", Static.kill(file), :killed, file, progress)

  defp build_progress(:item, file, progress),
    do: build_progress("已取得：", Static.item(file), :item, file, progress)

  defp build_progress(_header, requirements, _kind, _file, _progress)
       when is_map(requirements) and map_size(requirements) == 0,
       do: ""

  defp build_progress(header, requirements, kind, file, progress) do
    header <>
      Enum.map_join(requirements, "", fn {id, need} ->
        current = progress_count(progress, kind, id)
        "  #{Static.label(file, id)}(#{id})： #{current}/#{need}\n"
      end)
  end

  defp progress_count(progress, kind, id) do
    values = Map.get(progress, kind) || %{}
    Map.get(values, id) || Map.get(values, String.to_atom(id)) || 0
  end

  # ---- LPC giveup ----

  defp handle_control(conn, index, "d") do
    character = current_character(conn)
    todo = quest_state(character) |> Quest.get_todo_list()

    case Enum.at(Enum.to_list(todo), index - 1) do
      nil ->
        conn

      {file, _progress} ->
        if Static.no_give_up?(file) do
          render_msg(conn, "任务 #{quest_name(file)} 不可放弃。\n")
        else
          new_state = Quest.del_todo(quest_state(character), file)
          meta = PlayerMeta.put_quests(character.meta, new_state)
          new_character = %{character | meta: meta}
          new_conn = put_character(conn, new_character)

          new_conn
          |> render_msg("你放弃了 #{quest_name(file)} 任务。\n")
          |> save()
        end
    end
  end

  defp handle_control(conn, index, "s"), do: solved_detail(conn, index)

  defp handle_control(conn, _index, _control), do: fail(conn, "沒有這個控制項哦。\n")

  # ---- LPC solved list/detail ----

  defp solved_list(conn), do: solved_list(conn, current_character(conn))

  defp solved_list(conn, character) do
    solved = quest_state(character) |> Quest.get_solved()

    rows =
      solved
      |> Enum.with_index(1)
      |> Enum.map_join("", fn {file, i} ->
        marker = if Static.repeatable?(file), do: "*", else: " "
        level = Static.level(file)

        "║" <>
          marker <>
          pad_left("#{i}", 3) <>
          "   " <>
          pad_left("#{level}", 2) <>
          "   " <>
          pad_right(quest_name(file), 48) <> "║\n"
      end)

    text =
      "╭" <>
        @double <>
        "╮\n" <>
        "║" <>
        String.duplicate(" ", 60) <>
        "║\n" <>
        "║" <>
        pad_right("已完成的任务列表", 60) <>
        "║\n" <>
        "║" <>
        String.duplicate(" ", 60) <>
        "║\n" <>
        "╠" <>
        @double <>
        "╣\n" <>
        "║" <>
        String.duplicate(" ", 60) <>
        "║\n" <>
        "║编号  等级  任务                                            ║\n" <>
        "║" <>
        @sep <>
        "║\n" <>
        rows <>
        "║" <>
        @sep <>
        "║\n" <>
        "║" <>
        pad_left("#{character.name} ＠", 60) <>
        "║\n" <>
        "╰" <> @double <> "╯\n"

    render_msg(conn, text)
  end

  defp solved_detail(conn, index) do
    character = current_character(conn)
    solved = quest_state(character) |> Quest.get_solved()

    case Enum.at(solved, index - 1) do
      nil ->
        conn

      file ->
        text =
          @sep <>
            "\n" <>
            pad_right(quest_name(file), 60) <>
            "\n" <>
            @sep <>
            "\n\n" <>
            static_detail(file) <>
            "\n任务奖励：\n" <> static_reward_text(file) <> @sep <> "\n"

        render_msg(conn, text)
    end
  end

  # ---- 巫师查看他人 ----

  defp list_for(conn, id) do
    case find_player(conn, id) do
      nil -> fail(conn, "沒有這個玩家。\n")
      player -> list(conn, player)
    end
  end

  defp detail_for(conn, id, index) do
    show_file? = wizard?(conn)

    case find_player(conn, id) do
      nil ->
        fail(conn, "沒有這個玩家。\n")

      player ->
        conn
        |> with_player(player)
        |> detail(index, show_file?)
    end
  end

  defp solved_list_for(conn, id) do
    case find_player(conn, id) do
      nil -> fail(conn, "沒有這個玩家。\n")
      player -> solved_list(conn, player)
    end
  end

  defp solved_detail_for(conn, id, index) do
    case find_player(conn, id) do
      nil -> fail(conn, "沒有這個玩家。\n")
      player -> conn |> with_player(player) |> solved_detail(index)
    end
  end

  defp with_player(conn, player), do: %{conn | character: player}

  defp find_player(conn, id) do
    players = Map.get(conn.private, :quest2_players) || Presence.characters()
    Enum.find(players, &(Map.get(&1, :name) == id or Map.get(&1, :id) == id))
  end

  defp wizard?(conn), do: Access.wizardp(conn.character)

  # ---- helpers ----

  defp current_character(conn), do: conn.private.update_character || conn.character

  defp quest_state(character), do: PlayerMeta.quests(character.meta)

  defp quest_name(file) do
    name = Static.name(file)
    if is_binary(name) and name != "", do: name, else: to_string(file)
  end

  defp static_detail(file) do
    detail = Static.detail(file)
    if is_binary(detail) and detail != "", do: detail, else: "任务：#{file}\n"
  end

  defp static_reward_text(file) do
    text = Static.reward_text(file)
    if is_binary(text) and text != "", do: text, else: "完成任务后返回任务发布人处领取。\n"
  end

  defp pad_left(text, width) do
    text = to_string(text)
    String.duplicate(" ", max(0, width - String.length(text))) <> text
  end

  # LPC sprintf("%-Ns") 按字节补位；保留原版列宽。
  defp pad_right(text, width) do
    text = to_string(text)
    text <> String.duplicate(" ", max(0, width - byte_size(text)))
  end

  defp render_msg(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp fail(conn, text), do: render_msg(conn, text)

  defp save(conn) do
    Records.save(current_character(conn))
    conn
  end
end
