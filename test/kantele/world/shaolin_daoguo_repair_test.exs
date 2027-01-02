defmodule Kantele.World.ShaolinDaoguoRepairTest do
  @moduledoc """
  #1492 少林木人实体 + 道果修理演出链的定向测试。
  
  LPC `dao-guo.c:79-170` 的 `init/repairing_1..4/do_back` 逐段锁定：
  damaged 分支、未损坏分支、50% 修好/修不好、follow none、两次 move 与
  generation token 丢弃旧链。同时锁定 `clone/npc/mu-ren.c` 的原型数据落位。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.NPC.Daoguo, as: DaoguoState
  alias Kantele.World
  alias Kantele.World.DaoguoRepair, as: Repair
  alias Kantele.World.Loader
  alias Kantele.World.NpcInit
  alias Kantele.World.ZoneCache

  @room_id "shaolin:wuchang2"
  @guangchang3 "shaolin:guangchang3"
  @twdian "shaolin:twdian"

  # ---- 假房间：Room.npc_characters_by_id/1 读全局房间进程 ----

  defmodule FakeRoom do
    use GenServer

    def start_link(state), do: GenServer.start_link(__MODULE__, state)

    @impl true
    def init(state), do: {:ok, state}

    @impl true
    def handle_call({:update, _room}, _from, state), do: {:reply, :ok, state}
    def handle_call({:update_items, _items}, _from, state), do: {:reply, :ok, state}

    def handle_call({:set_characters, characters}, _from, _state) do
      {:reply, :ok, %{private: %{characters: characters, item_instances: []}}}
    end
  end

  defp register_room(characters) do
    state = %{private: %{characters: characters, item_instances: []}}
    {:ok, pid} = FakeRoom.start_link(state)
    name = {Kalevala.World.Room, @room_id}

    previous = :global.whereis_name(name)
    if is_pid(previous), do: :global.unregister_name(name)
    :yes = :global.register_name(name, pid)

    on_exit(fn ->
      :global.unregister_name(name)

      if is_pid(previous) and Process.alive?(previous) do
        :global.register_name(name, previous)
      end
    end)

    pid
  end

  # ---- 角色夹具 ----

  defp daoguo(opts \\ []) do
    token = Keyword.get(opts, :token, 7)

    %Kalevala.Character{
      id: "clone_lib:shaolin_dao_guo",
      name: "道果禅师",
      room_id: @room_id,
      pid: Keyword.get(opts, :pid, self()),
      meta: %NonPlayerMeta{
        aliases: ["daoguo chanshi", "daoguo", "chanshi"],
        temp: %{Repair.token_key() => token},
        leader: Keyword.get(opts, :leader)
      }
    }
  end

  defp mu_ren(opts) do
    damaged = Keyword.get(opts, :damaged, true)

    %Kalevala.Character{
      id: "clone_lib:shaolin_mu_ren",
      name: "木人",
      room_id: @room_id,
      pid: Keyword.get(opts, :pid, self()),
      meta: %NonPlayerMeta{
        aliases: ["mu ren", "wood man", "wood"],
        env: %{"damaged" => damaged, "fight_times" => Keyword.get(opts, :fight_times, 3)},
        temp: %{"eff_status_msg" => "它已经被打坏了。"}
      }
    }
  end

  defp mu_ren_ref(opts \\ []) do
    %{
      id: "clone_lib:shaolin_mu_ren",
      pid: Keyword.get(opts, :pid, self()),
      name: "木人",
      room_id: @room_id
    }
  end

  defp conn(character),
    do: %Conn{character: character, private: %Conn.Private{channel_changes: []}}

  defp player_leader do
    %{id: "player:test", pid: self(), name: "测试玩家", room_id: @room_id}
  end

  # ---- 断言助手 ----

  defp channel_texts(conn) do
    (conn.private.channel_changes || [])
    |> Enum.map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp assert_channel(conn, text) do
    assert channel_texts(conn) =~ text,
           "房间广播未包含 #{inspect(text)}；实际为 #{inspect(channel_texts(conn))}"
  end

  defp assert_scheduled(function) do
    assert_receive %Event{
      topic: "npc/call-out",
      data: %{module: Repair, function: ^function}
    }
  end

  defp room_of(conn) do
    (conn.private.update_character || conn.character).room_id
  end

  # ---- 数据落位 ----

  test "mu-ren 原型按 LPC mu-ren.c + fighter.c 落位，且无静态房间放置" do
    world = Kantele.World.TestWorld.load()

    refute Enum.any?(world.characters, &(&1.name == "木人")),
           "LPC 全库无 /clone/npc/mu-ren 静态房间放置，不应凭空生成"

    clone_zone = Enum.find(world.zones, &(&1.id == "clone_lib"))
    ZoneCache.cache(clone_zone)

    prototype =
      Enum.find(Map.values(clone_zone.characters), &(&1.id == "clone_lib:shaolin_mu_ren"))

    assert prototype
    assert prototype.name == "木人"
    assert "mu ren" in prototype.meta.aliases
    assert "wood man" in prototype.meta.aliases
    assert prototype.meta.vitals.max_qi == 300
    assert prototype.meta.vitals.max_jing == 100
    assert prototype.meta.vitals.max_neili == 300
    assert prototype.meta.stats.skills["force"] == 30
    assert prototype.meta.stats.skills["unarmed"] == 30
    assert prototype.meta.env["not_living"] in [true, "true"]
    assert prototype.meta.env["fight_times"] == 0
    assert prototype.meta.env["scale"] == 100
    assert prototype.meta.env["min_exp"] == 5000
    refute Map.has_key?(prototype.meta.env, "damaged"), "LPC 初值未 set damaged，缺省为 0"
    assert prototype.meta.temp["eff_status_msg"] == Repair.healthy_status_msg()

    assert World.find_npc_definition("clone_lib:shaolin_mu_ren").name == "木人"
  end

  # ---- init() 触发 ----

  test "NpcInit 在道果与木人同房间时排链，无木人不触发" do
    room = register_room([daoguo(pid: self()), mu_ren(pid: self())])

    assert NpcInit.init(daoguo(), %{}) == :skip

    assert_receive %Event{
                     topic: "npc/daoguo_repair",
                     data: %{action: "begin", token: token}
                   }
                   when is_integer(token)

    GenServer.call(room, {:set_characters, [daoguo(pid: self())]})
    assert NpcInit.init(daoguo(), %{}) == :skip
    refute_receive %Event{topic: "npc/daoguo_repair"}, 20
  end

  test "非道果 NPC 即使与木人同房间也不触发" do
    register_room([mu_ren(pid: self())])
    other = %{daoguo() | id: "clone_lib:shaolin_xuan_ku", name: "玄苦大师", meta: %NonPlayerMeta{}}

    assert NpcInit.init(other, %{}) == :skip
    refute_receive %Event{topic: "npc/daoguo_repair"}, 20
  end

  # ---- 五段演出 ----

  test "repairing_1 逐字 say 并排 repairing_2（LPC 2+random(3)）" do
    register_room([daoguo(pid: self()), mu_ren(pid: self())])
    result = Repair.repairing_1(conn(daoguo()), mu_ren_ref(), 7, delay_units: 0)

    assert_channel(result, "道果禅师说道：是这个木人吧？ 唔，我来瞧瞧！ 你在边上呆着，看能帮我什么忙。")
    assert_scheduled(:repairing_2)
  end

  test "repairing_2 damaged 分支播查看 vision 并排 repairing_3" do
    register_room([daoguo(pid: self()), mu_ren(damaged: true)])

    result = Repair.repairing_2(conn(daoguo()), mu_ren_ref(), 7, delay_units: 0)

    assert_channel(
      result,
      "道果禅师对着木人瞧了一会，又试着扳动木人的四肢和脑袋，嘴里喃喃念叨着什么。"
    )

    assert_scheduled(:repairing_3)
  end

  test "repairing_2 未损坏分支骂人、follow none、气鼓鼓走并排 do_back" do
    register_room([daoguo(pid: self()), mu_ren(damaged: false)])
    leader = player_leader()

    result = Repair.repairing_2(conn(daoguo(leader: leader)), mu_ren_ref(), 7, delay_units: 0)

    assert_channel(result, "道果禅师说道：这木人好端端地又没坏！ 还大老远地拖着我过来！")
    assert_channel(result, "道果禅师气鼓鼓地走了。")
    assert room_of(result) == @guangchang3
    assert (result.private.update_character || result.character).meta.leader == nil

    assert_receive %Event{
      topic: "follow/unregister",
      data: %{follower_id: "clone_lib:shaolin_dao_guo"}
    }

    assert_scheduled(:do_back)
  end

  test "repairing_3 say + 掏工具 vision 并排 repairing_4" do
    result = Repair.repairing_3(conn(daoguo()), mu_ren_ref(), 7, delay_units: 0)

    assert_channel(result, "道果禅师说道：唔，原来如此，我来修修看吧！")
    assert_channel(result, "他接着从怀里掏出一大堆工具来，打开木人的身体，摆弄了几下。")
    assert_scheduled(:repairing_4)
  end

  test "repairing_4 修好：清 damaged、归零 fight_times 并走完整尾链" do
    register_room([daoguo(pid: self()), mu_ren(pid: self(), damaged: true)])
    leader = player_leader()

    result =
      Repair.repairing_4(conn(daoguo(leader: leader)), mu_ren_ref(), 7,
        delay_units: 0,
        success: true
      )

    assert_receive %Event{
      topic: "npc/daoguo_repair",
      data: %{action: "repaired"}
    }

    assert_channel(result, "道果禅师说道：好，修好了！")
    assert_channel(result, "木人的身体吱吱地扭动了几下，恢复了正常站立的姿态。")
    assert_channel(result, "道果禅师说道：好，那我走了！")
    assert_channel(result, "道果禅师挥了挥手。")
    assert_channel(result, "道果禅师走了出去。")
    assert room_of(result) == @guangchang3
    assert_scheduled(:do_back)
  end

  test "repairing_4 修不好：只播失败 vision，不写木人状态，但走同一尾链" do
    register_room([daoguo(pid: self()), mu_ren(pid: self(), damaged: true)])

    result = Repair.repairing_4(conn(daoguo()), mu_ren_ref(), 7, delay_units: 0, success: false)

    refute_receive %Event{topic: "npc/daoguo_repair"}, 20
    assert_channel(result, "道果禅师叹了口气，说道：看来不行，这木人损坏得太厉害了，没法子修了！")
    assert_channel(result, "道果禅师说道：好，那我走了！")
    assert room_of(result) == @guangchang3
    assert_scheduled(:do_back)
  end

  test "do_back 回 shaolin:twdian" do
    result = Repair.do_back(conn(daoguo()), 7, delay_units: 0)
    assert room_of(result) == @twdian
  end

  test "旧 generation token 的回调被丢弃（等价 remove_call_out）" do
    register_room([daoguo(pid: self()), mu_ren(pid: self())])

    assert Repair.repairing_1(conn(daoguo(token: 8)), mu_ren_ref(), 7, delay_units: 0) ==
             conn(daoguo(token: 8))

    refute_receive %Event{topic: "npc/call-out"}, 20
  end

  # ---- 事件落地 / 骰子口径 ----

  test "npc/daoguo_repair repaired 在木人进程清 damaged 并归零 fight_times" do
    character = mu_ren(fight_times: 9)
    event = %Event{data: %{action: "repaired"}}

    result = DaoguoState.repair_state(conn(character), event)
    latest = result.private.update_character || result.character

    refute Map.has_key?(latest.meta.env, "damaged")
    assert latest.meta.env["fight_times"] == 0
    assert latest.meta.temp["eff_status_msg"] == Repair.healthy_status_msg()
  end

  test "LPC random(2)==0 端口为 :rand.uniform(2)==1" do
    :rand.seed(:exsss, {4, 4, 4})
    assert Repair.repair_success?()

    :rand.seed(:exsss, {2, 2, 2})
    refute Repair.repair_success?()
  end
end
