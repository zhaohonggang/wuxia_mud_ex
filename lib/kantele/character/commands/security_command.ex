defmodule Kantele.Character.SecurityCommand do
  @moduledoc """
  Task #8 W3：`cmds/arch/{ban,blockade,kickout,wizlock,board}.c` 的安全管理命令。

  权限门全部对齐 LPC：

    * `ban` / `kickout` / `wizlock` / `board`：`(arch)`，LPC 校验失败静默返回。
    * `blockade`：`(arch)` 或 `(admin)`，失败有明确 LPC 文案。

  跨进程操作只发事件（kickout）或直接调用状态层（ban/wizlock/blockade/board），
  不在命令进程里终止别人的连接。
  """

  use Kalevala.Character.Command

  import Kalevala.Character.Conn, only: [render: 4]

  alias Kalevala.Event
  alias Kantele.Admin.{Access, SecurityState}
  alias Kantele.Character.{CommandView, PlayerMeta, Presence, Teleport}
  alias Kantele.Character.WizardDiagnostics
  alias Kantele.Communication
  alias Kantele.World.ZoneCache

  @hiy "\e[1;33m"
  @nor "\e[0m"

  @doc "LPC `cmds/arch/ban.c`：列出/增删禁止登录的 IP 与 C 段。"
  def ban(conn, params) do
    if arch?(conn) do
      case params["arg"] || params["rest"] do
        nil ->
          reply(conn, ban_list_text(SecurityState.ban_sites(ban_opts(conn))))

        arg when is_binary(arg) ->
          cond do
            match?(<<"+", _::binary>>, arg) ->
              with [_, site] <- Regex.run(~r/^\+\s+(\S+)$/, arg) do
                if SecurityState.valid_site?(site) do
                  SecurityState.add_ban_site(site, ban_opts(conn))
                  reply(conn, "Ok.\n")
                else
                  reply(conn, "你只能禁止一个IP地址或是一个C类网段(?.?.?.*)地址。\n")
                end
              else
                _ -> reply(conn, "指令格式：ban [+|- site]\n")
              end

            match?(<<"-", _::binary>>, arg) ->
              case Regex.run(~r/^-\s+(\S+)$/, arg) do
                [_, site] -> SecurityState.remove_ban_site(site, ban_opts(conn))
                _ -> nil
              end

              conn

            true ->
              reply(conn, "指令格式：ban [+|- site]\n")
          end

        _ ->
          reply(conn, "指令格式：ban [+|- site]\n")
      end
    else
      conn
    end
  end

  @doc "LPC `cmds/arch/blockade.c`：封锁时空并保存全部在线角色。"
  def blockade(conn, _params) do
    if arch?(conn) do
      opts = state_opts(conn)
      targets = Keyword.get(opts, :targets) || Presence.characters()
      rank = SecurityState.rank(conn.character)
      me = conn.character

      text =
        "\n*** " <>
          rank <>
          me.name <>
          "正在封锁时空. ***\n" <>
          "*** 空中发出咝咝的响声. 严酷的考验就要来临... ***\n"

      Enum.each(targets, fn target ->
        if is_pid(target.pid), do: send(target.pid, {:room_message, text})
      end)

      conn = reply(conn, "处理中：")

      case SecurityState.blockade(opts) do
        {:ok, _count} -> reply(conn, "成功的封住了时空。\n")
        {:error, _count} -> reply(conn, "时空封锁失败了！！\n")
      end
    else
      reply(conn, "只有 (arch) 以上的巫师才能封住时空\n")
    end
  end

  @doc "LPC `cmds/arch/kickout.c`：把目标玩家踢下线。"
  def kickout(conn, params) do
    if arch?(conn) do
      me = conn.character

      case params["arg"] || params["rest"] do
        nil ->
          reply(conn, "你要踢谁？\n")

        arg when is_binary(arg) ->
          case resolve_target(conn, arg) do
            nil ->
              reply(conn, "咦... 有这个人吗?\n")

            target when target.id == me.id ->
              reply(conn, "你的大脑是不是进了水？\n")

            target ->
              cond do
                not player?(target) ->
                  reply(conn, "你只能把玩家踢出去。\n")

                not visible?(me, target) ->
                  reply(conn, "咦... 有这个人吗?\n")

                Access.wiz_level(me) < Access.wiz_level(target) ->
                  reply(conn, "“当啷”的一声，你踢到铁板。\n")

                not is_pid(target.pid) ->
                  reply(conn, "咦... 有这个人吗?\n")

                true ->
                  send(
                    target.pid,
                    %Event{
                      from_pid: self(),
                      topic: "admin/kickout",
                      data: %{from: me.name, actor_id: me.id}
                    }
                  )

                  announcer =
                    Map.get(
                      conn.private || %{},
                      :rumor_announcer,
                      &Communication.announce/2
                    )

                  announcer.("rumor", "#{target.name}被#{me.name}踢出了泥潭。\n")

                  reply(conn, "你把#{target.name}踢了出去！\n")
              end
          end

        _ ->
          reply(conn, "你要踢谁？\n")
      end
    else
      conn
    end
  end

  @doc "LPC `cmds/arch/wizlock.c`：设定最低登录巫师等级。"
  def wizlock(conn, params) do
    if arch?(conn) do
      arg = params["arg"] || params["rest"]

      case parse_wizlock_level(arg) do
        {:ok, level} ->
          if SecurityState.caller_lpc_level(conn.character) > level do
            SecurityState.set_wizlock(level)
            reply(conn, "Ok.\n")
          else
            reply(conn, "上线权限设定失败。\n")
          end

        :error ->
          reply(conn, "指令格式：wizlock <巫师等级>\n")
      end
    else
      conn
    end
  end

  @doc "LPC `cmds/arch/board.c`：列出留言板或跳到指定留言板。"
  def board(conn, params) do
    if arch?(conn) do
      opts = board_opts(conn)
      boards = SecurityState.boards(opts)

      if boards == [] do
        reply(conn, "目前没有任何留言版。\n")
      else
        case params["arg"] || params["rest"] do
          nil ->
            reply(conn, board_list_text(boards))

          arg when is_binary(arg) ->
            case SecurityState.find_board(arg, opts) do
              nil ->
                reply(conn, "没有这个留言板。\n")

              board ->
                room_id = Map.get(board, :location) || ""

                room_ok? =
                  case Map.get(conn.private || %{}, :room_loaded) do
                    checker when is_function(checker, 1) -> checker.(room_id)
                    _ -> room_loaded?(room_id)
                  end

                if room_ok? do
                  Teleport.teleport(conn, room_id)
                else
                  reply(conn, "没有这个地点。\n")
                end
            end

          _ ->
            reply(conn, "没有这个留言板。\n")
        end
      end
    else
      conn
    end
  end

  # ---- helpers ----------------------------------------------------------

  defp arch?(conn), do: Access.archwizp(conn.character)

  defp ban_list_text([]), do: "现在没有禁止任何IP上本站点。\n"

  defp ban_list_text(sites) do
    "以下是禁止上本站点的IP地址列表。\n" <> Enum.map_join(sites, "", &(&1 <> "\n"))
  end

  defp board_list_text(boards) do
    mud_name = Application.get_env(:ex_venture, :mud_name, "本站")

    header = "目前#{mud_name}的留言版有以下这些：\n"

    lines =
      boards
      |> Enum.with_index(1)
      |> Enum.map_join(fn {board, index} ->
        "#{@hiy}#{String.pad_leading(to_string(index), 2)}#{@nor}. #{Map.get(board, :name) || ""}\n"
      end)

    header <> lines <> "用 board n 去看你想看的留言板。\n"
  end

  defp parse_wizlock_level(arg) do
    case SecurityState.parse_level(arg) do
      {:ok, level} ->
        {:ok, level}

      :error ->
        case WizardDiagnostics.find_player(arg) do
          nil -> :error
          target -> {:ok, SecurityState.caller_lpc_level(target)}
        end
    end
  end

  defp resolve_target(conn, nil), do: conn.character

  defp resolve_target(conn, arg) do
    key = String.downcase(String.trim(arg))
    me = conn.character

    if String.downcase(to_string(me.name || "")) == key do
      me
    else
      room_characters =
        case Map.get(conn.private || %{}, :room) do
          %{characters: characters} when is_list(characters) -> characters
          _ -> []
        end

      Enum.find(room_characters, fn character ->
        String.downcase(to_string(character.name || "")) == key
      end) || WizardDiagnostics.find_player(arg)
    end
  end

  defp player?(character), do: match?(%PlayerMeta{}, character.meta)

  defp visible?(viewer, target) do
    Access.wizardp(viewer) or
      not Map.get(Map.get(target.meta || %{}, :env) || %{}, "invisible", false)
  end

  defp room_loaded?(room_id) when is_binary(room_id) and room_id != "" do
    if Kantele.World.Area.room_id?(room_id) do
      match?({:ok, _, _, _}, Kantele.World.Area.find_by_room_id(room_id))
    else
      zone = room_id |> String.split(":") |> hd()

      case ZoneCache.get(zone) do
        {:ok, data} -> Enum.any?(Map.get(data, :rooms) || [], &(&1.id == room_id))
        _ -> false
      end
    end
  rescue
    _ -> false
  end

  defp room_loaded?(_), do: false

  defp ban_opts(conn) do
    case Map.get(conn.private || %{}, :ban_file) do
      file when is_binary(file) -> [file: file]
      _ -> []
    end
  end

  defp board_opts(conn) do
    case Map.get(conn.private || %{}, :boards_file) do
      file when is_binary(file) -> [boards_file: file]
      _ -> []
    end
  end

  defp state_opts(conn) do
    private = conn.private || %{}
    ban_file = Map.get(private, :ban_file)
    boards_file = Map.get(private, :boards_file)

    [{:ban_file, ban_file}, {:boards_file, boards_file}]
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Keyword.merge(
      case Map.get(private, :security_targets) do
        targets when is_list(targets) -> [targets: targets]
        _ -> []
      end
    )
    |> Keyword.merge(
      case Map.get(private, :security_saver) do
        saver when is_function(saver, 1) -> [saver: saver]
        _ -> []
      end
    )
  end

  def reply(conn, text), do: render(conn, CommandView, "text", %{text: text})
end
