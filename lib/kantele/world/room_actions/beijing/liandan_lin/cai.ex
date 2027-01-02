defmodule Kantele.World.RoomActions.Beijing.LiandanLin.Cai do
  @moduledoc """
  `d/beijing/liandan_lin.c` 的 `do_cai`（`add_action("do_cai", "cai")`）。

  后林采药（`cai yao`）：守门后延时结算，可能遇到毒蛇/毒郎中袭击，
  成功则获得药材并提升「本草常识」。

  LPC 依据：`d/beijing/liandan_lin.c` do_cai / cai
  """

  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.World.NpcActions.NpcAttack
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "beijing:liandan_lin"
  @flag "caiyao"

  @msg_not_started "别在这浪费时间了，快走吧。\n"
  @msg_what "你要采什么。\n"
  @msg_fighting "你还在战斗中呢，哪顾得上采药？\n"
  @msg_busy "慢慢找，先别急。\n"
  @msg_tired_jing "你太累了，休息下吧。\n"
  @msg_tired_qi "你太累了，休息下吧。\n"
  @msg_done "东西到手，快去交了吧。\n"

  @vision_step1 "\n$N趴在地上，瞪大了眼睛在草丛中找寻药草，生怕漏掉了目标。\n"
  @vision_snake "\n草丛中一阵晃动，突然钻出一条毒蛇。\n\n"
  @vision_bandit "\n突然间林子后面一阵晃动，跳出一个凶神恶刹的男子，手提一把短刀向你扑来！\n毒郎中狞笑道：嘿嘿，今天真不巧，让你撞见了本爷，本爷今天要财要命。\n\n"
  @vision_success_expert "$N精通百草之道，一眼就发现其中一株草苗与众不同，小心翼翼地将它掘了出来。\n"
  @vision_success_lucky "$N找了半天，终于发现其中一株草苗与其它的草略有不同，小心翼翼地掘了出来。\n"
  @vision_fail "一翻摸索后，草丛中似乎没有$N要找的东西，$N失望的叹了口气。\n"

  @skill_text "在采药过程中你的「本草常识」提高了！\n"

  @npc_dushe "clone_lib:beast_dushe"
  @npc_langzhong "beijing:liandan_langzhong"
  @item_caoyao "beijing:dan_caoyao"

  @impl true
  def run(conn, %{verb: "cai", trailing: arg, room_id: @room_id}) do
    cai(conn, String.trim(arg))
  end

  def run(_conn, _params), do: :not_handled

  defp cai(conn, arg) do
    character = Common.current(conn)

    cond do
      Map.get(Common.temp(character), @flag, 0) < 1 ->
        Common.render(conn, @msg_not_started)

      arg != "yao" ->
        Common.render(conn, @msg_what)

      Common.fighting?(character) ->
        Common.render(conn, @msg_fighting)

      Common.busy?(character) ->
        Common.render(conn, @msg_busy)

      Common.jing(character) < 40 ->
        Common.render(conn, @msg_tired_jing)

      Common.qi(character) < 40 ->
        Common.render(conn, @msg_tired_qi)

      Map.get(Common.temp(character), @flag, 0) == 2 ->
        Common.render(conn, @msg_done)

      true ->
        conn
        |> Common.vision(@room_id, @vision_step1)
        |> Common.start_busy(4)
        |> schedule_finish(character.pid, 2)
    end
  end

  defp schedule_finish(conn, pid, delay_seconds) do
    if is_pid(pid) do
      :timer.apply_after(delay_seconds * 1000, __MODULE__, :fire, [pid, @room_id])
    end

    conn
  end

  def fire(pid, _room_id) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:cai_finish}]}
    })

    :ok
  end

  def fire(_pid, _room_id), do: :ok

  def finish(conn) do
    character = Common.current(conn)

    if character.room_id != @room_id do
      conn
    else
      skill = max(Common.skill(character, "bencao-changshi"), 1)
      shedu = Common.skill(character, "shedu-qiqiao")

      family = Map.get(character.meta, :family, %{}) || %{}
      family_name = Map.get(family, :name) || Map.get(family, "name") || ""

      cond do
        :rand.uniform(8) == 1 and shedu < 100 ->
          # 毒蛇袭击
          conn =
            conn
            |> Common.vision(@room_id, @vision_snake)
            |> maybe_spawn_and_attack(@npc_dushe, character)

        :rand.uniform(10) == 1 and family_name != "五毒教" ->
          # 毒郎中袭击
          conn =
            conn
            |> Common.vision(@room_id, @vision_bandit)
            |> maybe_spawn_and_attack(@npc_langzhong, character)

        :rand.uniform(skill) > 70 ->
          # 专家成功：固定低伤害，获得药材，提升技能
          conn =
            conn
            |> Common.damage_vital(:jing, 10)
            |> Common.damage_vital(:qi, 10)
            |> Common.put_temp(@flag, 2)
            |> Common.vision(@room_id, @vision_success_expert)
            |> Common.give_item(@item_caoyao)

          conn =
            Common.gain_skill(conn, "bencao-changshi", div(Common.int(character), 4) + 1)
            |> Common.render(@skill_text)

        :rand.uniform(10) > 5 ->
          # 一无所获：较高随机伤害
          conn =
            conn
            |> Common.damage_vital(:jing, 10 + :rand.uniform(20) - 1)
            |> Common.damage_vital(:qi, 10 + :rand.uniform(20) - 1)

          Common.vision(conn, @room_id, @vision_fail)

        true ->
          # 幸运成功：随机伤害，获得药材，提升技能
          conn =
            conn
            |> Common.damage_vital(:jing, 10 + :rand.uniform(20) - 1)
            |> Common.damage_vital(:qi, 10 + :rand.uniform(20) - 1)
            |> Common.put_temp(@flag, 2)
            |> Common.vision(@room_id, @vision_success_lucky)
            |> Common.give_item(@item_caoyao)

          conn =
            Common.gain_skill(conn, "bencao-changshi", div(Common.int(character), 4) + 1)
            |> Common.render(@skill_text)
      end
    end
  end

  defp maybe_spawn_and_attack(conn, npc_id, character) do
    case spawn_npc(npc_id, character.room_id) do
      {:ok, npc} ->
        NpcAttack.kill_ob(npc, character_ref(character))
        conn

      _ ->
        conn
    end
  end

  defp spawn_npc(npc_id, room_id) do
    zone_id = String.split(room_id, ":") |> hd()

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
      {:ok, %{npc | pid: pid}}
    else
      _ -> :error
    end
  rescue
    _ -> :error
  catch
    _, _ -> :error
  end

  defp character_ref(character) do
    %{
      id: character.id,
      pid: character.pid,
      name: character.name,
      room_id: character.room_id
    }
  end
end
