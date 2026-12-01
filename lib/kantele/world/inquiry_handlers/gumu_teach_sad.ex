defmodule Kantele.World.InquiryHandlers.GumuTeachSad do
  @moduledoc """
  杨过「黯然销魂掌」问询授艺（`kind = "gumu_teach_sad"`）。

  移植 `kungfu/class/gumu/yang.c:138-217` 的 `teach_sad()`。LPC 门序逐字保留：

  1. 已会 `sad-strike` → `command("say 你不是已经会了吗？")`
  2. 非男性 → `command("say 我这门武功只适合男性修炼，你还是算了吧！")`
  3. `static/sadly < 3` → 思念妻子门槛
  4. character 为「阴险奸诈」或「心狠手辣」→ 害人门槛
  5. `int < 34` → 悟性门槛
  6. `str < 34` → 臂力门槛
  7. `max_neili < 3000` → 内力门槛
  8. `force < 320` → 内功门槛
  9. `unarmed < 200` → 基本拳脚门槛
  10. `martial-cognize < 200` → 武学修养门槛

  十道拒绝全部对应 LPC `command("say ...")`：只向房间广播，私发必须为空。
  成功后 LPC 依次 `message_vision(...)`、`set_skill("sad-strike", 10)`、
  `tell_object(...)`、`command("tan")`、`command("say 下去练习吧...")`。
  `message_vision(msg, ob, this_object())` 中 `$n` = 提问者、`$N` = 杨过，
  故 UCL 模板写 `{name}` / `{npc}`，由 VisionView 按接收者渲染。

  ## UCL 配置

      { key = "黯然销魂掌" value = {
        kind = "gumu_teach_sad"
        skill = "sad-strike"
        set_level = 10
        npc_name = "杨过"
        learned_deny = "..."
        gender_deny = "..."
        sadly_deny = "..."
        character_deny = "..."
        character_denies = ["阴险奸诈", "心狠手辣"]
        min_int = 34
        int_deny = "..."
        min_str = 34
        str_deny = "..."
        min_max_neili = 3000
        max_neili_deny = "..."
        min_levels = { force = 320 unarmed = 200 martial_cognize = 200 }
        level_deny = { force = "..." unarmed = "..." martial_cognize = "..." }
        success_vision = "{HIW}{name}{HIW}看了看{npc}...{nl}{NOR}"
        success_text = "{HIG}你学会了「黯然销魂掌」。{NOR}"
        emote_text = "有满腹心事，不知谁能听他诉说..."
        npc_say = "下去练习吧，记得要好好对待你的妻子！"
      } }
  """

  import Kalevala.Character.Conn, only: [prompt: 4, put_character: 2]

  alias Kantele.Character.{CommandView, Records, Stats}
  alias Kantele.Communication.Message
  alias Kantele.World.NpcActions.Helpers

  @default_denies %{
    learned: "你不是已经会了吗？",
    gender: "我这门武功只适合男性修炼，你还是算了吧！",
    sadly: "你体会不到那种思念妻子的情怀，无法领会我的黯然销魂掌！",
    character: "你一心想着去害人，无法领悟黯然销魂的境界！",
    int: "你先天悟性不足，无法领悟黯然销魂掌。",
    str: "你先天臂力不足，无法修炼黯然销魂掌。",
    max_neili: "你的内力修为不足，无法练黯然销魂掌。",
    force: "你内功修为不足，无法修炼黯然销魂掌。",
    unarmed: "你的基本拳脚不够娴熟，无法练黯然销魂掌。",
    martial_cognize: "你武学修养不足，无法领悟炼黯然销魂掌。"
  }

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
    stats = character.meta.stats
    skill = text(config, "skill", "sad-strike")
    level = int(config, "set_level", 10)
    npc_name = text(config, "npc_name", Map.get(data, :npc_name) || "杨过")

    cond do
      Stats.skill(stats, skill) >= 1 ->
        say(conn, config, data, npc_name, :learned, "learned_deny")

      env_text(character, text(config, "gender_key", "gender"), "男性") != "男性" ->
        say(conn, config, data, npc_name, :gender, "gender_deny")

      static_count(character, config) < int(config, "min_sadly", 3) ->
        say(conn, config, data, npc_name, :sadly, "sadly_deny")

      bad_character?(character, config) ->
        say(conn, config, data, npc_name, :character, "character_deny")

      stat_value(stats, :int) < int(config, "min_int", 34) ->
        say(conn, config, data, npc_name, :int, "int_deny")

      stat_value(stats, :str) < int(config, "min_str", 34) ->
        say(conn, config, data, npc_name, :str, "str_deny")

      max_neili(character) < int(config, "min_max_neili", 3000) ->
        say(conn, config, data, npc_name, :max_neili, "max_neili_deny")

      skill_level(stats, "force") < min_level(config, "force") ->
        say_level(conn, config, data, npc_name, "force")

      skill_level(stats, "unarmed") < min_level(config, "unarmed") ->
        say_level(conn, config, data, npc_name, "unarmed")

      skill_level(stats, "martial-cognize") < min_level(config, "martial-cognize") ->
        say_level(conn, config, data, npc_name, "martial-cognize")

      true ->
        grant(conn, character, config, data, npc_name, skill, level)
    end
  end

  defp grant(conn, character, config, data, npc_name, skill, level) do
    conn = broadcast_vision(conn, config, data)

    stats = Stats.set_skill(character.meta.stats, skill, level)
    character = %{character | meta: %{character.meta | stats: stats}}
    Records.save(character)

    conn =
      conn
      |> put_character(character)
      |> reply(text(config, "success_text", "{HIG}你学会了「黯然销魂掌」。{NOR}"))
      |> broadcast_emote(config, data, npc_name)

    say_npc(
      conn,
      data,
      npc_name,
      text(config, "npc_say", "下去练习吧，记得要好好对待你的妻子！")
    )
  end

  defp say_npc(conn, data, npc_name, text) do
    case Map.get(data, :npc_room_id) do
      room_id when is_binary(room_id) -> Helpers.say(conn, room_id, npc_name, text)
      _ -> conn
    end
  end

  # LPC message_vision(HIW "$n" HIW "看了看$N" ... NOR, ob, this_object())：
  # $n=提问者 → {name}，{N}=NPC → {npc}，两者都留给 VisionView 逐接收者渲染。
  defp broadcast_vision(conn, config, data) do
    case {Map.get(config, "success_vision"), Map.get(data, :npc_room_id)} do
      {template, room_id}
      when is_binary(template) and byte_size(template) > 0 and is_binary(room_id) ->
        Helpers.broadcast(conn, room_id, render_vision(template))

      _ ->
        conn
    end
  end

  # LPC command("tan")：EMOTE_D 的 tan 对旁观者文案是
  # 「$N有满腹心事，不知谁能听他诉说...」，$N=杨过。
  defp broadcast_emote(conn, config, data, npc_name) do
    case {Map.get(config, "emote_text"), Map.get(data, :npc_room_id)} do
      {emote, room_id} when is_binary(emote) and byte_size(emote) > 0 and is_binary(room_id) ->
        Helpers.broadcast(conn, room_id, "#{npc_name}#{emote}\n")

      _ ->
        conn
    end
  end

  # 十道拒绝都是 NPC say（return 1 无私发），因此只走房间广播。
  defp say(conn, config, data, npc_name, gate, config_key) do
    case {Map.get(config, config_key), Map.get(data, :npc_room_id)} do
      {deny, room_id} when is_binary(deny) and byte_size(deny) > 0 and is_binary(room_id) ->
        Helpers.say(conn, room_id, npc_name, deny)

      _ ->
        case {Map.get(@default_denies, gate), Map.get(data, :npc_room_id)} do
          {deny, room_id} when is_binary(room_id) -> Helpers.say(conn, room_id, npc_name, deny)
          _ -> conn
        end
    end
  end

  defp say_level(conn, config, data, npc_name, skill) do
    deny =
      nested_text(config, "level_deny", skill, Map.get(@default_denies, String.to_atom(skill)))

    case Map.get(data, :npc_room_id) do
      room_id when is_binary(room_id) -> Helpers.say(conn, room_id, npc_name, deny)
      _ -> conn
    end
  end

  defp reply(conn, text) do
    rendered =
      text
      |> replace_ansi_colors()
      |> String.replace("{nl}", "\n")

    conn
    |> Helpers.render(rendered)
    |> prompt(CommandView, "prompt", %{})
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp bad_character?(character, config) do
    values = Map.get(config, "character_denies") || ["阴险奸诈", "心狠手辣"]
    values = if is_list(values), do: values, else: [values]
    Map.get(character.meta, :character) in values
  end

  # LPC query("static/sadly")：Ex 的 LPC set() 仓库是 meta.env。
  # meta.static 也兼容保留，便于未来 #1005a 全局写入器直接落这一层。
  defp static_count(character, config) do
    key = text(config, "sadly_key", "static/sadly")
    env = character.meta.env || %{}

    value =
      Map.get(env, key) || Map.get(env, String.to_atom(key)) ||
        case Map.get(character.meta, :static) do
          static when is_map(static) -> Map.get(static, "sadly") || Map.get(static, :sadly)
          _ -> nil
        end

    case value do
      n when is_integer(n) -> n
      n when is_binary(n) -> String.to_integer(n)
      _ -> 0
    end
  end

  defp env_text(character, key, default) do
    env = character.meta.env || %{}

    case Map.get(env, key) || Map.get(env, String.to_atom(key)) do
      value when is_binary(value) and byte_size(value) > 0 -> value
      _ -> default
    end
  end

  defp stat_value(stats, key) do
    case stats do
      nil -> 0
      _ -> Map.get(stats, key) || 0
    end
  end

  defp max_neili(character) do
    case Map.get(character.meta.vitals || %{}, :max_neili) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  defp skill_level(stats, skill) do
    skill
    |> skill_keys()
    |> Enum.map(&Stats.skill(stats, &1))
    |> Enum.max()
  end

  defp min_level(config, skill) do
    case nested_value(config, "min_levels", skill) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  defp nested_text(config, map_key, skill, default) do
    case nested_value(config, map_key, skill) do
      value when is_binary(value) and byte_size(value) > 0 -> value
      _ -> default
    end
  end

  defp nested_value(config, map_key, skill) do
    nested = Map.get(config, map_key) || %{}

    Enum.find_value(skill_keys(skill), fn key ->
      Map.get(nested, key) || Map.get(nested, String.to_atom(key))
    end)
  end

  defp skill_keys(skill) do
    [skill, String.replace(skill, "-", "_")] |> Enum.uniq()
  end

  defp int(config, key, default) do
    case Map.get(config, key) do
      n when is_integer(n) -> n
      n when is_binary(n) -> String.to_integer(n)
      _ -> default
    end
  end

  defp text(config, key, default) do
    case Map.get(config, key) do
      value when is_binary(value) and byte_size(value) > 0 -> value
      _ -> default
    end
  end

  defp render_vision(template) do
    template
    |> replace_ansi_colors()
    |> String.replace("{nl}", "\n")
  end

  # 与 gumu_xinjing / give_item / message_sort 同源的 LPC ANSI 色码还原。
  defp replace_ansi_colors(text) when is_binary(text) do
    Enum.reduce(
      [
        {"{HIY}", "HIY"},
        {"{HIG}", "success"},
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
