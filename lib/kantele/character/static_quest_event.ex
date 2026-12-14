defmodule Kantele.Character.StaticQuestEvent do
  @moduledoc """
  静态任务玩家侧结算（对应 LPC `QUEST_D->doAssign` / `doReward`）。

  NPC 进程只负责把「玩家问 quest」转成一个事件；所有会改玩家背包、任务日志、
  属性与 temp 会话的操作都在这里的角色进程内完成。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Quest
  alias Kantele.Quest.Static
  alias Kantele.Quest.StaticFlow
  alias Kantele.World.RoomActions.Helpers

  @doc "LPC ask.c 的 completeQuest -> askQuest 合并入口"
  def ask(conn, %{data: data}) do
    npc_id = Map.get(data, :npc_id)
    npc_name = Map.get(data, :npc_name) || "对方"

    reward_files =
      npc_id
      |> Static.for_rewarder_id()
      |> Enum.map(& &1.file)

    {conn, completed?} =
      Enum.reduce(reward_files, {conn, false}, fn file, {acc, done} ->
        case complete(acc, file, npc_name, data) do
          {:ok, next} -> {next, true}
          :skip -> {acc, done}
        end
      end)

    if completed? do
      conn
    else
      assign(conn, npc_id, npc_name, data)
    end
  end

  # ---- doReward / isReward ----

  defp complete(conn, file, npc_name, data) do
    character = current(conn)
    quests = PlayerMeta.quests(character.meta)

    if is_nil(Quest.get_todo(quests, file)) do
      :skip
    else
      {status, character, quests, taken} = StaticFlow.collect_items(character, file)
      conn = report_collected_items(conn, character, taken, npc_name)

      character = %{character | meta: PlayerMeta.put_quests(character.meta, quests)}

      if status == :missing or
           not StaticFlow.kills_met?(quests, file) or
           not StaticFlow.postcondition_met?(
             Static.postcondition(file),
             character,
             quests,
             npc_name
           ) do
        {:ok, save_character(conn, character)}
      else
        {:ok, grant_reward(conn, character, file, npc_name, data)}
      end
    end
  end

  defp report_collected_items(conn, _character, [], _npc_name), do: conn

  defp report_collected_items(conn, character, taken, npc_name) do
    Enum.reduce(taken, conn, fn item_id, acc ->
      text =
        "#{npc_name}对着#{character.name}说到：看来你已经带来了" <>
          "#{StaticFlow.item_label(item_id)}。\n"

      Helpers.broadcast_vision(acc, character.room_id, text)
    end)
  end

  defp grant_reward(conn, character, file, npc_name, data) do
    roller = Map.get(data, :roll)

    values =
      if is_function(roller, 1),
        do: StaticFlow.reward_values(file, roller),
        else: StaticFlow.reward_values(file)

    solved =
      case Quest.set_solved(PlayerMeta.quests(character.meta), %{file: file}) do
        {:ok, state} -> state
        _ -> PlayerMeta.quests(character.meta)
      end

    quests =
      solved
      |> Quest.del_todo(file)
      |> Quest.bump_quest_count()

    stats = apply_reward_stats(character, file, values)
    env = apply_reward_env(character.meta.env || %{}, values)

    meta =
      character.meta
      |> Map.put(:stats, stats)
      |> Map.put(:env, env)
      |> PlayerMeta.put_quests(quests)

    character = %{character | meta: meta}
    Records.save(character)
    conn = put_character(conn, character)

    conn =
      case Map.get(values, :item) do
        item_id when is_binary(item_id) and item_id != "" ->
          Helpers.give_item(conn, item_id)

        _ ->
          conn
      end

    dialogue =
      StaticFlow.reward_messages(file, npc_name, "你")
      |> Enum.join("")

    reward_text =
      case Static.reward_mode(file) do
        "direct" -> StaticFlow.direct_reward_text(file, values)
        _ -> StaticFlow.gift_reward_text(values)
      end

    render_msg(conn, dialogue <> reward_text)
  end

  defp apply_reward_stats(character, file, values) do
    stats0 = character.meta.stats || Stats.new()
    exp = Map.get(values, :exp, 0)
    score = Map.get(values, :score, 0)
    gongxian = Map.get(values, :gongxian, 0)
    potential = Map.get(values, :potential, 0)

    stats_with_potential =
      case Static.reward_mode(file) do
        "direct" -> %{stats0 | potential: (stats0.potential || 0) + potential}
        _ -> Stats.improve_potential(stats0, potential, character)
      end

    %{
      stats_with_potential
      | combat_exp: (stats0.combat_exp || 0) + exp,
        score: (stats0.score || 0) + score,
        gongxian: (stats0.gongxian || 0) + gongxian
    }
  end

  defp apply_reward_env(env, values) do
    Enum.reduce(Map.get(values, :env, %{}), env, fn {key, value}, acc ->
      Map.put(acc, to_string(key), value)
    end)
  end

  # ---- doAssign / getQuestIndex / getSelect ----

  defp assign(conn, npc_id, npc_name, _data) do
    assign_files =
      npc_id
      |> Static.for_assigner_id()
      |> Enum.map(& &1.file)

    cond do
      assign_files == [] ->
        render_msg(conn, "#{npc_name}似乎不太想理你。\n")

      true ->
        character = current(conn)
        quests = PlayerMeta.quests(character.meta)

        if Quest.get_size(quests) >= 40 do
          render_msg(conn, "你的任务日志满了。\n")
        else
          candidates = Enum.filter(assign_files, &StaticFlow.assignable?(&1, character, quests))

          case candidates do
            [] -> render_msg(conn, "#{npc_name}对着你微笑示意。\n")
            [file] -> offer_assign(conn, file, npc_id, npc_name, character)
            files -> offer_select(conn, files, npc_id, npc_name, character)
          end
        end
    end
  end

  defp offer_assign(conn, file, npc_id, npc_name, character) do
    conn =
      Enum.reduce(StaticFlow.assign_messages(file, npc_name, character.name), conn, fn text,
                                                                                       acc ->
        Helpers.broadcast_vision(acc, character.room_id, text)
      end)

    conn
    |> put_session(%{mode: :confirm, file: file, npc_id: npc_id, npc_name: npc_name})
    |> render_msg("\n你要接受这一个任务吗？ (Y/n)\n")
  end

  defp offer_select(conn, files, npc_id, npc_name, _character) do
    rows =
      files
      |> Enum.with_index(1)
      |> Enum.map_join("", fn {file, index} ->
        "  #{String.pad_leading(to_string(index), 2)}. #{Static.name(file)}\n"
      end)

    text =
      "你目前可以向#{npc_name}取得的任务有：\n" <>
        "   0. 取消，不接受任何任务。\n" <>
        rows <> "\n请选择？"

    conn
    |> put_session(%{mode: :select, files: files, npc_id: npc_id, npc_name: npc_name})
    |> render_msg(text)
  end

  # ---- helpers ----

  defp put_session(conn, session) do
    character = current(conn)
    meta = PlayerMeta.put_temp(character.meta, :static_quest, session)
    put_character(conn, %{character | meta: meta})
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp save_character(conn, character) do
    Records.save(character)
    put_character(conn, character)
  end

  defp render_msg(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
