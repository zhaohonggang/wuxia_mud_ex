defmodule Kantele.World.RoomActions.Shaolin.Spawn do
  @moduledoc """
  少林延时回调里 `new(npc_id); ob->move(room_id)` 的 NPC 动态落位。

  与 `Kantele.World.RoomActions.Shenfeng.Shamo3.KillUser.spawn_tu_ying/1`
  同一条 `Kalevala.World.start_character/2` 路径；抽成共享模块供
  `Zhonglou1.ClosePassage`（4 名僧兵）与 `Zhushe.Move`（乔三槐）使用。
  """

  @doc "在 `room_id` 生成 `npc_id` 的一个新实例，返回 `{:ok, npc_with_pid}` 或 `:error`。"
  def npc(room_id, npc_id) when is_binary(room_id) and is_binary(npc_id) do
    with %Kalevala.Character{} = proto <- Kantele.World.find_npc_definition(npc_id),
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
