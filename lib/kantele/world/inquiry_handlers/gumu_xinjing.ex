defmodule Kantele.World.InquiryHandlers.GumuXinjing do
  @moduledoc """
  林朝英「玉女心经」口诀问询（`kind = "gumu_xinjing"`）。

  移植 `kungfu/class/gumu/lin.c:172-197` 的 `ask_xinjing()`，严格按 LPC 门序：

  1. `family/master_name != "林朝英"` → `command("say 玉女心经的口诀我只传授给我的弟子。")`
  2. 已持 `can_learn/yunv-xinjing/wall` → `command("say ...不是已经传授给你了吗？")`
  3. `query_skill("yunv-xinjing", 1) < 180` → `command("say ...修为还不够...")`
  4. 成功：`command("nod")` → `message_vision(HIC ... HIY "\\n" ... NOR, me)`
     → `me->set("can_learn/yunv-xinjing/wall", 1)`

  三条拒绝都是 NPC 房间 `say`（`return 1` 无私发文案）；`message_vision` 只传
  `me`，故 `$N` 指玩家（UCL 用 `{name}` 占位）。成功最后才写标记。

  UCL 配置：

      { key = "玉女心经" value = {
        kind = "gumu_xinjing"
        master_name = "林朝英"
        mark = "can_learn/yunv-xinjing/wall"
        min_levels = { yunv_xinjing = 180 }
        master_name_deny = "..."
        learned_deny = "..."
        min_level_deny = "..."
        emote_text = "点了点头。"
        success_vision = "{HIC}林朝英说道：...{HIY}{nl}...{name}。{nl}{NOR}"
      } }
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Communication.Message
  alias Kantele.Character.{PlayerMeta, Records, Stats}
  alias Kantele.World.NpcActions.Helpers

  @default_mark "can_learn/yunv-xinjing/wall"

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    if Map.get(data, :asker_id) == character.id do
      ask(conn, character, config, data)
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  defp ask(conn, character, config, data) do
    mark = text(config, "mark", @default_mark)

    cond do
      master_name(character) != Map.get(config, "master_name") ->
        say(conn, config, data, "master_name_deny", "玉女心经的口诀我只传授给我的弟子。")

      PlayerMeta.mark(character.meta, mark) ->
        say(
          conn,
          config,
          data,
          "learned_deny",
          "玉女心经的口诀我不是已经传授给你了吗？"
        )

      Stats.skill(character.meta.stats, "yunv-xinjing") < min_level(config) ->
        say(
          conn,
          config,
          data,
          "min_level_deny",
          "你玉女心经的修为还不够，现在不能传授给你口诀。"
        )

      true ->
        grant(conn, character, config, data, mark)
    end
  end

  defp grant(conn, character, config, data, mark) do
    npc_name = text(config, "npc_name", Map.get(data, :npc_name) || "林朝英")
    conn = broadcast_emote(conn, config, data, npc_name)
    conn = broadcast_vision(conn, config, data)

    meta = PlayerMeta.put_mark(character.meta, mark, 1)
    character = %{character | meta: meta}
    Records.save(character)
    put_character(conn, character)
  end

  # LPC command("nod")：NPC 房间动作广播（中文服务端用「点了点头。」）。
  defp broadcast_emote(conn, config, data, npc_name) do
    case {Map.get(config, "emote_text"), Map.get(data, :npc_room_id)} do
      {emote, room_id} when is_binary(emote) and byte_size(emote) > 0 and is_binary(room_id) ->
        Helpers.broadcast(conn, room_id, "#{npc_name}#{emote}\n")

      _ ->
        conn
    end
  end

  defp broadcast_vision(conn, config, data) do
    case {Map.get(config, "success_vision"), Map.get(data, :npc_room_id)} do
      {template, room_id}
      when is_binary(template) and byte_size(template) > 0 and is_binary(room_id) ->
        Helpers.broadcast(conn, room_id, replace_ansi_colors(template))

      _ ->
        conn
    end
  end

  # 三条拒绝均对应 LPC `command("say ...")`，不是 return 文案：私聊输出必须为空。
  defp say(conn, config, data, key, default) do
    case {Map.get(config, key), Map.get(data, :npc_room_id)} do
      {deny, room_id} when is_binary(deny) and byte_size(deny) > 0 and is_binary(room_id) ->
        npc_name = text(config, "npc_name", Map.get(data, :npc_name) || "林朝英")
        Helpers.say(conn, room_id, npc_name, deny)

      _ ->
        conn
    end
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp master_name(character) do
    case character.meta do
      %{family: family} when is_map(family) ->
        Map.get(family, :master_name) || Map.get(family, "master_name")

      _ ->
        nil
    end
  end

  defp min_level(config) do
    case Map.get(config, "min_levels") do
      levels when is_map(levels) ->
        Map.get(levels, "yunv-xinjing") || Map.get(levels, "yunv_xinjing") || 180

      _ ->
        int(config, "min_level", 180)
    end
  end

  defp int(config, key, default) do
    case Map.get(config, key) do
      n when is_integer(n) -> n
      _ -> default
    end
  end

  defp text(config, key, default) do
    case Map.get(config, key) do
      t when is_binary(t) and byte_size(t) > 0 -> t
      _ -> default
    end
  end

  # 与 message_sort / give_item 一致的 LPC ANSI 色码还原。
  defp replace_ansi_colors(text) when is_binary(text) do
    Enum.reduce(
      [
        {"{HIY}", "HIY"},
        {"{HIC}", "HIC"},
        {"{HIR}", "HIR"},
        {"{HIB}", "HIB"},
        {"{HIW}", "HIW"},
        {"{BOLD}", "BOLD"},
        {"{CYN}", "CYN"},
        {"{RED}", "RED"},
        {"{GRN}", "GRN"},
        {"{BLU}", "BLU"},
        {"{YEL}", "YEL"},
        {"{MAG}", "MAG"},
        {"{NOR}", "NOR"}
      ],
      text,
      fn {token, color_name}, acc ->
        case Message.color_class(color_name) do
          {pre, _post} -> String.replace(acc, token, pre)
          nil -> acc
        end
      end
    )
  end
end
