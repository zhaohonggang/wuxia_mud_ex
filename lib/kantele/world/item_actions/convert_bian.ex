defmodule Kantele.World.ItemActions.ConvertBian do
  @moduledoc """
  灵蛇杖/蛇杖 `bian` 动作（物品动作通道，#52 按 LPC 逐条重写）。

  对应 LPC `d/baituo/obj/lingshezhang.c::convert(string arg)` 与
  `d/baituo/obj/shezhang.c::convert(string arg)`（两者均由
  `add_action("convert", "bian")` 注册，故玩家命令动词是 `bian`）：

      if (arg != "shezhang" && arg != "staff" && arg != "zhang") return 0;
      if (me->query("family/family_name") != "欧阳世家")
          return notify_fail("你不能化杖为蛇。\\n");
      if ((int)me->query("jing") < 100)
          return notify_fail("你的精力不够。\\n");
      if (!present("lingshe zhang" | "shezhang", me))
          return notify_fail("你身上没有灵蛇杖。\\n" | "你身上没有蛇杖。\\n");
      # 灵蛇杖：training < 70 + random(70)；蛇杖：random(training) < 20
      # 失败：message_vision("$N手握...手舞足蹈，好像发疯一般。\\n", me)
      #       + me->receive_damage("jing", 95)（不销毁法杖）
      # 成功：message_vision("$N手握...猛地往地上一摔，将蛇杖化为一条...。\\n", me)
      #       + new("/d/baituo/npc/{lingshe|snake}")->move(environment(me))
      #       + destruct(this_object())

  handler 名（对应 UCL `items.meta.actions[].handler`）：
  - `convert_lingshe`（灵蛇杖）→ 生成 `baituo:lingshe`
  - `convert_snake`（蛇杖）→ 生成 `baituo:snake`
  """
  use Kantele.World.ItemAction

  require Logger
  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Feature.Damage
  alias Kantele.Character.Family
  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @valid_args ["shezhang", "staff", "zhang"]

  @npc_key %{
    "convert_lingshe" => "baituo:lingshe",
    "convert_snake" => "baituo:snake"
  }

  @impl true
  def run(conn, %{
        handler: handler,
        trailing: arg,
        item: item,
        instance: instance,
        room_id: room_id
      }) do
    arg = arg |> to_string() |> String.trim()

    cond do
      not Map.has_key?(@npc_key, handler) ->
        :not_handled

      arg not in @valid_args ->
        :not_handled

      not family_ok?(conn) ->
        render(conn, "你不能化杖为蛇。\n")

      not jing_ok?(conn) ->
        render(conn, "你的精力不够。\n")

      not carrying_required_staff?(conn, handler) ->
        case handler do
          "convert_lingshe" -> render(conn, "你身上没有灵蛇杖。\n")
          _ -> render(conn, "你身上没有蛇杖。\n")
        end

      true ->
        do_convert(conn, handler, item, instance, room_id)
    end
  end

  def run(_conn, _params), do: :not_handled

  defp do_convert(conn, handler, item, instance, room_id) do
    character = current(conn)
    training = training_level(character)

    skill_fail? =
      case handler do
        "convert_lingshe" -> training < 70 + :rand.uniform(70)
        "convert_snake" -> :rand.uniform(max(training, 1)) - 1 < 20
      end

    if skill_fail? do
      mad_text =
        case handler do
          "convert_lingshe" -> "$N手握灵蛇杖手舞足蹈，好像发疯一般。\n"
          _ -> "$N手握蛇杖手舞足蹈，好像发疯一般。\n"
        end

      {:ok, damaged} = Damage.receive_damage(character, :jing, 95)

      conn
      |> RoomHelpers.broadcast_vision(room_id, mad_text)
      |> put_character(damaged)
    else
      case spawn_snpc(handler, room_id, item) do
        {:ok, _pid} ->
          vision_text =
            case handler do
              "convert_lingshe" ->
                "$N手握灵蛇杖手舞足蹈，猛地往地上一摔，将蛇杖化为一条灵蛇。\n"

              _ ->
                "$N手握蛇杖手舞足蹈，猛地往地上一摔，将蛇杖化为一条毒蛇。\n"
            end

          new_inventory = Enum.reject(character.inventory, fn inst -> inst.id == instance.id end)

          conn
          |> RoomHelpers.broadcast_vision(room_id, vision_text)
          |> put_character(%{character | inventory: new_inventory})

        {:error, _reason} ->
          render(conn, "化蛇之术施展失败，灵蛇未能现形。\n")
      end
    end
  end

  # ---- guards -----------------------------------------------------------

  defp family_ok?(conn) do
    character = current(conn)
    family = Map.get(character.meta, :family)
    is_map(family) and Family.name(family) == "欧阳世家"
  end

  defp jing_ok?(conn) do
    character = current(conn)
    jing = Map.get(character.meta.vitals, :jing, 0)
    is_integer(jing) and jing >= 100
  end

  # LPC present("lingshe zhang", me) / present("shezhang", me)：检查玩家背包。
  defp carrying_required_staff?(conn, handler) do
    character = current(conn)
    required = if handler == "convert_lingshe", do: "lingshezhang", else: "shezhang"

    Enum.any?(character.inventory, fn inst ->
      inst.item_id == "baituo:" <> required or
        (is_map(inst.item) and Map.get(inst.item, :id) == "baituo:" <> required)
    end)
  end

  defp training_level(character) do
    case character.meta.stats do
      %Stats{} = stats -> Stats.skill(stats, "training")
      _ -> 0
    end
  end

  # ---- NPC 构建 ----------------------------------------------------------

  defp spawn_snpc(handler, room_id, _item) do
    npc_id = Map.get(@npc_key, handler)
    zone_id = room_id |> String.split(":") |> hd()

    with %Kalevala.Character{} = proto <- Kantele.World.find_npc_definition(npc_id),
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
      {:ok, pid}
    else
      other ->
        Logger.warning("baituo 化蛇 spawn 失败：#{inspect(npc_id)} -> #{inspect(other)}")
        {:error, other}
    end
  rescue
    e ->
      Logger.warning("baituo 化蛇 spawn 异常：#{inspect(e)}")
      {:error, e}
  end

  # ---- helpers ----------------------------------------------------------

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp render(conn, text) when is_binary(text) do
    RoomHelpers.render_to_player(conn, text)
  end
end
