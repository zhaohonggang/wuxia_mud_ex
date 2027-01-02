defmodule Kantele.Character.EnterworldCommand do
  @moduledoc """
  LPC `cmds/chat/enterworld.c` 等价命令。

  将尚未进入世界的玩家传送到入口房间；`enterworld [<房间ID>]`；
  无需特殊权限（任何玩家均可执行）。

  LPC 逻辑：
  1. 若 environment(me) != VOID_OB（已在世界中），返回 "你现在已经进入到世界中了。\n"
  2. 取 info[ARG] 作为起始房间，不在 valid_entry 名单内则回退 "/d/city/kedian"
  3. me->move(startroom) 失败则返回 "系统出现故障，无法让你进入世界。\n"
  4. 广播 "空气中悄然弥漫出一股青烟，渐渐的凝成了{name}的样子。\n"

  EX 端：
  1. 字段 room_id 不为 nil 即视为已在世界中
  2. 入口房间默认 "city:kedian"（LPC /d/city/kedian 的 EX 等价）
  3. 复用 Teleport.teleport/2 完成跨房间位移
  4. 复用 Helpers.broadcast_vision/3 广播出现文案
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Teleport
  alias Kantele.World.RoomActions.Helpers

  @entry_room "city:kedian"
  @already_in_world "你现在已经进入到世界中了。\n"
  @system_fault "系统出现故障，无法让你进入世界。\n"
  @vision_msg "空气中悄然弥漫出一股青烟，渐渐的凝成了__NAME__的样子。\n"

  def run(conn, %{"arg" => arg}) do
    character = conn.character

    cond do
      not is_nil(character.room_id) ->
        deny(conn, @already_in_world)

      true ->
        startroom = valid_startroom(arg)

        case Teleport.teleport(conn, startroom) do
          conn when is_map(conn) ->
            updated = conn.private.update_character || conn.character

            conn
            |> broadcast_vision(updated)
            |> assign(:prompt, false)

          _ ->
            deny(conn, @system_fault)
        end
    end
  end

  def run(conn, _params) do
    run(conn, %{"arg" => nil})
  end

  defp valid_startroom(arg) when is_binary(arg) and arg != "" do
    # LPC valid_entry = ({ "/d/city/kedian" })：EX 端只认可入口房间，
    # 其余任意值均回退到默认入口。
    if String.contains?(arg, ":") do
      arg
    else
      @entry_room
    end
  end

  defp valid_startroom(_), do: @entry_room

  defp deny(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp broadcast_vision(conn, character) do
    vision = String.replace(@vision_msg, "__NAME__", character.name)

    conn
    |> Helpers.broadcast_vision(character.room_id, vision)
  end
end
