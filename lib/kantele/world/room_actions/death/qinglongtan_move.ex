defmodule Kantele.World.RoomActions.Death.Qinglongtan.Move do
  @moduledoc """
  `d/death/qinglongtan.c` 的 `do_move`（`add_action("do_move", "enter")`）。

  - 空参数：return 0 → :not_handled
  - arg == "xuanwo"：
    - 房间内有青龙 NPC：青龙阻挡，return 1
    - 否则：广播跳入旋涡文案，瞬移到 qiao1，设置 vitals 为接近死亡状态，
      私发昏厥文案，移除地阴血脉，return 1
  - 其他参数：return 0 → :not_handled
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Teleport

  @target_room "/d/death/qiao1"

  @blocked_msg "青龙一声怒嚎，龙尾直扫而出，劈打在你身旁的岩壁上，石屑飞绽，挡住了去路。\n"
  @jump_vision "$N你一纵身，跳进了寒流旋涡……\n"
  @land_vision "只见$N被奈河桥下的寒流旋涡抛到空中，然后重重的跌落在奈河桥上。\n"
  @dizzy_msg "你被跌得头晕目旋，两耳轰鸣，“哇”的喷出一大口鲜血。\n"
  @xuemai_lost "你怀中的地阴血脉耗尽能源，化作了一屡气体飘出。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    trimmed = String.trim(arg)

    cond do
      trimmed == "" ->
        :not_handled

      trimmed == "xuanwo" ->
        character = Helpers.current(conn)
        qinglong_present? = qinglong_present?(room_id)

        cond do
          qinglong_present? ->
            Helpers.render_to_player(conn, @blocked_msg)

          true ->
            conn
            |> Helpers.broadcast_vision(room_id, @jump_vision)
            |> Teleport.teleport(conn, @target_room)
            |> Helpers.broadcast_vision(room_id, @land_vision)
            |> set_dying_vitals(character)
            |> render_dizzy(character)
            |> remove_xuemai(character)
        end

      true ->
        :not_handled
    end
  end

  defp qinglong_present?(room_id) do
    case Room.npc_characters_by_id(room_id) do
      nil -> false
      npcs -> Enum.any?(npcs, &qinglong?/1)
    end
  end

  defp qinglong?(%{meta: %{aliases: aliases}}) when is_list(aliases),
    do: Enum.member?(aliases, "qing long") or Enum.member?(aliases, "qinglong")

  defp qinglong?(_), do: false

  defp set_dying_vitals(conn, character) do
    vitals = %{
      (character.meta.vitals || %{})
      | neili: 0,
        jingli: 0,
        qi: 10,
        jing: 10,
        eff_qi: 10,
        eff_jing: 10
    }

    character = %{
      character
      | meta: %{
          character.meta
          | vitals: vitals
        }
    }

    put_character(conn, character)
  end

  defp render_dizzy(conn, character) do
    Helpers.render_to_player(conn, @dizzy_msg)
    Helpers.render_to_player(conn, @xuemai_lost)
  end

  defp remove_xuemai(conn, character) do
    # LPC destruct(present("diyin xuemai", me))：移除地阴血脉物品
    inventory =
      Enum.reject(List.wrap(character.inventory), fn inst ->
        Enum.member?(List.wrap(inst.aliases), "diyin xuemai") or
          Enum.member?(List.wrap(inst.aliases), "地阴血脉")
      end)

    character = %{character | inventory: inventory}
    put_character(conn, character)
  end
end
