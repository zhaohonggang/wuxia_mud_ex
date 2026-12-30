defmodule Kantele.World.ChatActions.Shaolin do
  @moduledoc """
  少林 NPC `chat_msg` 闭包动作的忠实移植（在 NPC 进程执行）。

  ## `saodi-seng.c::my_move/0`

      value = random(10);
      if (value > 6) { say("还一大堆活没干完呢，我得赶紧了。\\n"); sigh; up; }
      else if (value < 4) { 同上; down; }

  房间出口 `up`/`down` 通过 `Room.snapshot/1` 读取，目标存在时投递 `"npc/goto"`
  给 NPC 自己（`Kantele.Character.NpcGotoEvent` 执行两段 Movement 瞬移）。

  ## `xingzhe.c::random_move/0`

      command("say 师父叫我在此办一件大事。");
      if (!mapp(exits = where->query("exits"))) return 0;
      if (room == "/d/village/hsroad2") { command("go south"); return 1; }
      if (room == "/d/wudang/wdroad5") { command("go north"); return 1; }
      dirs = keys(exits);
      command("go " + (sizeof(dirs) < 2 ? dirs[0] : dirs[random(sizeof(dirs))]));

  两个特殊房间覆盖放在最前，忠实保留 LPC 的硬编码方向；无出口或目标缺失时
  不移动，仅保留台词。
  """

  alias Kalevala.Event
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.Room

  @saodi_line "还一大堆活没干完呢，我得赶紧了。\n"
  @xingzhe_line "师父叫我在此办一件大事。"

  def saodi_my_move(conn) do
    value = :rand.uniform(10) - 1

    cond do
      value > 6 -> say_sigh_and_go(conn, "up")
      value < 4 -> say_sigh_and_go(conn, "down")
      true -> conn
    end
  end

  def xingzhe_random_move(conn) do
    character = current(conn)
    room_id = character.room_id
    npc_name = character.name

    conn = Helpers.say(conn, room_id, npc_name, @xingzhe_line)

    dir =
      cond do
        room_id == "village:hsroad2" -> "south"
        room_id == "wudang:wdroad5" -> "north"
        true -> random_exit_dir(room_id)
      end

    move_to(conn, room_id, dir)
  end

  defp say_sigh_and_go(conn, dir) do
    character = current(conn)
    room_id = character.room_id
    npc_name = character.name

    conn
    |> Helpers.say(room_id, npc_name, @saodi_line)
    |> Helpers.broadcast(room_id, "#{npc_name}叹了口气。\n")
    |> move_to(room_id, dir)
  end

  defp random_exit_dir(room_id) do
    case Room.snapshot(room_id) do
      %{attrs: %{"exits" => exits}} when is_map(exits) ->
        dirs =
          exits
          |> Enum.filter(fn {_dir, dest} -> is_binary(dest) and dest != "" end)
          |> Enum.map(fn {dir, _dest} -> dir end)
          |> Enum.sort()

        case dirs do
          [] -> nil
          [single] -> single
          many -> Enum.at(many, :rand.uniform(length(many)) - 1)
        end

      _ ->
        nil
    end
  end

  defp move_to(conn, _room_id, nil), do: conn

  defp move_to(conn, room_id, dir) when is_binary(dir) do
    case Room.snapshot(room_id) do
      %{attrs: %{"exits" => exits}} when is_map(exits) ->
        case Map.get(exits, dir) do
          dest when is_binary(dest) and dest != "" ->
            send(self(), %Event{
              from_pid: self(),
              topic: "npc/goto",
              data: %{room_id: dest}
            })

          _ ->
            :ok
        end

      _ ->
        :ok
    end

    conn
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
