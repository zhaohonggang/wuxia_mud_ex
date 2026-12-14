defmodule Kantele.Character.WizardOperationsCommand do
  @moduledoc """
  Task #8 W2：运营/活动类巫师命令。

  对应 LPC：

    * `cmds/imm/recover.c` / `flyto.c`
    * `cmds/imm/cpemote.c` / `edemote.c` / `rnemote.c`
    * `cmds/adm/giftall.c` / `giveall.c` / `msg.c` / `profile.c` / `query.c`

  权限门按 LPC 保留：immortal 命令映射 EX 最高等级 admin（wiz_level >= 3），
  `msg` 保留 wiz_level >= 5，emote 编辑保留 release-server 门与 immortal 门。
  """

  use Kalevala.Character.Command

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4]

  alias ExVenture.Characters
  alias Kalevala.Event
  alias Kantele.Admin.Access

  alias Kantele.Character.{
    AdminRecoverEvent,
    CommandView,
    Emote,
    Emotes,
    PlayerMeta,
    Presence,
    Records,
    WizardDiagnostics
  }

  alias Kantele.Character.Teleport
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.ZoneCache

  @hiy "\e[1;33m"
  @bred "\e[1;31m"
  @nor "\e[0m"
  @profile_file "data/profile.txt"
  @emote_session "emote_session"
  @emote_fields [
    :myself,
    :others,
    :myself_self,
    :others_self,
    :myself_target,
    :target,
    :others_target
  ]

  # ---- recover ---------------------------------------------------------

  @doc "LPC `cmds/imm/recover.c`：恢复自己或目标角色的精/气/内力/饱食/饮水。"
  def recover(conn, params) do
    with true <- immortal?(conn) do
      arg = params["arg"] || params["rest"]

      case resolve_target(conn, arg) do
        nil ->
          reply(conn, "你要恢复谁的状态？\n")

        target when target.id == conn.character.id ->
          me = conn.character
          updated = AdminRecoverEvent.restore_character(me)

          conn =
            conn
            |> put_character(updated)
            |> reply(@hiy <> "你口中念念有词，不一会儿就变得精神焕发，神采奕奕。\n" <> @nor)

          Helpers.broadcast_vision(
            conn,
            me.room_id,
            "#{me.name}口中念念有词，不一会儿就变得精神焕发，神采奕奕。\n",
            exclude_actor: true
          )

        target ->
          if is_pid(target.pid) do
            send(
              target.pid,
              %Event{
                from_pid: self(),
                topic: "admin/recover",
                data: %{from: conn.character.name}
              }
            )

            Helpers.broadcast_vision(
              conn,
              target.room_id,
              "#{conn.character.name}伸手一指，#{target.name}立刻精神焕发，神采奕奕。\n"
            )

            reply(conn, "已为#{target.name}恢复状态。\n")
          else
            reply(conn, "你要恢复谁的状态？\n")
          end
      end
    else
      false -> deny(conn)
    end
  end

  # ---- flyto -----------------------------------------------------------

  @doc "LPC `cmds/imm/flyto.c`：飞到玩家/生物所在房间或指定地点。"
  def flyto(conn, params) do
    with true <- immortal?(conn),
         arg when is_binary(arg) and arg != "" <- params["arg"] || params["rest"] do
      me = conn.character
      current_room = me.room_id

      case find_room(arg) do
        nil ->
          reply(conn, "没有这个玩家、生物、或地方。\n")

        room_id when room_id == current_room ->
          reply(conn, "不就在你面前么？乱飞个啥？\n")

        room_id ->
          conn =
            conn
            |> reply("咦，怎么还不起飞呢？……\n")
            |> reply("呵呵呵呵，飞了飞了！小小巫师飞呀飞……！\n")

          conn =
            if invisible?(me) do
              conn
            else
              Helpers.broadcast_vision(
                conn,
                me.room_id,
                "#{me.name}轻飘飘的飞了起来。\n",
                exclude_actor: true
              )
            end

          conn =
            if invisible?(me) do
              conn
            else
              Helpers.broadcast_vision(conn, room_id, "#{me.name}从天上慢慢的落了下来。\n")
            end

          conn
          |> reply("到了？到了！降落喽！！！\n")
          |> Teleport.teleport(room_id)
      end
    else
      false -> deny(conn)
      _ -> reply(conn, "你要飞到哪儿去？\n")
    end
  end

  defp find_room(arg) do
    key = String.downcase(String.trim(arg))

    case Enum.find(Presence.characters(), fn character ->
           String.downcase(to_string(character.name || "")) == key
         end) do
      %{room_id: room_id} when is_binary(room_id) -> room_id
      _ -> if room_loaded?(arg), do: arg, else: nil
    end
  rescue
    _ -> if room_loaded?(arg), do: arg, else: nil
  end

  defp room_loaded?(room_id) when is_binary(room_id) do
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

  # ---- emote administration --------------------------------------------

  @doc "LPC `cmds/imm/cpemote.c`：复制表情动词。"
  def cpemote(conn, params) do
    with true <- emote_admin?(conn),
         true <- release_server?(conn),
         [from, to] <- parse_pair(params["arg"] || params["rest"]) do
      cond do
        Emotes.get_emote(from) == :error ->
          reply(conn, "没有(#{from})这个表情动词。\n")

        Emotes.get_emote(to) != :error ->
          reply(conn, "表情动词(#{to})已经存在，不能覆盖。\n")

        true ->
          {:ok, source} = Emotes.get_emote(from)
          copied = %{source | command: to, time: :os.system_time(:second)}
          Emotes.put_emote(to, copied)
          reply(conn, "表情动词(#{from})复制到了(#{to})。\n")
      end
    else
      false -> deny_or_release(conn)
      _ -> emote_help(conn, :cpemote)
    end
  end

  @doc "LPC `cmds/imm/rnemote.c`：表情动词改名。"
  def rnemote(conn, params) do
    with true <- emote_admin?(conn),
         true <- release_server?(conn),
         [from, to] <- parse_pair(params["arg"] || params["rest"]) do
      cond do
        Emotes.get_emote(from) == :error ->
          reply(conn, "没有(#{from})这个表情动词。\n")

        Emotes.get_emote(to) != :error ->
          reply(conn, "表情动词(#{to})已经存在，不能改成该名字。\n")

        true ->
          {:ok, source} = Emotes.get_emote(from)
          Emotes.put_emote(to, %{source | command: to, time: :os.system_time(:second)})
          Emotes.delete_emote(from)
          reply(conn, "表情动词(#{from})改名为(#{to})。\n")
      end
    else
      false -> deny_or_release(conn)
      _ -> emote_help(conn, :rnemote)
    end
  end

  @doc "LPC `cmds/imm/edemote.c`：删除/查看/逐行编辑表情动词。"
  def edemote(conn, params) do
    with true <- emote_admin?(conn),
         true <- release_server?(conn),
         arg when is_binary(arg) and arg != "" <- params["arg"] || params["rest"] do
      cond do
        String.starts_with?(arg, "-d ") ->
          name = String.trim(String.replace_prefix(arg, "-d ", ""))
          Emotes.delete_emote(name)
          reply(conn, "删除 emote：#{name}\n")

        String.starts_with?(arg, "-p ") ->
          name = String.trim(String.replace_prefix(arg, "-p ", ""))
          show_emote(conn, name)

        true ->
          edit_emote(conn, arg)
      end
    else
      false -> deny_or_release(conn)
      _ -> reply(conn, "你要编辑什么 emote？\n")
    end
  end

  defp parse_pair(arg) when is_binary(arg) do
    case String.split(String.trim(arg), " ", parts: 2) do
      [from, to] when from != "" and to != "" -> [from, to]
      _ -> nil
    end
  end

  defp parse_pair(_), do: nil

  defp show_emote(conn, name) do
    case Emotes.get_emote(name) do
      :error ->
        reply(conn, "没有这个表情动词。\n")

      {:ok, emote} ->
        updated = Map.get(emote, :updated) || "unknown"
        time = Map.get(emote, :time)

        text =
          "上次修改：#{updated}(#{format_time(time)})\n" <>
            "------------------------------------------\n" <>
            (@emote_fields
             |> Enum.map(fn field -> "#{Map.get(emote, field) || ""}\n" end)
             |> Enum.join())

        reply(conn, text)
    end
  end

  defp format_time(nil), do: "unknown"

  defp format_time(seconds) when is_integer(seconds) do
    seconds
    |> DateTime.from_unix!()
    |> DateTime.to_string()
  end

  defp format_time(value), do: to_string(value)

  defp edit_emote(conn, arg) do
    character = conn.character
    session = PlayerMeta.get_temp(character.meta, @emote_session, nil)

    cond do
      is_map(session) ->
        continue_emote_edit(conn, session, arg)

      not valid_emote_name?(arg) ->
        reply(conn, "表情动词必须由字母或数字、标点构成。\n")

      true ->
        start_emote_edit(conn, arg)
    end
  end

  defp valid_emote_name?(name) when is_binary(name) do
    name
    |> String.to_charlist()
    |> Enum.all?(fn char -> char > 32 and char <= ?z end)
  end

  defp valid_emote_name?(_), do: false

  defp start_emote_edit(conn, name) do
    character = conn.character

    emote =
      case Emotes.get_emote(name) do
        {:ok, emote} -> emote
        _ -> %Emote{command: name}
      end

    session = %{
      name: name,
      field_index: 0,
      lines: [],
      values: Map.from_struct(emote),
      updated: emote.updated || fetch_attr(character, "id", character.name)
    }

    meta = PlayerMeta.put_temp(character.meta, @emote_session, session)

    text =
      "编辑 emote：#{name}\n" <>
        "讯息可以有好几行，用 . 表示结束。\n" <>
        "输入 x 表示该行采用同一族类似的表情描述。\n" <>
        emote_placeholders() <>
        "------------------------------------------------------------------------\n" <>
        "不指定对象使用这个 emote 时，你自己看到的讯息：\n->"

    conn
    |> put_character(%{character | meta: meta})
    |> reply(text)
  end

  defp continue_emote_edit(conn, session, line) do
    field = Enum.at(@emote_fields, session.field_index)
    lines = session.lines
    values = session.values

    {values, note} =
      case line do
        "." ->
          if lines == [],
            do: {values, "忽略该项描述。\n"},
            else: {Map.put(values, field, Enum.join(lines, "\n")), ""}

        "x" ->
          {Map.put(values, field, nil), ""}

        _ ->
          {Map.put(values, field, Enum.join(lines ++ [line], "\n")), ""}
      end

    next_index = session.field_index + 1

    if next_index >= length(@emote_fields) do
      finish_emote_edit(conn, session, values, note)
    else
      next_session = %{session | field_index: next_index, lines: [], values: values}
      character = conn.character
      meta = PlayerMeta.put_temp(character.meta, @emote_session, next_session)

      label = emote_field_label(Enum.at(@emote_fields, next_index))

      conn
      |> put_character(%{character | meta: meta})
      |> reply(note <> label <> "\n->")
    end
  end

  defp finish_emote_edit(conn, session, values, note) do
    character = conn.character
    meta = PlayerMeta.put_temp(character.meta, @emote_session, nil)

    enriched =
      values
      |> Map.put(:command, session.name)
      |> Map.put(:updated, session.updated)
      |> Map.put(:time, :os.system_time(:second))
      |> Map.put(:text, first_text(values))

    emote = struct(Emote, enriched)

    Emotes.put_emote(session.name, emote)

    conn
    |> put_character(%{character | meta: meta})
    |> reply(note <> "Emote 编辑结束。\n")
  end

  defp first_text(values) do
    Enum.find_value(@emote_fields, fn field ->
      case Map.get(values, field) do
        text when is_binary(text) and text != "" -> text
        _ -> nil
      end
    end) || ""
  end

  defp emote_field_label(:myself), do: "不指定对象使用这个 emote 时，其他人看到的讯息"
  defp emote_field_label(:myself_self), do: "对自己使用这个 emote 时，自己看到的讯息"
  defp emote_field_label(:others_self), do: "对自己使用这个 emote 时，其他人看到的讯息"
  defp emote_field_label(:myself_target), do: "对别人使用这个 emote 时，自己看到的讯息"
  defp emote_field_label(:target), do: "对别人使用这个 emote 时，使用对象看到的讯息"
  defp emote_field_label(:others_target), do: "对别人使用这个 emote 时，除你自己和使用对象外，其他人看到的讯息"
  defp emote_field_label(_), do: "讯息"

  defp emote_placeholders do
    "讯息中可使用的参数有以下几种：\n" <>
      "  $N  自己的名字。\n" <>
      "  $n  使用对象的名字。\n" <>
      "  $P/$p  人称代名词。\n" <>
      "  $S/$s  对自己的称呼/粗鲁称呼。\n" <>
      "  $C/$c  昵称。\n" <>
      "  $R/$r  尊称/粗鲁称呼。\n"
  end

  defp emote_help(conn, :cpemote), do: reply(conn, "指令格式 : cpemote <from> <to>\n")
  defp emote_help(conn, _), do: reply(conn, "指令格式 : rnemote <from> <to>\n")

  # ---- giftall / giveall ------------------------------------------------

  @doc "LPC `cmds/adm/giftall.c`：给每个可接收玩家的随机代表发放礼物。"
  def giftall(conn, params) do
    apply(Module.concat(__MODULE__, Distribute), :gift, [
      conn,
      params["arg"] || params["rest"],
      :giftall
    ])
  end

  @doc "LPC `cmds/adm/giveall.c`：给经验超过 5 万的在线玩家发放礼物。"
  def giveall(conn, params) do
    apply(Module.concat(__MODULE__, Distribute), :gift, [
      conn,
      params["arg"] || params["rest"],
      :giveall
    ])
  end

  defmodule Distribute do
    @moduledoc false

    import Kalevala.Character.Conn, only: [render: 4]

    alias Kalevala.Event
    alias Kantele.Admin.Access
    alias Kantele.Character.{CommandView, Presence}
    alias Kantele.World.Item, as: WorldItem
    alias Kantele.World.ObjectClone

    def gift(conn, arg, mode) do
      with true <- Access.adminp(conn.character) do
        case parse_gift_arg(arg) do
          nil ->
            reply(
              conn,
              case mode do
                :giftall ->
                  "派礼物给在线玩家，同IP玩家随机选择一位。\n\n命令格式： giftall </路径/../目标文件名> <数量>\n\n"

                _ ->
                  "派送礼物给经验超过5万的在线玩家。\n\n命令格式： gift </路径/目标文件名> [数量]\n\n"
              end
            )

          {path, count} ->
            targets = select_targets(conn, mode)

            if targets == [] and mode == :giftall do
              reply(conn, "在线没有可以接受礼物的玩家。\n")
            else
              deliver(conn, targets, path, count)
            end
        end
      else
        false -> reply(conn, "你没有权限执行这个指令。\n")
      end
    end

    defp parse_gift_arg(arg) when is_binary(arg) do
      case Regex.run(~r/^(\S+)(?:\s+(\d+))?$/, String.trim(arg)) do
        [_, path] -> {normalize_path(path), 1}
        [_, path, count] -> {normalize_path(path), String.to_integer(count)}
        _ -> nil
      end
    end

    defp parse_gift_arg(_), do: nil

    defp normalize_path(path) do
      if String.ends_with?(path, ".c"), do: path, else: path <> ".c"
    end

    defp select_targets(conn, mode) do
      candidates =
        case Map.get(conn.private || %{}, :gift_targets) do
          targets when is_list(targets) -> targets
          _ -> Presence.characters()
        end

      case mode do
        :giftall ->
          candidates
          |> Enum.filter(&eligible_gift?/1)
          |> Enum.group_by(fn character ->
            Map.get(character.attributes || %{}, "ip") || character.id
          end)
          |> Enum.map(fn {_key, group} -> Enum.random(group) end)

        _ ->
          Enum.filter(candidates, fn character ->
            exp = Map.get(character.meta.stats || %{}, :combat_exp) || 0
            exp > 50_000
          end)
      end
    rescue
      _ -> []
    end

    defp eligible_gift?(character) do
      meta = character.meta || %{}
      env = Map.get(meta, :env) || %{}
      combat = Map.get(meta, :combat) || %{}
      damage = Map.get(meta, :damage) || %{}
      level = Map.get(character.attributes || %{}, "wiz_level", 0)

      born? = Map.get(env, "born") != nil or Map.get(env, :born) != nil
      ghost? = Map.get(env, "ghost") == true or Map.get(damage, :ghost) == true

      not (level >= 1) and born? and not ghost? and not Map.get(combat, :dead, false) and
        is_binary(character.room_id)
    end

    defp deliver(conn, targets, path, count) do
      case clone_item(conn, path, count) do
        {:ok, item, name} ->
          Enum.each(targets, fn target ->
            send(
              target.pid,
              %Event{
                from_pid: self(),
                topic: "admin/give-item",
                data: %{item: item, from: conn.character.name}
              }
            )
          end)

          reply(
            conn,
            "共有 #{length(targets)} 位玩家得到了#{name}。\n\n"
          )

        {:error, reason} ->
          reply(conn, gift_error(reason, path))
      end
    end

    defp clone_item(conn, path, count) do
      case Map.get(conn.private || %{}, :gift_clone) do
        fun when is_function(fun, 3) ->
          item = fun.(path, count, conn.character)
          {:ok, item, item_name(item)}

        _ ->
          case ObjectClone.clone_by_path(path, count, conn.character) do
            {:ok, result} -> {:ok, result.object, item_name(result.object)}
            {:error, reason} -> {:error, reason}
          end
      end
    rescue
      _ -> {:error, :load_error}
    catch
      _, _ -> {:error, :load_error}
    end

    defp item_name(item) do
      case WorldItem.instance_item(item) do
        %{name: name} when is_binary(name) -> name
        _ -> "物品"
      end
    rescue
      _ -> "物品"
    end

    defp gift_error(:not_found, path), do: "路径不正确，无法找到物品：#{path}\n"
    defp gift_error(:read_denied, _), do: "无法读取该物品定义。\n"
    defp gift_error(:site_denied, _), do: "你的站点特权不允许克隆该路径。\n"
    defp gift_error(_, _), do: "路径不正确，无法找到物品。\n"

    defp reply(conn, text), do: render(conn, CommandView, "text", %{text: text})
  end

  # ---- msg / profile / query --------------------------------------------

  @doc "LPC `cmds/adm/msg.c`：向全体在线玩家广播系统提示。"
  def msg(conn, params) do
    arg = params["arg"] || params["rest"]

    cond do
      not wizard?(conn) or Access.has_level?(conn.character, 5) == false ->
        conn

      not is_binary(arg) or arg == "" ->
        conn

      true ->
        text = @bred <> "【系统提示】" <> arg <> @nor <> "\n"

        targets = Map.get(conn.private || %{}, :msg_targets) || Presence.characters()

        Enum.each(targets, fn character ->
          if is_pid(character.pid), do: send(character.pid, {:room_message, text})
        end)

        conn
    end
  rescue
    _ -> conn
  end

  @doc "LPC `cmds/adm/profile.c`：BEAM `fprof` 命令分析，结果写入 data/profile.txt。"
  def profile(conn, params) do
    with true <- admin?(conn) do
      case params["arg"] || params["rest"] do
        nil ->
          start_profile(conn)

        "on" ->
          start_profile(conn)

        "off" ->
          stop_profile(conn)

        _ ->
          reply(conn, "指令格式: profile [on|off]\n")
      end
    else
      false -> deny(conn)
    end
  end

  defp start_profile(conn) do
    try do
      :fprof.trace([:start])
      Application.put_env(:ex_venture, :w2_profiling, true)
      reply(conn, "Command profiling started (BEAM fprof).\n")
    catch
      _, reason ->
        reply(conn, "无法启动 profiling：#{inspect(reason)}\n")
    end
  end

  defp stop_profile(conn) do
    try do
      :fprof.trace([:stop])
      :fprof.profile()
      :fprof.analyse([{:dest, @profile_file}])
      Application.put_env(:ex_venture, :w2_profiling, false)
      reply(conn, "Result written to /PROFILE (#{@profile_file}).\n")
    catch
      _, reason ->
        reply(conn, "无法写出 profiling 结果：#{inspect(reason)}\n")
    end
  end

  @doc "LPC `cmds/adm/query.c`：查询数据库存档。"
  def query(conn, params) do
    with true <- admin?(conn),
         arg when is_binary(arg) and arg != "" <- params["arg"] || params["rest"] do
      if arg in ["all", "ALL"] do
        count =
          try do
            Characters.count_all()
          rescue
            _ -> 0
          catch
            _, _ -> 0
          end

        reply(conn, "目前数据库中保存的数据有：#{count} 项。\n")
      else
        result =
          try do
            Records.load(arg)
          rescue
            _ -> :error
          catch
            _, _ -> :error
          end

        case result do
          {:ok, metadata, _wiz_level} ->
            reply(conn, "该对象(#{arg})保存的数据：\n#{inspect(metadata, limit: :infinity)}\n")

          _ ->
            reply(conn, "该对象在数据库中没有任何记录。\n")
        end
      end
    else
      false -> deny(conn)
      _ -> reply(conn, "指令格式 : query all | <对象之名称或档名>\n")
    end
  end

  # ---- shared helpers --------------------------------------------------

  defp resolve_target(conn, nil), do: conn.character

  defp resolve_target(conn, arg) do
    key = String.downcase(String.trim(arg))

    room_characters =
      case Map.get(conn.private || %{}, :room) do
        %{characters: characters} when is_list(characters) -> characters
        _ -> []
      end

    Enum.find(room_characters, fn character ->
      String.downcase(to_string(character.name || "")) == key
    end) || WizardDiagnostics.find_player(arg)
  end

  defp immortal?(conn), do: Access.has_level?(conn.character, 3)
  defp wizard?(conn), do: Access.wizardp(conn.character)
  defp admin?(conn), do: Access.adminp(conn.character)
  defp emote_admin?(conn), do: immortal?(conn)
  defp deny(conn), do: reply(conn, "你没有权限执行这个指令。\n")

  defp deny_or_release(conn) do
    if emote_admin?(conn),
      do: reply(conn, "只有版本发布站点才能修改表情动词。\n"),
      else: deny(conn)
  end

  defp release_server?(conn) do
    Map.get(
      conn.private || %{},
      :release_server,
      Application.get_env(:ex_venture, :release_server, false)
    ) == true
  end

  defp invisible?(character) do
    env = Map.get(character.meta || %{}, :env) || %{}
    Map.get(env, "env/invisible") == true or Map.get(env, :invisible) == true
  end

  defp fetch_attr(character, key, default) do
    Map.get(character.attributes || %{}, key) || default
  end

  def reply(conn, text), do: render(conn, CommandView, "text", %{text: text})
end
