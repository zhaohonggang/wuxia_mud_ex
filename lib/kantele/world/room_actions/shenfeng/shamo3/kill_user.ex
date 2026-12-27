defmodule Kantele.World.RoomActions.Shenfeng.Shamo3.KillUser do
  @moduledoc """
  `d/shenfeng/shamo3.c::init()` / `kill_user()` 的 1 秒延时秃鹰袭击。

  LPC 原文：

      void init() {
          object me = this_player();
          if (userp(me)) call_out("kill_user", 1, me);
      }
      int kill_user(object me) {
          object ob;
          if (! me || environment(me) != this_object()) return 1;
          if (! present("tu ying", this_object())) {
              message("vision", "\\n突然间，只见一个黑影从天而降。\\n", this_object());
              ob = new("clone/quarry/ying");
              ob->move(this_object());
              ob->kill_ob(me);
          }
      }

  入口 `schedule/3` 由 `RoomItemInit.on_enter(conn, "shenfeng:shamo3", ...)` 调用，
  1 秒后 `:timer.apply_after/4` 在独立进程回调 `fire_kill_user/3`：
  - 若玩家已离开本房或进程已死 → 静默跳过；
  - 若房内已有「突鹰」（`clone_lib:quarry_ying`，别名 `"tu ying"`）→ 跳过；
  - 否则向房间广播「\\n突然间，只见一个黑影从天而降。\\n」、生成秃鹰并
    `NpcAttack.kill_ob/2` 发起战斗。
  """

  alias Kantele.World.NpcActions.NpcAttack
  alias Kantele.World.Room

  @room_id "shenfeng:shamo3"
  @npc_id "clone_lib:quarry_ying"
  @npc_name "突鹰"
  @delay_ms 1_000
  @arrival_vision "\n突然间，只见一个黑影从天而降。\n"

  @doc "玩家进入大漠风沙时安排 1 秒后的袭击检查。"
  def schedule(conn, room_id \\ @room_id) do
    character = conn.private.update_character || conn.character

    case character do
      %{id: "player:" <> _, pid: pid} when is_pid(pid) ->
        :timer.apply_after(@delay_ms, __MODULE__, :fire_kill_user, [
          room_id,
          pid,
          %{id: character.id, name: character.name, pid: pid}
        ])

      _ ->
        :ok
    end

    conn
  end

  @doc "`:timer.apply_after` 延时回调（等价 LPC `kill_user`）。"
  def fire_kill_user(room_id, player_pid, player) when is_pid(player_pid) do
    if Process.alive?(player_pid) and player_in_room?(player, room_id) and
         !tu_ying_present?(room_id) do
      Room.tell_room(%{id: room_id}, @arrival_vision)

      case spawn_tu_ying(room_id) do
        {:ok, npc} ->
          NpcAttack.kill_ob(npc, player)

        _ ->
          :ok
      end
    else
      :ok
    end
  end

  def fire_kill_user(_room_id, _player_pid, _player), do: :ok

  defp player_in_room?(%{id: player_id}, room_id) when is_binary(player_id) do
    case Room.snapshot(room_id) do
      %{private: %{characters: chars}} when is_list(chars) ->
        Enum.any?(chars, &(&1.id == player_id))

      _ ->
        false
    end
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  defp tu_ying_present?(room_id) do
    case Room.snapshot(room_id) do
      %{private: %{characters: chars}} when is_list(chars) ->
        Enum.any?(chars, fn c ->
          Map.get(c, :name) == @npc_name or
            "tu ying" in (Map.get(c, :meta, %{}) |> Map.get(:aliases, []))
        end)

      _ ->
        false
    end
  rescue
    _ -> false
  end

  defp spawn_tu_ying(room_id) do
    with %Kalevala.Character{} = proto <- Kantele.World.find_npc_definition(@npc_id),
         zone_id = room_id |> String.split(":") |> hd(),
         sup when is_pid(sup) <-
           GenServer.whereis(Kalevala.World.CharacterSupervisor.global_name(zone_id)),
         npc = %{
           proto
           | id: Kalevala.Character.generate_id(),
             room_id: room_id,
             meta: %{
               proto.meta
               | zone_id: zone_id,
                 combat: Kantele.Character.Combat.new(),
                 combat_config: %Kantele.Character.NPCConfig{spawn_room_id: room_id}
             }
         },
         {:ok, pid} <-
           Kalevala.World.start_character(npc,
             supervisor_name: sup,
             communication_module: Kantele.Communication,
             initial_controller: Kantele.Character.SpawnController,
             quit_view: {Kantele.Character.QuitView, "disconnected"}
           ) do
      {:ok, %{npc | pid: pid}}
    else
      _ -> :error
    end
  rescue
    _ -> :error
  catch
    _, _ -> :error
  end
end
