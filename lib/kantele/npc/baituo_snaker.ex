defmodule Kantele.NPC.BaituoSnaker do
  @moduledoc """
  白驼山舞蛇人 `accept_fight`（`d/baituo/npc/snaker.c`）。

  LPC 原文：

      if (!objectp(present("mang she", environment(ob)))) {
          if (query("snake_mount") <= 0) {
              message_vision(CYN "舞蛇人愣了愣，说道：嗯…今天俺没抄家伙，算了吧。\\n" NOR, ob);
              return 0;
          }
          message_vision(CYN "舞蛇人大叫一声：竟敢跟老子过不去，尝尝蛇的厉害。\\n" NOR, ob);
          obn = new("/clone/beast/mangshe");
          obn->move(environment(ob));
          obn->kill_ob(ob);
          add("snake_mount", -1);
          return 0;
      }
      message_vision(CYN "舞蛇人大怒道：让你小子尝尝老子的厉害。\\n" NOR, ob);
      return 1;

  注意两个 `return 0` 分支：`cmds/std/fight.c` 对 `accept_fight() == 0`
  会发 `notify_fail("看起来舞蛇人并不想跟你较量。\\n")`，但放蟒蛇分支仍会
  生成并让蟒蛇主动 kill_ob 挑战者。有蟒蛇在场时 `return 1` 正常接战。
  """

  require Logger

  alias Kantele.World.NpcActions.{CallOut, NpcAttack}
  alias Kantele.World.Room

  @no_mangshe "舞蛇人愣了愣，说道：嗯…今天俺没抄家伙，算了吧。\n"
  @release_mangshe "舞蛇人大叫一声：竟敢跟老子过不去，尝尝蛇的厉害。\n"
  @fighting "舞蛇人大怒道：让你小子尝尝老子的厉害。\n"
  @deny "看起来舞蛇人并不想跟你较量。\n"
  @mangshe_id "clone_lib:mangshe"

  def engage_decide(npc, attacker, "fight") do
    room_id = Map.get(npc, :room_id)

    if mang_she_present?(room_id) do
      Room.tell_room(%Room{id: room_id}, @fighting)
      :allow
    else
      if snake_mount(npc) <= 0 do
        Room.tell_room(%Room{id: room_id}, @no_mangshe)
      else
        Room.tell_room(%Room{id: room_id}, @release_mangshe)
        CallOut.schedule(npc, __MODULE__, :spawn_mangshe, 0, [NpcAttack.ref(attacker)])
      end

      {:deny, @deny}
    end
  end

  def engage_decide(_npc, _attacker, _type), do: :allow

  @doc "在舞蛇人进程内放蟒蛇并扣 snake_mount（LPC `new(...)->move(); kill_ob(); add(...,-1)`）。"
  def spawn_mangshe(conn, attacker_ref) do
    npc = conn.character
    room_id = Map.get(npc, :room_id)
    zone_id = room_id |> String.split(":") |> hd()

    with %Kalevala.Character{} = proto <- Kantele.World.find_npc_definition(@mangshe_id),
         sup when is_pid(sup) <-
           GenServer.whereis(Kalevala.World.CharacterSupervisor.global_name(zone_id)),
         mangshe = %{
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
           Kalevala.World.start_character(mangshe,
             supervisor_name: sup,
             communication_module: Kantele.Communication,
             initial_controller: Kantele.Character.SpawnController,
             quit_view: {Kantele.Character.QuitView, "disconnected"}
           ),
         mangshe_ref <- %{id: mangshe.id, pid: pid, name: mangshe.name, room_id: room_id} do
      NpcAttack.kill_ob(mangshe_ref, attacker_ref)
      Kalevala.Character.Conn.put_character(conn, decrement_mount(npc))
    else
      other ->
        Logger.warning("baituo 舞蛇人放蟒蛇失败：#{inspect(other)}")
        conn
    end
  rescue
    e ->
      Logger.warning("baituo 舞蛇人放蟒蛇异常：#{inspect(e)}")
      conn
  end

  defp mang_she_present?(room_id) when is_binary(room_id) do
    Room.npc_characters_by_id(room_id)
    |> Enum.any?(fn npc ->
      name = to_string(Map.get(npc, :name) || "") |> String.downcase()
      aliases = (Map.get(npc, :meta) || %{}) |> Map.get(:aliases, []) |> List.wrap()
      name == "蟒蛇" or "mang she" in aliases or "mangshe" in aliases
    end)
  end

  defp mang_she_present?(_), do: false

  defp snake_mount(%{meta: %{env: env}}) when is_map(env) do
    Map.get(env, "snake_mount", Map.get(env, :snake_mount, 0)) || 0
  end

  defp snake_mount(_), do: 0

  defp decrement_mount(%{meta: %{env: env}} = npc) when is_map(env) do
    current = Map.get(env, "snake_mount", Map.get(env, :snake_mount, 0)) || 0
    %{npc | meta: %{npc.meta | env: Map.put(env, "snake_mount", current - 1)}}
  end

  defp decrement_mount(npc), do: npc
end
