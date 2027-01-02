defmodule Kantele.World.InquiryHandlers.SectMasterUnlockPerform do
  @moduledoc """
  门派师父以潜能解锁绝招变式（`kind = "sect_master_unlock_perform"`）。

  移植 `kungfu/class/huashan/feng.c accept_ask` 的独孤九剑八破式：先会独孤九剑，
  再问具体破式；潜能余量不足则清空 `learned_points` 并回「潜能不够」；
  余量足够则扣 10 点，`random(2)` 半数只回「颇有心得」不授予，另一半授予
  `dugu-jiujian/po` 并提升 sword / dugu-jiujian / martial-cognize。

  > #743 已补齐：原版按武器类型在 `can_perform/dugu-jiujian` 数组里逐项记录
  > （破剑式→sword、破鞭式→hammer/club/dagger 等）。Elixir 以
  > `can_perform/dugu-jiujian/<type>` 标记逐类型落盘，「已学会」按该式**首个**
  > 类型判定（对齐 `member_array(try_to[0], learned)`），`dugu-jiujian/po` 的
  > `ap*2` 改由目标侧按目标技击类型命中标记判定。
  >
  > #1017 补齐：红花会霍青桐 `huo.c:88-118` 在「已会」之后还有剧情门与技能门
  > （`story/sanfenjian` → `sanfen-jianshu >= 150`），成功后按 LPC 顺序
  > `nod` → `say 你可明白了？` → 私发「你学会了…」→ 两条 `can_improve_skill` 守卫的
  > `improve_skill(..., 350000)` → 写 `can_perform/...`。数值门全部由
  > `SectMaster.unlock_perform/3` 判定，本模块只负责输出顺序副作用。

  ## UCL 配置

      value = {
        kind = "sect_master_unlock_perform"
        perform_id = "dugu-jiujian/po"
        skill = "dugu-jiujian"
        min_potential = 10
        random_success = true       # 测试可设 false 走确定性成功分支
        learned = "你学会了独孤九剑之「破剑式」。\n"
        # #1017（全有才放行；未配置即不拦）
        required_marks = [ "story/sanfenjian" ]
        required_mark_deny = "你这是什么意思？"
        min_skill_levels = { sanfen_jianshu = 150 }
        level_deny = { sanfen_jianshu = "你的三分剑术还不到家，要多练练！" }
        emotes = "nod"                 # LPC command("nod")，广播在成功私发之前
        npc_say = "你可明白了？"        # LPC command("say ...")，广播在私发之前
        improve_skills = [ "sword", "sanfen-jianshu" ]
      }
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4, put_character: 2]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.SectMaster
  alias Kantele.World.NpcActions.Helpers

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      not is_binary(Map.get(config, "perform_id")) ->
        conn

      Map.get(data, :asker_id) != character.id ->
        conn

      true ->
        run_for(conn, character, config, data)
    end
  end

  def run(conn, _config, _data), do: conn

  defp run_for(conn, character, config, data) do
    case SectMaster.unlock_perform(character.meta.stats, config, character.meta.marks || %{}) do
      {:error, msg} ->
        reply(conn, msg)

      {:exhausted, msg} ->
        stats = %{
          character.meta.stats
          | learned_points: stats_value(character.meta.stats, :potential)
        }

        save_and_reply(conn, character, stats, msg)

      {:ok, perform_id, learned_points} ->
        # #1017 huo.c:104-115：`nod` → `say 你可明白了？` 都在成功私发之前广播，
        # 未配置 emotes/npc_say 的旧配置零变化。
        conn = broadcast_emotes(conn, config, data)
        conn = broadcast_npc_say(conn, config, data)

        stats =
          character.meta.stats
          |> Map.put(:learned_points, learned_points)
          |> Stats.learn_perform(perform_id)

        if random_success?(config) and :rand.uniform(2) == 1 do
          save_and_reply(
            conn,
            character,
            stats,
            Map.get(config, "random_fail") || "你听了风清扬的教导，颇有心得。\n"
          )
        else
          stats = improve_all(stats, Map.get(config, "improve_skills") || [])
          # #743 逐武器类型落 `can_perform/dugu-jiujian/<type>`（LPC 数组等价物），
          # 供 dugu-jiujian/po 的 `type ∈ learned → ap*2` 判定。
          meta = put_unlock_type_marks(character.meta, Map.get(config, "unlock_types") || [])
          text = Map.get(config, "learned") || "你学会了这一式。\n"
          save_and_reply(conn, character, stats, text, meta)
        end
    end
  end

  defp put_unlock_type_marks(meta, types) when is_list(types) do
    Enum.reduce(types, meta, fn type, acc ->
      Kantele.Character.put_mark(acc, "can_perform/dugu-jiujian/" <> to_string(type), 1)
    end)
  end

  defp put_unlock_type_marks(meta, _types), do: meta

  defp improve_all(stats, skills) when is_list(skills) do
    Enum.reduce(skills, stats, fn skill, acc ->
      {acc, _improved?} = Kantele.Character.SkillUpgrade.improve(acc, skill)
      acc
    end)
  end

  defp random_success?(config) do
    case Map.get(config, "random_success") do
      false -> false
      "false" -> false
      _ -> true
    end
  end

  # LPC `command("nod")`：NPC 房间动作广播（与 SectMasterGrant 同源约定）。
  defp broadcast_emotes(conn, config, data) do
    case {Map.get(config, "emotes"), Map.get(data, :npc_room_id), Map.get(data, :npc_name)} do
      {emote, room_id, npc_name}
      when is_binary(emote) and byte_size(emote) > 0 and is_binary(room_id) and
             is_binary(npc_name) ->
        Helpers.broadcast(conn, room_id, render_emote(npc_name, emote))

      _ ->
        conn
    end
  end

  # LPC `command("say ...")`：NPC 台词广播（与 SectMasterGrant 同源约定）。
  defp broadcast_npc_say(conn, config, data) do
    case {Map.get(config, "npc_say"), Map.get(data, :npc_room_id), Map.get(data, :npc_name)} do
      {say, room_id, npc_name}
      when is_binary(say) and byte_size(say) > 0 and is_binary(room_id) and is_binary(npc_name) ->
        Helpers.say(conn, room_id, npc_name, say)

      _ ->
        conn
    end
  end

  @non_verb_emotes ~w(haha hehe lol)

  @doc false
  # 中文动作文案（“点了点头。”）直接拼接；ASCII 英文动词变过去时（nod → nodded），
  # 感叹词（haha/hehe/lol）保持原形。与 SectMasterGrant.render_emote/2 同源。
  def render_emote(npc_name, emote) when is_binary(npc_name) and is_binary(emote) do
    past = if emote in @non_verb_emotes, do: emote, else: to_past_tense(emote)
    sep = if Regex.match?(~r/^[A-Za-z]/, past), do: " ", else: ""
    "#{npc_name}#{sep}#{past}"
  end

  defp to_past_tense("nod"), do: "nodded"

  defp to_past_tense(emote) when is_binary(emote) do
    if String.ends_with?(emote, "e"), do: emote <> "d", else: emote <> "ed"
  end

  defp stats_value(stats, key) do
    value = Map.get(stats, key)
    if is_integer(value), do: value, else: 0
  end

  defp save_and_reply(conn, character, stats, text, meta \\ nil) do
    meta = meta || character.meta
    character = %{character | meta: %{meta | stats: stats}}
    Records.save(character)

    conn
    |> put_character(character)
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp reply(conn, text) when is_binary(text) do
    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp reply(conn, _text), do: conn

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
