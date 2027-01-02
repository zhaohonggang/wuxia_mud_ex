defmodule Kantele.World.RoomActions.Beijing.Kediandayuan.Thrust do
  @moduledoc """
  `d/beijing/kediandayuan.c` 的 `do_thrust`（`ci`/`stab`/`thrust` 动词，目标 `wall`）。

  LPC 原文：

      if (! arg || arg != "wall") return 0;
      if (! weapon || (weapon->query("skill_type") != "sword" &&
          weapon->query("skill_type") != "blade" &&
          weapon->query("skill_type") != "dagger")) return 0;
      if (!(room = find_object(__DIR__"kefang"))) return;
      if (man = present("la ma", room)) {
          message_vision("$N走到墙边，抽出兵刃，对准木板狠狠地一戳。\n", me);
          message_vision("结果$N笃的一声，兵刃插入寸许，再也刺不进半分。\n", me);
          message_vision("只听噗的一声，匕首轻轻穿过木板，房中立时传来一声惨叫。\n", me);
  """
  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @target_room "beijing:kefang"
  @npc_id "la ma"

  @thrust_vision "$N走到墙边，抽出兵刃，对准木板狠狠地一戳。\n"
  @thrust_vision2 "结果$N笃的一声，兵刃插入寸许，再也刺不进半分。\n"
  @thrust_vision3 "只听噗的一声，匕首轻轻穿过木板，房中立时传来一声惨叫。\n"

  @impl true
  def run(conn, %{verb: _verb, trailing: arg, room_id: room_id}) do
    cond do
      String.trim(arg || "") != "wall" ->
        :not_handled

      not weapon?(conn) ->
        :not_handled

      true ->
        do_thrust(conn, room_id)
    end
  end

  defp weapon?(conn) do
    character = conn.character
    weapon = get_in(character.meta.combat, [:equipped, :weapon])
    is_binary(weapon) and weapon != ""
  end

  defp do_thrust(conn, room_id) do
    case Room.snapshot(@target_room) do
      nil ->
        conn

      _snapshot ->
        if npc_present?(@target_room, @npc_id) do
          conn
          |> Helpers.broadcast_vision(room_id, @thrust_vision)
          |> Helpers.broadcast_vision(room_id, @thrust_vision2)
          |> Helpers.broadcast_vision(room_id, @thrust_vision3)
        else
          conn
        end
    end
  end

  defp npc_present?(room_id, npc_id) do
    characters = Room.npc_characters_by_id(room_id)

    Enum.any?(characters, fn c ->
      aliases = c.meta.aliases || []
      Enum.member?(aliases, npc_id) or c.meta.name == npc_id
    end)
  end
end
