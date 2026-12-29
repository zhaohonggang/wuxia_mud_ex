defmodule Kantele.World.RoomActions.Death.Qiao1.Move do
  @moduledoc """
  `d/death/qiao1.c` 的 `do_move`（`add_action("do_move", "jump/tiao")`）。

  - 空参数：return 0 → :not_handled
  - arg == "qiao"/"桥"/"奈河桥"：
    - 未完成 hell_quest/锁阳丹 且 房间内有孟婆 NPC：孟婆拦阻，return 1
    - 否则：广播跳桥文案，瞬移到 hantan1，广播落地文案，return 1
  - 其他参数：return 0 → :not_handled
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.PlayerMeta
  alias Kantele.Quest
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Teleport

  @target_room "/d/death/hantan1"

  @blocked_msg "只见孟婆一把拦住你，说道：这位，这桥下不得，下不得！下了可就回不来了。\n"
  @jump_vision "$N咬了咬牙，一纵身从奈河桥上跳了下去……\n"
  @land_vision "只听“扑通”一声，$N从上面奈河桥跳了下来。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    trimmed = String.trim(arg)

    cond do
      trimmed == "" ->
        :not_handled

      trimmed in ["qiao", "桥", "奈河桥"] ->
        character = Helpers.current(conn)
        solved? = Quest.is_solved(PlayerMeta.quests(character.meta), %{file: "hell_quest/锁阳丹"})
        mengpo_present? = mengpo_present?(room_id)

        cond do
          not solved? and mengpo_present? ->
            Helpers.render_to_player(conn, @blocked_msg)

          true ->
            conn
            |> Helpers.broadcast_vision(room_id, @jump_vision)
            |> move_to_hantan(room_id)
            |> Helpers.broadcast_vision(room_id, @land_vision)
        end

      true ->
        :not_handled
    end
  end

  defp mengpo_present?(room_id) do
    case Room.npc_characters_by_id(room_id) do
      nil -> false
      npcs -> Enum.any?(npcs, &mengpo?/1)
    end
  end

  defp mengpo?(%{meta: %{aliases: aliases}}) when is_list(aliases),
    do: Enum.member?(aliases, "meng po") or Enum.member?(aliases, "mengpo")

  defp mengpo?(_), do: false

  defp move_to_hantan(conn, _room_id) do
    Teleport.teleport(conn, @target_room)
  end
end
