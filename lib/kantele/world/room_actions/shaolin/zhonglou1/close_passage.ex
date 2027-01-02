defmodule Kantele.World.RoomActions.Shaolin.Zhonglou1.ClosePassage do
  @moduledoc """
  `d/shaolin/zhonglou1.c::close_passage`（`open brick` 3 秒后的封洞回调）。

  LPC 原文：

      if (!query("exits/down")) return;
      message("vision", "只听乒地一声响，钟楼小门被推了开来，一群僧兵一涌而入。\n"
                        "他们有的砌砖，有的拌浆，七手八脚地用砖块把洞口封了起来，\n"
                        "再在砖缝间浇入烧红的铁汁。\n", this_object());
      man=new(__DIR__"npc/seng-bing3"); man->move(this_object());  // ×4
      ob = all_inventory(this_object());
      for(...) { if (userp(ob[i])) { man->set_leader(ob[i]);
                                    man->kill_ob(ob[i]);
                                    ob[i]->fight_ob(man); } }
      if (room = find_object(__DIR__"andao3"))
          message("vision", "只听乒，乓几声巨响，接着几滴滚烫的铁水滴了下来。\n"
                            "向上的洞口被人用砖块严严实实地封了起来。\n", room);
      delete("exits/down");

  由 `:timer.apply_after/4` 在独立进程回调（无 `conn`），因此全部走 room_id 级
  原语 `Room.has_exit_by_id?/2` / `Room.tell_room/2` / `Room.delete_exit/2`
  与 `NpcAttack.kill_ob/2`；`cancel/0` 供重开时取消旧定时器（LPC
  `remove_call_out("close_passage")`）。
  """

  alias Kantele.World.NpcActions.NpcAttack
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Shaolin.Spawn

  @room_id "shaolin:zhonglou1"
  @neighbor "shaolin:andao3"
  @npc_id "shaolin:seng_bing3"
  @timer_key "exit_timer:close_passage"
  @delay_ms 3_000

  @arrival_vision "只听乒地一声响，钟楼小门被推了开来，一群僧兵一涌而入。\n" <>
                    "他们有的砌砖，有的拌浆，七手八脚地用砖块把洞口封了起来，\n" <>
                    "再在砖缝间浇入烧红的铁汁。\n"
  @neighbor_vision "只听乒，乓几声巨响，接着几滴滚烫的铁水滴了下来。\n" <>
                     "向上的洞口被人用砖块严严实实地封了起来。\n"

  @doc "安排 3 秒后封洞（取消旧定时器，等价 `remove_call_out` + `call_out`）。"
  def schedule do
    DynamicExit.cancel_close(@room_id, @timer_key)

    case :timer.apply_after(@delay_ms, __MODULE__, :run, []) do
      {:ok, tref} ->
        Room.put_state_by_id(@room_id, @timer_key, tref)
        :ok

      _ ->
        :ok
    end
  end

  @doc "取消尚未触发的封洞定时器。"
  def cancel do
    DynamicExit.cancel_close(@room_id, @timer_key)
  end

  @doc "`:timer.apply_after/4` 回调入口。"
  def run do
    if DynamicExit.open?(@room_id, "down") do
      Room.tell_room(%Room{id: @room_id}, @arrival_vision)

      players = players_in(@room_id)

      Enum.each(1..4, fn _ ->
        case Spawn.npc(@room_id, @npc_id) do
          {:ok, npc} ->
            Enum.each(players, &NpcAttack.kill_ob(npc, &1))

          _ ->
            :ok
        end
      end)

      Room.tell_room(%Room{id: @neighbor}, @neighbor_vision)
      Room.delete_exit(@room_id, "down")
      Room.delete_state_by_id(@room_id, @timer_key)
    end

    :ok
  end

  defp players_in(room_id) do
    case Room.snapshot(room_id) do
      %{private: %{characters: chars}} when is_list(chars) ->
        Enum.filter(chars, fn c ->
          is_binary(Map.get(c, :id)) and String.starts_with?(Map.get(c, :id), "player:")
        end)

      _ ->
        []
    end
  rescue
    _ -> []
  catch
    _, _ -> []
  end
end
