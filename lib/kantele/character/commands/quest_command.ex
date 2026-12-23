defmodule Kantele.Character.QuestCommand do
  @moduledoc """
  任务命令：`quest` / `quest <NPC>` / `quest cancel`

  对应 LPC `cmds/usr/quest.c`：
  - 裸 `quest`：显示「= 师门任务 =」（`meta.env[:quest]`）与「= 每日任务 =」
    以及原 EX 的 todo/solved 任务日志；
  - `quest <NPC>`：向房间内该 NPC 请求师门任务（LPC `ob->ask_quest(me)` →
    `adm/daemons/questd.c:474-799`），经 `Kantele.World.SectQuest.accept/3` 判门、
    `Kantele.World.QuestTargetNPC.spawn/1` 生成动态目标 NPC 并写 `quest/*` 全字段；
  - `quest cancel`：取消当前师门任务（LPC `ob->cancel_quest(me)`，
    `adm/daemons/questd.c:1271-1385`）。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Quest
  alias Kantele.Util.TreeMap
  alias Kantele.World.QuestTargetNPC
  alias Kantele.World.Room
  alias Kantele.World.Room.NameMatch
  alias Kantele.World.SectQuest

  def run(conn, %{"arg" => arg}) when is_binary(arg) do
    arg = String.trim(arg)

    if arg == "" do
      show_status(conn)
    else
      handle_arg(conn, arg)
    end
  end

  def run(conn, _params), do: show_status(conn)

  # LPC cmds/usr/quest.c:19-26 quest cancel
  defp handle_arg(conn, arg) when arg in ["cancel", "取消"] do
    cancel_quest(conn)
  end

  defp handle_arg(conn, arg) do
    character = current(conn)
    npc = find_master(conn, character, arg)

    cond do
      character.id == arg or character.name == arg ->
        reply(conn, "自己没办法给自己下任务。\n")

      not npc_alive?(npc) ->
        reply(conn, "这里没有这个人，你怎么领任务？\n")

      not can_speak?(npc) ->
        reply(conn, "从来没听说过能向#{npc.name}领任务的。\n")

      true ->
        accept_quest(conn, character, npc)
    end
  end

  defp accept_quest(conn, character, npc) do
    master = master_snapshot(npc)
    env = env(character)

    # LPC `quest` / `accept_object`：目标已击杀（quest/notice == "die"）→ 交付结算
    if TreeMap.query(env, [:quest, :notice]) == "die" and
         TreeMap.query(env, [:quest, :master_id]) == npc.id do
      deliver_quest(conn, character, npc, master)
    else
      case SectQuest.accept(character, master, []) do
        {:error, _reason, text} ->
          reply(conn, text)

        {:ok, result} ->
          spawn_and_commit(conn, character, npc, result)
      end
    end
  end

  defp deliver_quest(conn, character, npc, master) do
    case SectQuest.deliver(character, master, []) do
      {:error, _reason, text} ->
        reply(conn, text)

      {:ok, result} ->
        target_id = TreeMap.query(env(character), [:quest, :id])
        if is_binary(target_id) and target_id != "", do: QuestTargetNPC.despawn(target_id)

        stats = character.meta.stats

        stats = %{
          stats
          | combat_exp: (stats.combat_exp || 0) + result.rewards.exp,
            potential: (stats.potential || 0) + result.rewards.potential,
            score: (stats.score || 0) + result.rewards.score,
            weiwang: (stats.weiwang || 0) + result.rewards.weiwang,
            gongxian: (stats.gongxian || 0) + result.rewards.gongxian
        }

        character =
          character
          |> SectQuest.clear_quest_env()
          |> then(fn c -> %{c | meta: %{c.meta | stats: stats}} end)
          |> then(fn c ->
            env = TreeMap.set(c.meta.env, [:quest_count], result.quest_count)
            temp = Map.put(c.meta.temp, "quest/next_level", result.next_level)
            %{c | meta: %{c.meta | env: env, temp: temp}}
          end)

        Records.save(character)

        conn
        |> Kalevala.Character.Conn.put_character(character)
        |> broadcast_vision("#{npc.name}接过人头，仔细看了看，满意的点头道：很好。\n", npc.name)
        |> reply(result.text)
    end
  end

  defp spawn_and_commit(conn, character, npc, result) do
    case QuestTargetNPC.spawn(result.spawn_opts) do
      {:ok, spec} ->
        quest = put_in(result.quest, [:id], spec.id)
        character = write_quest(character, quest)

        character = %{
          character
          | meta: %{character.meta | combat: Combat.start_busy(character.meta.combat, 1)}
        }

        Records.save(character)

        conn
        |> Kalevala.Character.Conn.put_character(character)
        |> broadcast_vision(result.vision, npc.name)
        |> reply(result.text)

      {:error, reason} ->
        reply(conn, "任务发布失败（#{reason}），请稍后再试。\n")
    end
  end

  defp cancel_quest(conn) do
    character = current(conn)
    env = env(character)
    quest = TreeMap.query(env, [:quest])

    if not is_map(quest) or map_size(quest) == 0 do
      reply(conn, "有人向你下任务了吗？\n")
    else
      master_id = TreeMap.query(env, [:quest, :master_id])
      target_id = TreeMap.query(env, [:quest, :id])
      npc = find_master_by_id(conn, character, master_id)

      cond do
        is_nil(master_id) or master_id == "" ->
          reply(conn, "有人向你下任务了吗？\n")

        is_nil(npc) ->
          reply(conn, "给你下任务的那个人现在不在这里吧？\n")

        true ->
          case SectQuest.cancel(character, master_snapshot(npc), []) do
            {:error, _reason, text} ->
              reply(conn, text)

            {:ok, result} ->
              if is_binary(target_id) and target_id != "" do
                QuestTargetNPC.despawn(target_id)
              end

              character = SectQuest.clear_quest_env(character)
              Records.save(character)

              conn
              |> Kalevala.Character.Conn.put_character(character)
              |> broadcast_vision(result.text, npc.name)
              |> reply("")
          end
      end
    end
  end

  defp show_status(conn) do
    character = current(conn)
    quests = character.meta.quests

    todo = Quest.get_todo_list(quests)
    solved = Quest.get_solved(quests)

    text =
      SectQuest.status(character) <>
        "\n= 每日任务 =\n" <>
        if map_size(todo) == 0 and solved == [] do
          "没有任何任务记录。\n"
        else
          build_quest_display(todo, solved)
        end

    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp build_quest_display(todo, solved) do
    lines = []

    (if map_size(todo) > 0 do
       lines ++ ["在办任务（#{map_size(todo)}）", build_todo_list(todo)]
     else
       lines
     end ++
       if solved != [] do
         ["已完成任务（#{length(solved)}）", build_solved_list(solved)]
       else
         []
       end)
    |> Enum.join("\n")
  end

  defp build_todo_list(todo) do
    Enum.map_join(todo, "", fn {file, progress} ->
      kill_str = build_kill_progress(progress)
      item_str = build_item_progress(progress)
      "#{file}#{kill_str}#{item_str}\n"
    end)
  end

  defp build_kill_progress(%{killed: killed_map}) do
    killed_map
    |> Enum.reject(fn {_enemy, count} -> count == 0 end)
    |> case do
      [] ->
        ""

      kills ->
        " [" <> Enum.map_join(kills, ", ", fn {enemy, count} -> "#{enemy} x#{count}" end) <> "]"
    end
  end

  defp build_kill_progress(_), do: ""

  defp build_item_progress(%{item: item_map}) do
    item_map
    |> Enum.reject(fn {_item, count} -> count == 0 end)
    |> case do
      [] ->
        ""

      items ->
        " [" <> Enum.map_join(items, ", ", fn {item, count} -> "#{item} x#{count}" end) <> "]"
    end
  end

  defp build_item_progress(_), do: ""

  defp build_solved_list(solved) do
    Enum.map(solved, & &1) |> Enum.join(", ")
  end

  defp write_quest(character, quest) do
    env = env(character)

    env =
      Enum.reduce(quest, env, fn {key, value}, acc ->
        TreeMap.set(acc, [:quest, key], value)
      end)

    %{character | meta: %{character.meta | env: env}}
  end

  defp find_master(_conn, character, arg) do
    Room.npc_characters_by_id(character.room_id)
    |> Enum.find(fn npc ->
      match?(%NonPlayerMeta{}, npc.meta) and NameMatch.matches?(npc, arg)
    end)
  end

  defp find_master_by_id(_conn, character, master_id) do
    Room.npc_characters_by_id(character.room_id)
    |> Enum.find(fn npc ->
      match?(%NonPlayerMeta{}, npc.meta) and npc.id == master_id
    end)
  end

  defp master_snapshot(npc) do
    meta = npc.meta || %{}
    vitals = Map.get(meta, :vitals) || %{}
    npc_env = Map.get(meta, :env) || %{}

    family =
      Map.get(meta, :family) ||
        TreeMap.query(npc_env, [:family, :family_name]) ||
        TreeMap.query(npc_env, [:family])

    %{
      id: npc.id,
      name: npc.name,
      family: family,
      shen: Map.get(meta, :shen) || 0,
      shen_type: Map.get(meta, :shen_type) || 0,
      qi: Map.get(vitals, :qi) || Map.get(vitals, :max_qi) || 0,
      eff_qi: Map.get(vitals, :qi) || Map.get(vitals, :max_qi) || 0,
      max_qi: Map.get(vitals, :max_qi) || 0,
      busy?: Map.get(meta, :busy) == true,
      fighting?: Map.get(meta, :fighting) == true,
      can_speak?: can_speak?(npc)
    }
  end

  defp npc_alive?(nil), do: false
  defp npc_alive?(_), do: true

  defp can_speak?(target) do
    attrs = target.attributes || %{}
    meta = target.meta || %{}

    not (attrs["can_speak"] == false or
           Map.get(meta, "can_speak") == false or
           Map.get(meta, :can_speak) == false)
  end

  defp broadcast_vision(conn, text, npc_name) when is_binary(text) and text != "" do
    character = current(conn)

    text =
      text
      |> String.replace("$N", npc_name)
      |> String.replace("$n", character.name)

    conn
    |> publish_message(
      "rooms:#{character.room_id}",
      text,
      [type: "vision", meta: %{exclude_actor: true}],
      fn _c, _e -> :ok end
    )
  end

  defp broadcast_vision(conn, _, _), do: conn

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp env(%{meta: %{env: env}}) when is_map(env), do: env
  defp env(_), do: %{}

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
