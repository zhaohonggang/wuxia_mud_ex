defmodule Kantele.Character.WizardDiagnosticsCommand do
  @moduledoc """
  W1 巫师/管理排查命令层（`examine`/`find`/`findusr`/`status1`/`ilist`/
  `ulist`/`whohave`/`cost`/`weight`/`ff`/`qload`）。

  权限门与 LPC 一致：`examine`/`find`/`findusr` 为 arch（wiz_level >= 2），
  其余为 wizard（wiz_level >= 1）。所有命令均只改调用者或可读状态，除非 LPC 原文
  明确允许（这里只有 `weight` 改自身重量、`cost` 强制跑一条已注册命令）。
  """

  use Kalevala.Character.Command

  import Ecto.Query
  import Kalevala.Character.Conn, only: [put_character: 2, render: 4]

  alias ExVenture.Characters.Character, as: DBCharacter
  alias ExVenture.Characters.Metadata
  alias ExVenture.Repo
  alias Kalevala.Character
  alias Kantele.Admin.Access
  alias Kantele.Character.{CommandView, Commands, Records, WizardDiagnostics}
  alias Kantele.World.Item, as: WorldItem
  alias Kantele.World.RoomActions.Helpers

  @him "\e[1;35m"
  @nor "\e[0m"

  # ---- examine ---------------------------------------------------------

  @doc "LPC `cmds/arch/examine.c`：检查单个玩家或全服玩家数据。"
  def examine(conn, params) do
    with true <- arch?(conn) do
      arg = params["arg"] || params["rest"] || ""
      {copy_user, name} = parse_examine_arg(arg)

      cond do
        name == "-all" ->
          examine_all(conn)

        name in [nil, ""] ->
          reply(conn, "指令格式：examine [-u] <玩家ID> | -all\n")

        true ->
          examine_one(conn, name, copy_user)
      end
    else
      false -> deny(conn)
    end
  end

  defp parse_examine_arg(arg) do
    arg = String.trim(to_string(arg))

    if String.starts_with?(arg, "-u ") do
      {true, String.trim(String.replace_prefix(arg, "-u ", ""))}
    else
      {false, arg}
    end
  end

  defp examine_one(conn, name, copy_user) do
    online = WizardDiagnostics.find_player(name)

    {character, online?} =
      case online do
        nil ->
          case offline_character(name) do
            {:ok, character} -> {character, false}
            :error -> {nil, false}
          end

        character ->
          {character, true}
      end

    case character do
      nil ->
        reply(conn, "检查结果：没有玩家(#{name})。\n")

      _ ->
        {reason, updates} = WizardDiagnostics.examine_character(character)

        if updates != %{} and online? do
          save_examine_markers(character, updates)
        end

        text =
          case reason do
            nil -> "这位玩家(#{name})的数据没有异常。\n"
            reason -> WizardDiagnostics.examine_line(name, character.name, reason)
          end

        conn = reply(conn, "检查结果：" <> text)

        if copy_user and not online? do
          materialize_offline(conn, character)
        else
          conn
        end
    end
  end

  defp examine_all(conn) do
    snapshots = registered_snapshots()

    online_names =
      WizardDiagnostics.online_characters()
      |> Enum.map(& &1.name)
      |> MapSet.new()

    offline =
      snapshots
      |> Enum.reject(fn {name, _character} -> name in online_names end)

    online =
      WizardDiagnostics.online_characters()
      |> Enum.map(&{&1.name, &1})

    lines =
      (online ++ offline)
      |> Enum.map(fn {name, character} ->
        {reason, updates} = WizardDiagnostics.examine_character(character)

        if updates != %{} and is_struct(character, Character) do
          save_examine_markers(character, updates)
        end

        case reason do
          nil -> nil
          reason -> WizardDiagnostics.examine_line(name, character.name, reason)
        end
      end)
      |> Enum.reject(&is_nil/1)

    text =
      "#{@him}\n检查所有 #{length(online) + length(offline)} 玩家的结果如下：\n#{@nor}" <>
        case lines do
          [] -> "#{@him}没有任何的玩家数据可能异样。\n#{@nor}"
          _ -> Enum.join(lines, "")
        end

    reply(conn, text)
  end

  defp registered_snapshots do
    query =
      from character in DBCharacter,
        join: metadata in Metadata,
        on: metadata.character_id == character.id,
        select: {character, metadata}

    query
    |> Repo.all()
    |> Enum.map(fn {character, metadata} ->
      base = %Character{id: character.id, name: character.name, pid: self()}

      built =
        Records.apply_to_character(
          base,
          {:ok, metadata},
          character.wiz_level || 0
        )

      {character.name, built}
    end)
  rescue
    _ -> []
  catch
    _, _ -> []
  end

  defp offline_character(name) do
    case Records.load(name) do
      {:ok, metadata, wiz_level} ->
        base = %Character{id: "offline:#{name}", name: name, pid: self()}

        {:ok, Records.apply_to_character(base, {:ok, metadata}, wiz_level)}

      _ ->
        :error
    end
  rescue
    _ -> :error
  catch
    _, _ -> :error
  end

  defp save_examine_markers(character, updates) do
    marks = Map.merge(character.meta.marks || %{}, updates)
    updated = put_in(character.meta.marks, marks)
    Records.save(updated)
  rescue
    _ -> :ok
  catch
    _, _ -> :ok
  end

  # LPC `examine -u`：把离线玩家复制到巫师所在房间。
  defp materialize_offline(conn, character) do
    character = %{
      character
      | room_id: conn.character.room_id,
        meta: Map.put(character.meta || %{}, :zone_id, zone_id(conn.character.room_id))
    }

    supervisor_name =
      Kalevala.World.CharacterSupervisor.global_name(zone_id(conn.character.room_id))

    if :global.whereis_name(supervisor_name) do
      config = [
        supervisor_name: supervisor_name,
        communication_module: Kantele.Communication,
        initial_controller: Kantele.Character.SpawnController,
        quit_view: {Kantele.Character.QuitView, "disconnected"}
      ]

      try do
        Kalevala.World.start_character(character, config)

        reply(
          conn,
          "#{conn.character.name}口中念念有词，将#{character.name}变了出来。\n"
        )
      catch
        :exit, _ -> reply(conn, "无法将玩家(#{character.name})复制出来。\n")
      end
    else
      reply(conn, "无法将玩家(#{character.name})复制出来。\n")
    end
  end

  defp zone_id(room_id) when is_binary(room_id), do: room_id |> String.split(":") |> hd()
  defp zone_id(_), do: "test"

  # ---- find ------------------------------------------------------------

  @doc "LPC `cmds/arch/find.c`：仓库文件/内容搜索。"
  def find(conn, params) do
    with true <- arch?(conn),
         arg when is_binary(arg) and arg != "" <- params["arg"] || params["rest"] do
      case WizardDiagnostics.search_files(arg) do
        {:ok, text} -> reply(conn, text)
        {:error, text} -> reply(conn, text)
      end
    else
      false -> deny(conn)
      _ -> reply(conn, "指令格式：find <文件名|内容> in <目录名|文件名> [-c]\n")
    end
  end

  # ---- findusr / ulist -------------------------------------------------

  @doc "LPC `cmds/arch/findusr.c`：定位在线玩家对象。"
  def findusr(conn, params) do
    with true <- arch?(conn),
         name when is_binary(name) and name != "" <- params["name"] do
      reply(conn, WizardDiagnostics.findusr_text(name))
    else
      false -> deny(conn)
      _ -> reply(conn, "argument error!\n")
    end
  end

  @doc "LPC `cmds/wiz/ulist.c`：线上玩家列表。"
  def ulist(conn, _params) do
    if wizard?(conn), do: reply(conn, WizardDiagnostics.ulist_text()), else: deny(conn)
  end

  # ---- status1 / qload -------------------------------------------------

  @doc "LPC `cmds/arch/status1.c`：运行状态。"
  def status1(conn, params) do
    if wizard?(conn) do
      reply(conn, WizardDiagnostics.status_text(params["arg"]))
    else
      deny(conn)
    end
  end

  @doc "LPC `cmds/wiz/qload.c`：CPU 负载。"
  def qload(conn, _params) do
    if wizard?(conn), do: reply(conn, WizardDiagnostics.qload_text()), else: deny(conn)
  end

  # ---- whohave ---------------------------------------------------------

  @doc "LPC `cmds/wiz/whohave.c`：谁携带某物品。"
  def whohave(conn, params) do
    with true <- wizard?(conn),
         id when is_binary(id) and id != "" <- params["id"] || params["arg"] do
      reply(conn, WizardDiagnostics.whohave_text(id))
    else
      false -> deny(conn)
      _ -> reply(conn, "指令格式  whohave  <id>\n")
    end
  end

  # ---- weight ----------------------------------------------------------

  @doc "LPC `cmds/wiz/weight.c`：调整自身重量。"
  def weight(conn, params) do
    with true <- wizard?(conn),
         action when is_binary(action) and action != "" <- params["action"] do
      case WizardDiagnostics.weight_change(action, conn.character) do
        {:error, :help} ->
          reply(
            conn,
            "指令格式 : weight <light | heavy | origin>\n" <>
              "这个指令会使你的重量变化，每次加倍或是减半。如果指明 origin 就恢复原来的体重。\n"
          )

        {:error, text} ->
          reply(conn, text)

        {:ok, new_weight, to} ->
          character = conn.character
          env = character.meta.env || %{}
          meta = %{character.meta | env: Map.put(env, "weight", new_weight)}
          updated = %{character | meta: meta}
          conn = put_character(conn, updated)

          conn
          |> reply("#{@him}哗！你觉得你变得#{to}了一些。\n#{@nor}")
          |> announce_weight(character.room_id, character.name)
      end
    else
      false ->
        deny(conn)

      _ ->
        reply(
          conn,
          "指令格式 : weight <light | heavy | origin>\n" <>
            "这个指令会使你的重量变化，每次加倍或是减半。如果指明 origin 就恢复原来的体重。\n"
        )
    end
  end

  defp announce_weight(conn, room_id, name) do
    Helpers.broadcast_vision(
      conn,
      room_id,
      "#{name}口中念念有词，不知道在干些什么。\n",
      exclude_actor: true
    )
  end

  # ---- ff / ilist ------------------------------------------------------

  @doc "LPC `cmds/wiz/ff.c`：查询函数定义在哪个文件。"
  def ff(conn, params) do
    with true <- wizard?(conn),
         rest when is_binary(rest) and rest != "" <- params["rest"] || params["arg"],
         [dest, function | _] <- String.split(rest, " ", parts: 3) do
      module = resolve_target(conn, dest)

      case module && WizardDiagnostics.function_location(module, String.to_atom(function)) do
        nil ->
          reply(conn, "这里没有「#{dest}」。\n")

        :error ->
          reply(conn, "对象 #{dest} 并没有定义 #{function} 这个函数。\n")

        {:ok, source} ->
          reply(conn, "对象 #{dest} 的 #{function} 函数定义在 #{source}。\n")
      end
    else
      false -> deny(conn)
      _ -> reply(conn, "指令格式：ff <对象> <函数名称>\n")
    end
  end

  @doc "LPC `cmds/wiz/ilist.c`：列出对象继承链。"
  def ilist(conn, params) do
    with true <- wizard?(conn),
         dest when is_binary(dest) and dest != "" <- params["arg"] || params["rest"] do
      module = resolve_target(conn, dest)

      case module do
        nil ->
          reply(conn, "没有这样对象或这样对象没有被载入。\n")

        _ ->
          inheritance =
            case WizardDiagnostics.inheritance_list(module) do
              [] -> "    （该对象无 EX 模块继承关系）"
              list -> Enum.join(list, "\n    ")
            end

          reply(conn, "#{inspect(module)}直接或间接继承以下档案：\n    #{inheritance}\n")
      end
    else
      false -> deny(conn)
      _ -> reply(conn, "指令格式：ilist <对象或档名>\n")
    end
  end

  defp resolve_target(conn, "me") do
    initial_module(conn.character.pid) || Character
  end

  defp resolve_target(_conn, "here"), do: Kantele.World.Room

  defp resolve_target(conn, dest) do
    room = get_room(conn)

    item_matches =
      ((conn.character.inventory || []) ++ Map.get(room, :items, []))
      |> Enum.filter(fn instance ->
        item = WorldItem.instance_item(instance)

        matches_name?(item.id, dest) or matches_name?(item.name, dest) or
          matches_name?(Map.get(item, :short), dest)
      end)

    character_matches =
      Map.get(room, :characters, [])
      |> Enum.filter(fn character ->
        matches_name?(character.name, dest) or matches_name?(character.id, dest)
      end)

    case {item_matches, character_matches} do
      {[instance | _], _} -> instance.callback_module || WorldItem
      {_, [character | _]} -> initial_module(character.pid) || Character
      _ -> path_to_module(dest)
    end
  end

  defp initial_module(pid) when is_pid(pid) do
    case Process.info(pid, :initial_call) do
      {:initial_call, {module, _function, _arity}} -> module
      _ -> nil
    end
  end

  defp initial_module(_), do: nil

  defp matches_name?(value, dest) when is_binary(value),
    do: String.downcase(value) == String.downcase(dest)

  defp matches_name?(_, _), do: false

  defp path_to_module(dest) do
    path =
      dest
      |> String.trim_trailing(".ex")
      |> String.trim_leading("/")

    parts =
      cond do
        String.starts_with?(path, "lib/") ->
          String.split(String.replace_prefix(path, "lib/", ""), "/")

        String.starts_with?(path, "kantele/") ->
          String.split(path, "/")

        true ->
          []
      end

    case parts do
      [] -> nil
      _ -> Module.concat(Enum.map(parts, &Macro.camelize/1))
    end
  end

  # ---- cost ------------------------------------------------------------

  @doc "LPC `cmds/wiz/cost.c`：测量命令执行开销（EX 用微秒）。"
  def cost(conn, params) do
    with true <- wizard?(conn),
         cmd when is_binary(cmd) and cmd != "" <- params["cmd"] || params["rest"] do
      case Commands.parse(cmd) do
        {:ok, parsed} ->
          if parsed.module == __MODULE__ and parsed.function == :cost do
            reply(conn, "cost 不能测量自身。\n")
          else
            {microseconds, _result} =
              :timer.tc(fn -> apply(parsed.module, parsed.function, [conn, parsed.params]) end)

            reply(
              conn,
              "\nEval cost：#{microseconds} 单位（BEAM 微秒）\n"
            )
          end

        {:error, :unknown} ->
          reply(conn, "未知指令：#{cmd}\n")
      end
    else
      false -> deny(conn)
      _ -> reply(conn, "指令格式：cost <指令> [<参数> ....]\n")
    end
  end

  # ---- shared helpers --------------------------------------------------

  defp arch?(conn), do: Access.archwizp(conn.character)
  defp wizard?(conn), do: Access.wizardp(conn.character)

  defp deny(conn), do: reply(conn, "你没有权限执行这个指令。\n")

  defp get_room(conn) do
    Map.get(conn, :room) || Map.get(conn.private || %{}, :room) || %{}
  end

  defp reply(conn, text), do: render(conn, CommandView, "text", %{text: text})
end
