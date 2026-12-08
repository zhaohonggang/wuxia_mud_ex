defmodule Kantele.World.Story.ChallengerTest do
  use ExUnit.Case, async: false

  alias Kantele.World.Story.{Challenge, Challenger}

  @server :test_challenger_server

  setup do
    start_supervised!({Challenger, name: @server})

    on_exit(fn ->
      # 收掉摆擂 NPC 进程与登记，房间由 start_supervised 自动回收
      case Process.whereis(@server) do
        nil ->
          :ok

        _pid ->
          case Challenger.current(nil, @server) do
            nil ->
              :ok

            %{pid: npc_pid} ->
              if is_pid(npc_pid) and Process.alive?(npc_pid), do: Process.exit(npc_pid, :shutdown)
          end

          Challenger.despawn(@server)
      end
    end)

    :ok
  end

  test "spawn 在真实房间摆擂并登记（NPC 进程存活、可按房间过滤）" do
    room_id = start_test_room()

    assert {:ok, challenger} = Challenger.spawn(@server, room_id)
    assert challenger.id =~ ~r/^challenge-/
    assert challenger.name == "神秘挑战者"
    assert challenger.accepted_by == nil
    assert challenger.room_id == room_id
    assert Process.alive?(challenger.pid)

    assert Challenger.current(room_id, @server).id == challenger.id
    assert Challenger.current("nope-room-xyz", @server) == nil
  end

  test "spawn 房间不存在时优雅失败" do
    assert {:error, {:room_not_running, "nope-room-xyz"}} =
             Challenger.spawn(@server, "nope-room-xyz")

    assert Challenger.current(nil, @server) == nil
  end

  test "accept 登记应战者并更新状态（先 set_waiting 再 accept）" do
    room_id = start_test_room()
    assert {:ok, challenger} = Challenger.spawn(@server, room_id)

    # 大宗师点评完毕，进入等待状态（LPC master_opinion(4) → CHALLENGER_IS_WAITING）
    assert :ok = Challenger.set_waiting(@server)

    player = %{id: "p-zhang", name: "张三", combat_exp: 150_000}
    assert :ok = Challenger.accept(@server, player)
    assert Challenger.current(room_id, @server).accepted_by == "p-zhang"
    assert Challenger.current(room_id, @server).id == challenger.id
  end

  test "accept 无挑战者时报错" do
    assert {:error, :no_challenger, _msg} = Challenger.accept(@server, %{id: "p", name: "x"})
  end

  test "accept 未等待状态时报错（G-3 条件4）" do
    room_id = start_test_room()
    assert {:ok, _challenger} = Challenger.spawn(@server, room_id)
    # 状态为 :spawned，不是 :waiting，应拒绝
    assert {:error, :not_waiting, _msg} =
             Challenger.accept(@server, %{id: "p", name: "x", combat_exp: 150_000})
  end

  test "accept 已被他人接下时报错（G-3 条件3）" do
    room_id = start_test_room()
    assert {:ok, _challenger} = Challenger.spawn(@server, room_id)
    Challenger.set_waiting(@server)

    assert :ok = Challenger.accept(@server, %{id: "p1", name: "甲", combat_exp: 150_000})

    assert {:error, :accepted_by_other, "这次挑战已经被甲接下了。"} =
             Challenger.accept(@server, %{id: "p2", name: "乙", combat_exp: 150_000})
  end

  test "accept 经验过强被拒绝并标记 too_cheap（G-2/G-3 条件5）" do
    room_id = start_test_room()
    assert {:ok, _challenger} = Challenger.spawn(@server, room_id)
    Challenger.set_waiting(@server)

    # 挑战者 exp=200_000，玩家 exp=700_000 (> 3×=600_000) → too_cheap
    assert {:error, :not_qualified, _msg} =
             Challenger.accept(@server, %{id: "p", name: "张三", combat_exp: 700_000})
  end

  test "accept 经验过弱被拒绝（G-2/G-3 条件6）" do
    room_id = start_test_room()
    assert {:ok, _challenger} = Challenger.spawn(@server, room_id)
    Challenger.set_waiting(@server)

    # 挑战者 exp=200_000，玩家 exp=50_000 (< 1/2×=100_000) → too_weak
    assert {:error, :not_qualified, _msg} =
             Challenger.accept(@server, %{id: "p", name: "张三", combat_exp: 50_000})
  end

  test "accept 经验在区间内可应战（G-2）" do
    room_id = start_test_room()
    assert {:ok, _challenger} = Challenger.spawn(@server, room_id)
    Challenger.set_waiting(@server)

    # 挑战者 exp=200_000，玩家 exp=150_000 (在 100_000~600_000 之间) → 合格
    assert :ok = Challenger.accept(@server, %{id: "p", name: "张三", combat_exp: 150_000})
  end

  test "accept 缺省 combat_exp 跳过经验检查（向后兼容）" do
    room_id = start_test_room()
    assert {:ok, _challenger} = Challenger.spawn(@server, room_id)
    Challenger.set_waiting(@server)

    # 无 combat_exp 字段，跳过 exp 区间检查
    assert :ok = Challenger.accept(@server, %{id: "p", name: "张三"})
  end

  test "on_died 命中登记则收摊，不命中则保持" do
    room_id = start_test_room()
    assert {:ok, challenger} = Challenger.spawn(@server, room_id)

    # 无关 id：保持登记
    Challenger.on_died(@server, "nope-id", %{id: "p-other", name: "路人"})
    :timer.sleep(20)
    assert Challenger.current(room_id, @server).id == challenger.id

    # 命中 id：收摊（广播由下次 spawn 的 announce 覆盖，无需断言精确文案）
    Challenger.on_died(@server, challenger.id, %{id: "p-zhang", name: "张三"})
    :timer.sleep(20)
    assert Challenger.current(room_id, @server) == nil
  end

  test "despawn 收摊" do
    room_id = start_test_room()
    assert {:ok, _challenger} = Challenger.spawn(@server, room_id)
    assert Challenger.despawn(@server) == true
    assert Challenger.current(room_id, @server) == nil
  end

  test "S-05 国籍权重与 LPC opinion/msg、challenge() 文案逐字落位" do
    assert Challenge.challenge_nations() == [
             "日本",
             "日本",
             "日本",
             "天竺",
             "英吉利",
             "法兰西",
             "西班牙",
             "葡萄牙",
             "比利时",
             "荷兰"
           ]

    assert Challenge.opinion_lines("日本") == [
             [
               "此人来自东洋扶桑，据说那里的东洋刀法极其怪异。",
               "东洋扶桑远在东海之外，那里的武士擅长使用窄刃长刀。"
             ],
             ["是啊，东洋忍术也是诡秘得很。", "没错，不过东洋刀造型奇特，配合忍术还是颇有威力。"],
             [
               "哼！此人气焰如此嚣张，实为习武者大忌！",
               "此人可谓鼠目寸光，须知武道无穷，一丝也马虎不得！"
             ]
           ]

    assert Challenge.challenge_lines("田中", "日本") == [
             "我！大和武士田中，来向你们中原武人挑战！谁敢出来迎战？",
             "我就是东洋扶桑国的田中，你们中原有没有人是我的对手？",
             "我田中代表大和武士来向你们挑战，有种的就给我滚出来！"
           ]

    assert Challenge.challenge_lines("张三", "英吉利") == [
             "我来自英吉利，听说你们中原武术高明，特地前来切磋切磋！",
             "我是英吉利皇家骑士团的张三，中原有谁愿意和我一较高低？"
           ]
  end

  test "S-05 show_time 按 NATURE_D->game_time 格式生成两种文案" do
    assert Challenge.show_time(1, "二千零二十六年冬三月一日零时") ==
             "不知不觉之间，时间到了二千零二十六年冬三月一日零时。"

    assert Challenge.show_time(2, "二千零二十六年冬三月一日零时") ==
             "岁月如梭，说话间就到了二千零二十六年冬三月一日零时。"

    assert String.match?(Challenge.show_time(), ~r/年.*月.*日.*时。/)
  end

  test "S-05 太差/等待/战斗喊话文案与概率判定逐字落位" do
    assert Challenge.too_cheap_line("田中", 0) == "田中怒道：谁敢这么说？你算是什么人？"
    assert Challenge.too_cheap_line("田中", 1) == "“砰”的一声，田中被打得飞了出去，眼看是活不成了。"
    assert Challenge.too_cheap_line("田中", 2) == "达摩祖师：罪过！罪过！"
    assert Challenge.too_cheap_line("田中", 3) == nil

    assert Challenge.waiting_line("田中", 0, 1) == nil
    assert Challenge.waiting_line("田中", 7, 1) == "田中摇摇头，又叹叹气，一副不屑的样子。”"
    assert Challenge.waiting_line("田中", 9, 2) == "田中：我也算是来过了，看来还是不要在这浪费时间了。"

    assert Challenge.taunt_line("男性", "张三", "壮士", 1, 3) ==
             "王语嫣大声喊道：壮士，加油！壮士加油！"

    assert Challenge.taunt_line("女性", "张三", "姑娘", 2, 1) ==
             "苗人凤大声喊道：张三，不要怕，往上攻！"

    # LPC random(3) 2/3 静默，只有掷出 0 才喊话。
    refute Challenge.fighting_silence?(1)
    assert Challenge.fighting_silence?(2)
    assert Challenge.fighting_silence?(3)
  end

  test "S-05 大宗师 query_self 逐字落位" do
    assert Challenge.self_title(%{gender: "男性", age: 91, class: "fighter"}) == "老头子"
    assert Challenge.self_title(%{gender: "男性", age: 92, class: nil}) == "老头子"
    assert Challenge.self_title(%{gender: "男性", age: 48, class: nil}) == "在下"
  end

  test "spawn 保留国籍、opinion 与 challenge 文案" do
    room_id = start_test_room()
    opinion = ["东洋刀法怪异。", "忍术诡秘。", "气焰嚣张。"]
    line = "我！大和武士田中，来向你们中原武人挑战！谁敢出来迎战？"

    assert {:ok, challenger} =
             Challenger.spawn(@server, room_id,
               nation: "日本",
               opinion: opinion,
               challenge_line: line
             )

    assert challenger.nation == "日本"
    assert challenger.opinion == opinion
    assert challenger.challenge_line == line
  end

  test "accept 保存门派前缀所需的应战者信息并进入 fighting" do
    room_id = start_test_room()
    assert {:ok, _challenger} = Challenger.spawn(@server, room_id, nation: "日本")
    assert :ok = Challenger.set_waiting(@server)

    player = %{
      id: "p-zhang",
      name: "张三",
      combat_exp: 150_000,
      family_name: "少林派",
      gender: "男性",
      respect_title: "壮士",
      room_id: room_id,
      weiwang: 100
    }

    assert :ok = Challenger.accept(@server, player)

    challenger = Challenger.current(room_id, @server)
    assert challenger.state == :fighting
    assert challenger.accepted_name == "张三"
    assert challenger.accepted_gender == "男性"
    assert challenger.accepted_respect == "壮士"
    assert challenger.accepted_room_id == room_id
    assert challenger.accepted_weiwang == 100
    assert challenger.generate_class == "japanese"
    assert challenger.with_ob == "p-zhang"
  end

  test "set_state 与大宗师候选池按 LPC 顺序工作" do
    room_id = start_test_room()
    assert {:ok, _challenger} = Challenger.spawn(@server, room_id)

    Challenger.reset_masters(Challenger.master_profiles())
    selected = Challenger.take_master(@server)
    assert selected.name in ["黄裳", "独孤求败", "葵花太监", "霍山"]

    Challenger.set_state(:too_cheap, @server)
    assert Challenger.current(room_id, @server).state == :too_cheap
  end

  test "despawn_silent 清场但不保留登记" do
    room_id = start_test_room()
    assert {:ok, challenger} = Challenger.spawn(@server, room_id)

    assert Challenger.despawn_silent(@server) == true
    assert Challenger.current(room_id, @server) == nil
    refute Process.alive?(challenger.pid)
  end

  # ---- 测试房间 ----

  # 测试世界未加载（test env kickoff=false），自建一个独立 zone：
  # 本 zone 角色监督器 + 房间都用唯一名字，测试结束由 start_supervised 回收，
  # 不污染真实 liuxi 世界。
  defp start_test_room() do
    zone_id = "tzone-#{System.unique_integer([:positive])}"
    room_id = "troom-#{System.unique_integer([:positive])}"

    # room/look 会画小地图，需要缓存一份 test zone（空图即可）
    Kantele.World.ZoneCache.cache(%Kantele.World.Zone{
      id: zone_id,
      name: "创世山",
      mini_map: %Kantele.MiniMap{id: zone_id, cells: %{}}
    })

    start_supervised!(
      {Kalevala.World.CharacterSupervisor,
       [name: Kalevala.World.CharacterSupervisor.global_name(zone_id)]}
    )

    room = %Kantele.World.Room{
      id: room_id,
      key: "storytest",
      zone_id: zone_id,
      name: "试炼擂台",
      description: "一座临时搭建的擂台，专供接引初入江湖的豪杰。",
      exits: [],
      features: [],
      flags: []
    }

    options = %{
      room: room,
      item_instances: [],
      config: %{
        supervisor_name: Kalevala.World.CharacterSupervisor.global_name(zone_id),
        callback_module: Kantele.World.Room
      },
      genserver_options: [name: Kalevala.World.Room.global_name(room)]
    }

    {:ok, _pid} = start_supervised({Kalevala.World.Room, options})
    room_id
  end
end
