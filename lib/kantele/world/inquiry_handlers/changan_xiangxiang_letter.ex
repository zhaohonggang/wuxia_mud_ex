defmodule Kantele.World.InquiryHandlers.ChanganXiangxiangLetter do
  @moduledoc """
  #66 湘湘「信/父亲/letter/家」问询（`d/changan/npc/xiangxiang.c::execute_ask`）。

  LPC 判定链（逐条照抄顺序）：

  1. `combat_exp < 30000` → `command("shake")`，不发信；
  2. 房内有 `da shou` → `command("fear")`，不发信；
  3. 房内有 `huang yi` → `command("shake")`，不发信；
  4. `given` 已置（UCL `inquiry_state.letter_count <= 0`）→ `command("shake")`；
  5. 否则 `command("nod")`、`set("given", 1)`、发 `changan:letter`、
     私语「将这封信交给我爹！叫他快来救我！」。

  UCL `characters "xiangxiang"` 的四个关键词都指向
  `{ kind = "changan_xiangxiang_letter" count = "letter_count" }`，
  `inquiry_state = { letter_count = 1 }`；发放后经 `npc/inquiry_consume` 归零。
  """

  alias Kantele.Character.Stats
  alias Kantele.World.Items
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.Room

  @letter_item "changan:letter"
  @min_combat_exp 30_000
  @give_vision "{npc}把一封家书交给你。\n"
  @whisper "湘湘低声对你说道：将这封信交给我爹！叫他快来救我！\n"

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    if Map.get(data, :asker_id) == character.id do
      room_id = Map.get(data, :npc_room_id)
      remaining = Map.get(data, :remaining, 0)
      count_key = Map.get(config, "count") || "letter_count"

      cond do
        combat_exp(character) < @min_combat_exp ->
          emote(conn, room_id, "{npc}摇了摇头。\n")

        npc_present?(conn, room_id, ["da shou", "打手"]) ->
          emote(conn, room_id, "{npc}显出害怕的样子。\n")

        npc_present?(conn, room_id, ["huang yi", "黄衣"]) ->
          emote(conn, room_id, "{npc}摇了摇头。\n")

        is_integer(remaining) and remaining <= 0 ->
          emote(conn, room_id, "{npc}摇了摇头。\n")

        true ->
          case Items.get(@letter_item) do
            {:ok, _item} ->
              conn
              |> emote(room_id, "{npc}点了点头。\n")
              |> then(&Helpers.render(&1, @whisper))
              |> Helpers.broadcast(room_id, @give_vision)
              |> Helpers.give_item(@letter_item)
              |> consume(data, count_key)

            _ ->
              emote(conn, room_id, "{npc}摇了摇头。\n")
          end
      end
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  defp emote(conn, room_id, text) when is_binary(room_id),
    do: Helpers.broadcast(conn, room_id, text)

  defp emote(conn, _room_id, _text), do: conn

  defp consume(conn, %{npc_pid: pid}, count_key) when is_pid(pid) and is_binary(count_key) do
    send(pid, %Kalevala.Event{
      from_pid: self(),
      topic: "npc/inquiry_consume",
      data: %{count_key: count_key}
    })

    conn
  end

  defp consume(conn, _data, _count_key), do: conn

  defp npc_present?(conn, room_id, keywords) when is_binary(room_id) do
    characters =
      case Map.get(Map.get(conn.private || %{}, :room) || %{}, :characters) do
        list when is_list(list) and list != [] -> list
        _ -> Room.npc_characters_by_id(room_id)
      end

    Enum.any?(List.wrap(characters), fn char ->
      name = to_string(Map.get(char, :name) || "")
      aliases = aliases_of(char)
      Enum.any?(keywords, &(String.downcase(&1) == String.downcase(name) or &1 in aliases))
    end)
  end

  defp npc_present?(_conn, _room_id, _keywords), do: false

  defp aliases_of(character) do
    meta = Map.get(character, :meta) || %{}

    raw =
      Map.get(meta, :aliases) || Map.get(meta, "aliases") || Map.get(character, :aliases) || []

    List.wrap(raw) |> Enum.map(&to_string/1)
  end

  defp combat_exp(character) do
    case Map.get(character.meta || %{}, :stats) do
      %Stats{combat_exp: exp} when is_integer(exp) -> exp
      stats when is_map(stats) -> Map.get(stats, :combat_exp) || 0
      _ -> 0
    end
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
