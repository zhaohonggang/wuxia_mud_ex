defmodule Kantele.World.RegisterCommentsTest do
  @moduledoc """
  #17 `register.comments.txt`（13 块）补齐项的定向测试：

  - `RoomLeaveHandlers`：`entry` 广播与四个天性房间的 `out` / 非 `out` 分支
  - `Yanluodian.Wash`：`washto` 门序、随机 kar/per、washed 标记
  - `Yanluodian.Born`：`born` 门序、出生地/世家改姓、剥落背包、特技授予
  - `RegisterEmail`：`register` / `decide` 邮箱二连
  - `NpcInit.Register` / `NpcInitEvent`：四天性 NPC 入场、地藏王与水笙 greeting
  - `RegisterPrison` / `CatcherCaptureEvent` / `FreeCommand`：抓回/收押/释放文案与落点
  - 注册表：`RoomActionHandlers` / `NpcActionHandlers` 登记情况
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kalevala.Event
  alias Kantele.Character.NpcInitEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.NpcInit.Register, as: RegisterInit
  alias Kantele.World.RegisterPrison
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Register.Yanluodian.Born
  alias Kantele.World.RoomActions.Register.Yanluodian.Wash
  alias Kantele.World.RoomLeaveHandlers
  alias Kantele.World.NpcActions.RegisterEmail

  @yanluodian "register:yanluodian"
  @entry "register:entry"

  defp conn_in(room_id, overrides \\ %{}) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %Vitals{qi: 1000, max_qi: 1000, jing: 500, max_jing: 500},
        Map.get(overrides, :vitals, %{})
      )

    meta = %PlayerMeta{
      vitals: vitals,
      stats: Map.merge(Stats.new(), Map.get(overrides, :stats, %{})),
      env: Map.get(overrides, :env, %{}),
      temp: Map.get(overrides, :temp, %{}),
      damage: Map.get(overrides, :damage, %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: Map.get(overrides, :id, "player:test"),
        name: Map.get(overrides, :name, "测试"),
        pid: self(),
        room_id: room_id,
        attributes: Map.get(overrides, :attributes, %{}),
        inventory: Map.get(overrides, :inventory, []),
        meta: meta
      },
      private: %Private{
        room: %Room{id: room_id, key: "r", zone_id: "register", actions: %{}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp joined(conn), do: texts(conn) |> Enum.join()

  defp final_char(conn), do: conn.private.update_character || conn.character

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.flat_map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _options, _error_fun}
      when is_binary(text) ->
        [text]

      _ ->
        []
    end)
    |> Enum.join("\n")
  end

  # `Room.tell_room/3` 按 `"rooms:<id>"` 频道订阅者投递 `{:room_message, msg}`。
  defp subscribe_room(room_id), do: subscribe_room_as(room_id, self())

  defp subscribe_room_as(room_id, pid) do
    channel = "rooms:#{room_id}"

    case Kantele.Communication.register(channel, Kantele.RoomChannel, room_id: room_id) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok =
      Kalevala.Communication.subscribe(
        Kantele.Communication.config([])[:channel_ets_key],
        channel,
        pid,
        character: %Kalevala.Character{id: "test-subscriber", room_id: room_id}
      )
  end

  defp collect_room_messages do
    receive do
      {:room_message, msg} -> [msg | collect_room_messages()]
    after
      0 -> []
    end
  end

  defp room_messages, do: Enum.join(collect_room_messages(), "\n")

  # ---- 注册表 ----

  test "房间与 NPC 动词注册表包含 #17 全部 handler" do
    assert {:ok, {Wash, :run}} = RoomActionHandlers.lookup(@yanluodian, "do_wash")
    assert {:ok, {Born, :run}} = RoomActionHandlers.lookup(@yanluodian, "do_born")
    assert {:ok, {RegisterEmail, :run}} = NpcActionHandlers.lookup(@entry, "register")
    assert {:ok, {RegisterEmail, :run}} = NpcActionHandlers.lookup(@entry, "decide")

    # #17 的 5 个 register 房间必须都在；注册表后来还承接了客店 rent_paid 清理等
    # 其它房间（见 RoomLeaveHandlers 注释），故此处按「包含」断言而非全等。
    rooms = RoomLeaveHandlers.rooms()

    for room_id <- [
          "register:entry",
          "register:roome",
          "register:roomn",
          "register:rooms",
          "register:roomw"
        ] do
      assert room_id in rooms
    end
  end

  # ---- Yanluodian.Wash ----

  test "washto 参数门序与成功写入" do
    bad = conn_in(@yanluodian)

    assert Wash.do_wash(bad, "20 20 20") |> joined() =~ "指令格式：washto"
    assert Wash.do_wash(bad, "31 20 20 9") |> joined() =~ "膂力参数不能大于30"
    assert Wash.do_wash(bad, "9 20 30 21") |> joined() =~ "膂力参数不能小于10"
    assert Wash.do_wash(bad, "20 20 20 9") |> joined() =~ "身法参数不能小于10"
    # LPC sscanf("%d %d %d %d") 忽略尾参
    assert Wash.do_wash(bad, "20 20 20 20 1") |> joined() =~ "你跳入忘忧池"
    assert Wash.do_wash(bad, "20 20 30 11") |> joined() =~ "属性总和必须为80"

    ok = Wash.do_wash(bad, "20 20 20 20", fn _ -> 10 end)
    assert joined(ok) =~ "你跳入忘忧池"
    assert joined(ok) =~ "只听“啪”的一声"
    assert joined(ok) =~ "膂力：【 20 】 悟性：【 20 】"
    assert final_char(ok).meta.stats.str == 20
    assert final_char(ok).meta.stats.kar == 14
    assert final_char(ok).meta.stats.per == 14
    assert final_char(ok).meta.temp["washed"] == 1
  end

  # ---- Yanluodian.Born ----

  test "born 前置门控：未洗点 / 非中文地名 / 未知出生地" do
    conn = conn_in(@yanluodian)

    assert Born.do_born(conn, "扬州人氏") |> joined() =~ "你先在忘忧池中洗一下(washto)"

    washed = conn_in(@yanluodian, temp: %{"washed" => 1})
    assert Born.do_born(washed, "yangzhou") |> joined() =~ "你必须输入中文地名"
    assert publishes(Born.do_born(washed, "不存在的地名")) =~ "牛头恶狠狠的对"
  end

  test "born 扬州人氏：设落点、剥落背包、授予与生俱来特技、两段广播" do
    inventory = [
      %Kalevala.World.Item.Instance{id: "i1", item_id: "clone_lib:cloth", meta: %{}},
      %Kalevala.World.Item.Instance{id: "i2", item_id: "clone_lib:newbie_book", meta: %{}}
    ]

    conn =
      conn_in(@yanluodian,
        temp: %{"washed" => 1},
        inventory: inventory
      )

    result = Born.do_born(conn, "扬州人氏")
    char = final_char(result)
    env = char.meta.env

    assert env[:startroom] == "city:kedian"
    assert env[:born] == "扬州人氏"
    assert env[:born_family] == "没有"
    assert env[:registered] == true
    assert env[:setup_done] == true
    assert env[:mud_age] == 0
    assert env[:age] == 14
    assert length(char.inventory) == 1
    assert hd(char.inventory).item_id == "clone_lib:newbie_book"
    assert char.attributes["special_skills"] != %{}
    assert publishes(result) =~ "牛头飞起一脚"
    assert publishes(result) =~ "揉揉眼睛"

    assert result.events
           |> Enum.any?(
             &match?(
               %Event{
                 topic: Kalevala.Event.Movement,
                 data: %Kalevala.Event.Movement{
                   direction: :to,
                   room_id: "city:kedian"
                 }
               },
               &1
             )
           )
  end

  test "born 世家改姓与名字长度/字符门" do
    conn = conn_in(@yanluodian, temp: %{"washed" => 1})

    assert Born.do_born(conn, "欧阳世家 欧阳一二三四五") |> joined() =~ "你的名字太长了"
    assert Born.do_born(conn, "欧阳世家 A") |> joined() =~ "请你用中文起名字"

    ok = Born.do_born(conn, "欧阳世家 欧阳小小")
    char = final_char(ok)
    assert char.name == "欧阳小小"
    assert char.meta.env[:surname] == "欧阳"
    assert char.meta.env[:purename] == "小小"
    assert char.meta.env[:born_family] == "欧阳世家"
    assert char.meta.env[:startroom] == "baituo:dating"
  end

  # ---- RegisterEmail ----

  test "register / decide 邮箱二连门序" do
    conn = conn_in(@entry)

    assert publishes(RegisterEmail.do_register(conn, @entry, "")) =~ "注册的email地址你得给我啊"
    assert publishes(RegisterEmail.do_register(conn, @entry, "bad-email")) =~ "我怎么没有见过这么怪的email地址"
    assert publishes(RegisterEmail.do_decide(conn, @entry)) =~ "你要决定什么"

    pending = RegisterEmail.do_register(conn, @entry, "test@example.com")
    assert final_char(pending).meta.temp["email"] == "test@example.com"
    assert joined(pending) =~ "如无错误，请输入(decide)决定"

    done = RegisterEmail.do_decide(pending, @entry)
    assert final_char(done).meta.env[:email] == "test@example.com"
    assert final_char(done).meta.env[:registered] == true
    assert publishes(done) =~ "好了！你的email地址已经注册了"

    assert publishes(RegisterEmail.do_register(done, @entry, "b@c.com")) =~ "你不是已经注册过了吗"
    assert publishes(RegisterEmail.do_decide(done, @entry)) =~ "行了行了"
  end

  # ---- RoomLeaveHandlers ----

  test "register:entry 离开广播狄云文案" do
    # 行动者自己被 tell_room 排除，另挂一名旁观订阅者验证 $N → 玩家姓名。
    observer = self()

    spawn(fn ->
      subscribe_room_as(@entry, self())
      send(observer, :subscribed)

      receive do
        {:room_message, msg} -> send(observer, {:observed, msg})
      after
        1_000 -> send(observer, :timeout)
      end
    end)

    assert_receive :subscribed, 1_000

    conn = conn_in(@entry)
    result = RoomLeaveHandlers.run(conn, @entry, "east")
    assert joined(result) =~ "狄云对你一抱拳，道：人生路全靠自己走，朋友走好！"
    assert_receive {:observed, msg}, 1_000
    assert msg =~ "狄云对测试一抱拳"
  end

  test "register:roome 走 out 设置天性与 startroom 并可能授特技" do
    conn =
      conn_in("register:roome",
        env: %{"combat/dietimes" => 3},
        attributes: %{"special_skills" => %{}}
      )

    result = RoomLeaveHandlers.run(conn, "register:roome", "out")
    char = final_char(result)

    assert char.meta.character == "光明磊落"
    assert char.meta.env["startroom"] == "city:guangchang"
    assert joined(result) =~ "陆天抒对你笑道：去吧！去吧！"
    assert Map.has_key?(char.attributes["special_skills"], "wrath")
    assert joined(result) =~ "你领悟了特技愤怒之心(help special)。"
  end

  test "register:roomw 走 east 播花铁干挽留台词" do
    subscribe_room("register:roomw")
    conn = conn_in("register:roomw")
    result = RoomLeaveHandlers.run(conn, "register:roomw", "east")
    msgs = room_messages()
    assert msgs =~ "花铁干对你嗤笑了一声"
    assert msgs =~ "哼，没眼光！"
    assert final_char(result).meta.character == nil
  end

  # ---- NpcInit.Register ----

  test "天性 NPC 入场广播两句 say 并私有 tell 天性说明" do
    npc = %Kalevala.Character{name: "陆天抒", room_id: "register:roome"}
    player = %Kalevala.Character{name: "测试", pid: self(), room_id: "register:roome"}

    assert {:vision, text} = RegisterInit.init(npc, player)
    assert text =~ "光明磊落"
    assert text =~ "郭靖、萧峰"
    assert_received %Event{topic: "npc/init/effects", data: %{effects: [{:text, tell}]}}
    assert tell =~ "关于光明磊落天性的说明"
  end

  test "地藏王：未投胎提示 washto 并塞天书；已投胎非巫师踢出" do
    npc = %Kalevala.Character{name: "地藏王", room_id: @yanluodian}

    unborn = %Kalevala.Character{
      name: "测试",
      pid: self(),
      room_id: @yanluodian,
      meta: %PlayerMeta{env: %{startroom: @yanluodian}}
    }

    assert {:vision, text} = RegisterInit.init(npc, unborn)
    assert text =~ "你快快在无忧池中洗脱筋骨(指令：washto)"

    assert_received %Event{
      topic: "npc/init/effects",
      data: %{effects: effects}
    }

    assert {:give_item, "clone_lib:newbie_book"} in effects

    born = %Kalevala.Character{
      name: "测试",
      pid: self(),
      room_id: @yanluodian,
      meta: %PlayerMeta{env: %{startroom: @yanluodian, born: "扬州人氏"}}
    }

    assert :skip = RegisterInit.init(npc, born)

    assert_received %Event{
      topic: "npc/init/effects",
      data: %{effects: kick_effects}
    }

    assert {:force_move, "city:guangchang"} in kick_effects
  end

  test "水笙：未选品质私聊两句" do
    npc = %Kalevala.Character{name: "水笙", room_id: @entry}

    player = %Kalevala.Character{
      name: "测试",
      pid: self(),
      room_id: @entry,
      meta: %PlayerMeta{env: %{}}
    }

    assert :skip = RegisterInit.init(npc, player)
    assert_received %Event{topic: "npc/init/effects", data: %{effects: [{:text, whisper}]}}
    assert whisper =~ "你还没有选择品质"
    assert whisper =~ "help gift"
  end

  # ---- NpcInitEvent / RegisterPrison ----

  test "free_ob 落点按鬼魂/活人分流并播三段文案" do
    assert RegisterPrison.free_startroom(true) == "death:gate"
    assert RegisterPrison.free_startroom(false) == "city:wumiao"
    assert RegisterPrison.arrival_text("测试") =~ "直挺挺的躺在地上"

    conn = conn_in("register:prison", env: %{startroom: "register:prison"})

    result =
      NpcInitEvent.effects(conn, %{
        data: %{effects: [{:free_prison, "测试"}]}
      })

    assert final_char(result).meta.env[:startroom] == "city:wumiao"
    assert joined(result) =~ "你眼前一黑"
    assert publishes(result) =~ "忽然两个小鬼冒了出来，拎住"
    assert publishes(result) =~ "直挺挺的躺在地上"
  end

  test "catch_back / catch_ob 文案区分" do
    {back_tpl, back_others} = RegisterPrison.catch_back("测试")
    {ob_tpl, ob_others} = RegisterPrison.catch_ob("测试")

    assert back_tpl =~ "好家伙！我让你跑"
    assert ob_tpl =~ "站住！你犯案了，快跟我们走吧！"
    assert back_others == ob_others
    assert back_others =~ "测试不见了？！！"
  end
end
