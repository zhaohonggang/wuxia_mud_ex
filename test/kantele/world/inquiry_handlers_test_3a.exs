defmodule Kantele.World.InquiryHandlers.TeleportServiceTest do
  @moduledoc """
  P5 传送服务问询（kind = "teleport_service"），镜像 LPC `kungfu/class/hu/pingsi.c` 的 `ask_me`：
  出关/办事/出去 三门，同门派 + 在本房（平四所在房间）才受理，然后把玩家
  瞬移到 beijing:majiu 并播报马车文案。
  
  覆盖：InquiryHandlers 注册、asker_id 守门、family 门禁、startroom 门禁、
  target_room/room_id 缺失降级、全流程（广播 + Teleport.teleport 意图 + 成功回话）。
  
  生产调用：`module.run(conn, Map.get(data, :config) || %{}, data)`，
  故测试把 config 放入 `data[:config]`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.TeleportService
  alias Kantele.World.InquiryHandlers

  @room_id "guanwai:xiaoyuan"
  @target_room "beijing:majiu"

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals: Keyword.get(opts, :vitals, %Vitals{}),
      stats: %Stats{combat_exp: Keyword.get(opts, :combat_exp, 0)},
      family: Keyword.get(opts, :family, nil),
      env: Keyword.get(opts, :env, %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "玩家",
        room_id: @room_id,
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      events: []
    }
  end

  defp data(overrides \\ %{}) do
    Map.merge(
      %{
        kind: "teleport_service",
        config: config(),
        npc_name: "平四",
        npc_room_id: @room_id,
        asker_id: "player:test"
      },
      overrides
    )
  end

  defp config(overrides \\ %{}) do
    Map.merge(
      %{
        "kind" => "teleport_service",
        "target_room" => @target_room,
        "startroom" => @room_id,
        "family" => "关外胡家",
        "vision_name" => "平四",
        "success" => "马车已备，请上车。",
        "family_deny" => "你自己没长腿么？",
        "room_deny" => "我这里还有事，你就自己走回去吧。",
        "vision" => "朝远方一招手，顿时几个参客赶着马车驶了过来..."
      },
      overrides
    )
  end

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} ->
        [IO.iodata_to_binary(data)]

      %Kalevala.Character.Conn.EventText{text: %Kalevala.Character.Conn.Text{data: data}} ->
        [IO.iodata_to_binary(data)]

      _ ->
        []
    end)
    |> Enum.join("")
  end

  defp published_visions(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp character(conn), do: conn.private.update_character || conn.character

  # ---- 注册 ----

  describe "InquiryHandlers 注册" do
    test "teleport_service 已注册" do
      assert InquiryHandlers.lookup("teleport_service") == TeleportService
    end
  end

  # ---- 守门：asker_id ----

  describe "run/3 守门：asker_id" do
    test "asker_id 不匹配 → 静默（无输出，conn 不变）" do
      conn2 =
        TeleportService.run(
          conn(),
          Map.get(data(), :config) || %{},
          data(%{asker_id: "player:other"})
        )

      assert out_text(conn2) == ""
      assert conn2.private.channel_changes == []
    end

    test "data 缺 asker_id → 走第二条子句（空 data map）→ conn 不变" do
      conn2 = TeleportService.run(conn(), %{}, %{kind: "teleport_service"})
      assert out_text(conn2) == ""
    end
  end

  # ---- 守门：family ----

  describe "run/3 守门：family" do
    test "家族不符 → 返回 family_deny 文案（带敬称）" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "丐帮"}),
          config(),
          data(%{config: config()})
        )

      assert out_text(conn2) =~ "你自己没长腿么？"
    end

    test "家族匹配 → 不返回 family_deny" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "关外胡家"}),
          config(),
          data(%{config: config()})
        )

      refute out_text(conn2) =~ "你自己没长腿么？"
    end

    test "config 无 family 字段 → 不做家族门禁" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "任意门派"}),
          config(%{"family" => nil}),
          data(%{config: config(%{"family" => nil})})
        )

      refute out_text(conn2) =~ "你自己没长腿么？"
    end
  end

  # ---- 守门：startroom ----

  describe "run/3 守门：startroom" do
    test "不在 startroom → 返回 room_deny 文案（带敬称）" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "关外胡家"}, room_id: "guanwai:other"),
          config(),
          data(%{config: config(), npc_room_id: "guanwai:other"})
        )

      assert out_text(conn2) =~ "我这里还有事，你就自己走回去吧。"
    end

    test "在 startroom → 不返回 room_deny" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "关外胡家"}),
          config(),
          data(%{config: config()})
        )

      refute out_text(conn2) =~ "我这里还有事，你就自己走回去吧。"
    end

    test "config 无 startroom 字段 → 不做房间门禁" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "关外胡家"}, room_id: "anywhere"),
          config(%{"startroom" => nil}),
          data(%{config: config(%{"startroom" => nil}), npc_room_id: "anywhere"})
        )

      refute out_text(conn2) =~ "我这里还有事，你就自己走回去吧。"
    end
  end

  # ---- 边界：缺失 target_room / room_id ----

  describe "do_teleport 降级" do
    test "target_room 缺失 → 不跳转，仍回 success 回话" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "关外胡家"}),
          config(%{"target_room" => nil}),
          data(%{config: config(%{"target_room" => nil})})
        )

      assert out_text(conn2) =~ "马车已备，请上车。"
      # 没有 publish 广播，也没有 subscribe 意图
      refute Enum.any?(conn2.private.channel_changes, fn
               {:publish, _, _, _, _} -> true
               _ -> false
             end)
    end

    test "npc_room_id 缺失 → 不跳转，仍回 success 回话" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "关外胡家"}),
          config(%{"startroom" => nil}),
          data(%{config: config(%{"startroom" => nil}), npc_room_id: nil})
        )

      assert out_text(conn2) =~ "马车已备，请上车。"
    end

    test "target_room 非字符串（如 atom）→ 不跳转" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "关外胡家"}),
          config(%{"target_room" => :foo}),
          data(%{config: config(%{"target_room" => :foo})})
        )

      assert out_text(conn2) =~ "马车已备，请上车。"
    end
  end

  # ---- 全流程：门控通过 + 传送 ----

  describe "全流程：门控通过后传送" do
    test "family + room 均通过 → 广播 vision + Teleport.teleport 意图 + success 回话" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "关外胡家"}),
          config(),
          data(%{config: config()})
        )

      # 成功回话
      assert out_text(conn2) =~ "马车已备，请上车。"

      # 广播 vision 到 NPC 所在房间
      visions = published_visions(conn2)
      assert length(visions) == 1
      assert hd(visions) =~ "平四朝远方一招手"

      # Teleport.teleport 意图：unsubscribe 旧房 + subscribe 新房
      subs =
        Enum.filter(conn2.private.channel_changes, fn
          {:subscribe, "rooms:beijing:majiu", _, _} -> true
          _ -> false
        end)

      assert length(subs) == 1

      unsubs =
        Enum.filter(conn2.private.channel_changes, fn
          {:unsubscribe, "rooms:guanwai:xiaoyuan", _, _} -> true
          _ -> false
        end)

      assert length(unsubs) == 1

      # 角色 room_id 已更新
      assert character(conn2).room_id == @target_room
    end

    test "vision_name 缺失 → 回落到 npc_name" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "关外胡家"}),
          config(%{"vision_name" => nil}),
          data(%{config: config(%{"vision_name" => nil}), npc_name: "平四"})
        )

      visions = published_visions(conn2)
      assert length(visions) == 1
      assert hd(visions) =~ "平四"
    end

    test "vision 缺失 → 回落到默认文案" do
      conn2 =
        TeleportService.run(
          conn(family: %{name: "关外胡家"}),
          config(%{"vision" => nil}),
          data(%{config: config(%{"vision" => nil})})
        )

      visions = published_visions(conn2)
      assert length(visions) == 1
      assert hd(visions) =~ "招手示意"
    end
  end

  # ---- max_exp（侠客岛 long.c / mu.c ask_back） ----

  describe "run/3 守门：max_exp（侠客岛离岛）" do
    test "combat_exp >= max_exp → 只广播拒绝 vision，无私聊、不传送" do
      exp_cfg =
        config(%{
          "family" => nil,
          "startroom" => nil,
          "max_exp" => 100_000,
          "max_exp_vision" => "{npc}冷冷的看了一会儿{name}，才道：“你没长腿？”"
        })

      conn2 =
        TeleportService.run(
          conn(combat_exp: 100_000),
          exp_cfg,
          data(%{config: exp_cfg, npc_name: "龙岛主"})
        )

      assert out_text(conn2) == ""
      visions = published_visions(conn2)
      assert length(visions) == 1
      assert hd(visions) =~ "冷冷的看了一会儿玩家"
      assert hd(visions) =~ "你没长腿？"

      refute Enum.any?(conn2.private.channel_changes, fn
               {:subscribe, "rooms:beijing:majiu", _, _} -> true
               _ -> false
             end)
    end

    test "combat_exp < max_exp → 传送并在目标房间广播 target_vision" do
      exp_cfg =
        config(%{
          "family" => nil,
          "startroom" => nil,
          "max_exp" => 100_000,
          "max_exp_vision" => "{npc}冷冷的看了一会儿{name}，才道：“你没长腿？”",
          "vision_name" => "龙岛主",
          "vision" => "叹了口气，道：“既然这样！还是让李四送你出岛吧！”",
          "target_vision" => "李四陪着{name}走了过来，说了几句话，阴着脸离去了。",
          "success" => "李四送你到海滩，冷冷道：“你这废物！好好练好功夫，别总麻烦我们家岛主。”"
        })

      conn2 =
        TeleportService.run(
          conn(combat_exp: 99_999),
          exp_cfg,
          data(%{config: exp_cfg, npc_name: "龙岛主"})
        )

      assert out_text(conn2) =~ "李四送你到海滩"
      visions = published_visions(conn2)
      assert length(visions) == 2
      assert Enum.any?(visions, &String.contains?(&1, "龙岛主叹了口气"))
      assert Enum.any?(visions, &String.contains?(&1, "李四陪着玩家走了过来"))
      assert character(conn2).room_id == @target_room
    end
  end
end

defmodule Kantele.World.InquiryHandlersTiandihuiQuitTest do
  @moduledoc """
  #831 天地会陈近南 ask_tuihui：party/party_name 门控 + 退会清 party/rank/level。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.Party
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.InquiryHandlers.TiandihuiQuit

  @config %{
    "kind" => "tiandihui_quit",
    "party_name" => "天地会",
    "not_member_msg" => "陈近南笑了笑，对{name}说道：你还没加入我天地会呢，退什么退？\n",
    "look_msg" => "{npc}看了看{name}。",
    "sigh_msg" => "{npc}叹了口气。",
    "quit_say" => "反清复明，就要坚贞志士，你去吧! "
  }

  defp player(opts \\ []) do
    env =
      Keyword.get(opts, :env, %{
        "party/party_name" => "天地会",
        "party/rank" => "青木堂香主",
        "party/level" => 1,
        "detach" => "旧门派"
      })

    %Conn{
      character: %Character{
        id: Keyword.get(opts, :id, "player:test"),
        name: "测试玩家",
        room_id: "beijing:qingmu_dating",
        meta: %PlayerMeta{env: env, marks: %{}}
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data(opts \\ []) do
    %{
      asker_id: Keyword.get(opts, :asker_id, "player:test"),
      asker_name: "测试玩家",
      npc_name: "陈近南",
      npc_room_id: "beijing:qingmu_dating",
      perform_name: Keyword.get(opts, :perform_name, "退会")
    }
  end

  defp updated(conn), do: Map.get(conn.private || %{}, :update_character) || conn.character

  defp publishes(conn) do
    Enum.filter(conn.private.channel_changes, fn
      {:publish, "rooms:" <> _, _, _, _} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _channel, event, _options, _fun} -> event.data.text end)
  end

  test "非天地会成员：只广播原拒绝文案，不触动任何 party 键" do
    conn = player(env: %{"party/party_name" => "丐帮", "party/rank" => "长老"})

    result = TiandihuiQuit.run(conn, @config, data())

    assert publishes(result) == [
             "陈近南笑了笑，对测试玩家说道：你还没加入我天地会呢，退什么退？\n"
           ]

    assert Party.name(updated(result)) == "丐帮"
    assert updated(result).meta.env["party/rank"] == "长老"
  end

  test "从未入会：同样走非成员分支" do
    conn = player(env: %{})

    result = TiandihuiQuit.run(conn, @config, data())

    assert publishes(result) == [
             "陈近南笑了笑，对测试玩家说道：你还没加入我天地会呢，退什么退？\n"
           ]
  end

  test "天地会成员：look → sigh → say，随后清 party/rank/level 并保留其它 env" do
    result = TiandihuiQuit.run(player(), @config, data())

    # Conn.publish_message 把新事件放在 channel_changes 头部，故反转后读出发言顺序。
    assert publishes(result) |> Enum.reverse() == [
             "陈近南看了看测试玩家。\n",
             "陈近南叹了口气。\n",
             "陈近南说道：反清复明，就要坚贞志士，你去吧! \n"
           ]

    character = updated(result)
    assert Party.name(character) == nil
    refute Map.has_key?(character.meta.env, "party/rank")
    refute Map.has_key?(character.meta.env, "party/level")
    refute Map.has_key?(character.meta.env, "party")
    assert character.meta.env["detach"] == "旧门派"
  end

  test "非提问者事件静默忽略" do
    conn = player()
    result = TiandihuiQuit.run(conn, @config, data(asker_id: "player:other"))

    assert result == conn
    assert publishes(result) == []
  end

  test "Party.name 兼容扁平键与 LPC 整体 mapping；quit 清两套键" do
    conn = player(env: %{})

    character = %{
      meta: %{env: %{"party" => %{"party_name" => "天地会", "rank" => "会众", "level" => 1}}}
    }

    set = Party.set(conn.character, "天地会", "会众", 1)
    assert Party.name(set) == "天地会"
    assert Party.name(character) == "天地会"

    quit = Party.quit(set)
    assert Party.name(quit) == nil

    assert Party.quit_keys() == [
             "party/party_name",
             "party/rank",
             "party/level",
             "party",
             "rank",
             "level"
           ]
  end
end

defmodule Kantele.World.InquiryHandlers.TransitJobTest do
  @moduledoc """
  A-5-i 定向测试：监工 `ask_transit()`（guanwai / hangzhou 两套货单）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Communication
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.InquiryHandlers.TransitJob
  alias Kantele.World.Loader
  alias Kantele.World.Room

  @player_id "integration:a5i-transit"

  defmodule FakeRoom do
    use GenServer

    def start_link({room_id, state}) do
      GenServer.start_link(__MODULE__, {room_id, state},
        name: {:global, {Kalevala.World.Room, room_id}}
      )
    end

    @impl true
    def init({room_id, state}) do
      {:ok,
       %{
         data: %Kantele.World.Room{
           id: room_id,
           key: String.split(room_id, ":") |> List.last(),
           zone_id: String.split(room_id, ":") |> hd(),
           state: state
         },
         private: %{characters: [], item_instances: []}
       }}
    end
  end

  defp test_room(prefix), do: "test:a5i_transit_#{prefix}_#{System.unique_integer([:positive])}"

  defp config(profile, room), do: %{"profile" => profile, "startroom" => room}

  defp start_room(room_id, state) do
    case GenServer.start_link(FakeRoom, {room_id, state},
           name: {:global, {Kalevala.World.Room, room_id}}
         ) do
      {:ok, pid} -> pid
      {:error, {:already_started, pid}} -> pid
    end
  end

  defp conn(room_id, opts \\ []) do
    stats = %Stats{
      score: Keyword.get(opts, :score, 5000),
      combat_exp: Keyword.get(opts, :exp, 100_000)
    }

    %Conn{
      character: %Kalevala.Character{
        id: @player_id,
        name: "测试玩家",
        room_id: room_id,
        meta: %PlayerMeta{
          stats: stats,
          vitals: %Vitals{},
          marks: Keyword.get(opts, :marks, %{}),
          temp: Keyword.get(opts, :temp, %{})
        }
      },
      private: %Conn.Private{room: %Room{id: room_id}, channel_changes: []},
      output: []
    }
  end

  defp data(room_id, overrides \\ %{}),
    do:
      %{
        kind: "transit_job",
        npc_name: "监工",
        npc_room_id: room_id,
        asker_id: @player_id,
        asker_name: "测试玩家"
      }
      |> Map.merge(overrides)

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp character(conn), do: conn.private.update_character || conn.character

  test "kind 已注册" do
    assert InquiryHandlers.lookup("transit_job") == TransitJob
  end

  test "UCL：两名监工的 transit 与运货都挂 transit_job profile" do
    chars = Kantele.World.TestWorld.load().characters |> Enum.filter(&(&1.name == "监工"))

    expected = %{
      "guanwai:shichang" => "guanwai",
      "hangzhou:kuangshan" => "hangzhou"
    }

    for {room_id, profile} <- expected do
      found =
        Enum.filter(chars, fn c ->
          c.meta.startroom == room_id and is_map(c.meta.inquiries)
        end)

      assert found != [], "缺少 #{room_id} 监工"

      assert Enum.any?(found, fn c ->
               for key <- ["transit", "运货"],
                   %{"kind" => "transit_job", "profile" => ^profile} <- [c.meta.inquiries[key]] do
                 :ok
               end != []
             end)
    end
  end

  describe "guanwai 门序" do
    test "起点房 / 阅历 / 经验 / 老手 / 在途车" do
      room = test_room("gw")
      start_room(room, %{})
      config = config("guanwai", room)

      assert out_text(TransitJob.run(conn(room), config, data("other:room"))) =~
               "我...我有点头晕..."

      assert out_text(TransitJob.run(conn(room, score: 999), config, data(room))) =~ "你这人阅历这么浅"

      assert out_text(TransitJob.run(conn(room, exp: 29_999), config, data(room))) =~
               "本事太差"

      veteran = conn(room, exp: 300_001, marks: %{"job_transit1" => 1001})
      assert out_text(TransitJob.run(veteran, config, data(room))) =~ "干这活太委屈你了"

      active = conn(room, temp: %{"job/gw_cart" => 1})
      assert out_text(TransitJob.run(active, config, data(room))) =~ "快去！别罗嗦！"
    end

    test "欠货：按向上取整的赔偿数回话" do
      room = test_room("gw")
      start_room(room, %{})
      config = config("guanwai", room)

      case Communication.register("rooms:#{room}", Kantele.RoomChannel, room_id: room) do
        :ok -> :ok
        {:error, :already_registered} -> :ok
      end

      opts = [character: %Kalevala.Character{id: "sub-a5i-debt", room_id: room}]
      :ok = Communication.subscribe("rooms:#{room}", opts)
      on_exit(fn -> Communication.unsubscribe("rooms:#{room}", opts) end)

      debtor = conn(room, marks: %{"job/gw_stone" => 21})
      TransitJob.run(debtor, config, data(room))

      assert_receive {:room_message, msg}
      assert msg =~ "你先赔了二两白银再说"
    end

    test "库存不足：不写标记" do
      room = test_room("gw")
      start_room(room, %{"product/stone" => 799})
      config = config("guanwai", room)

      conn = TransitJob.run(conn(room), config, data(room))
      assert out_text(conn) =~ "现在还没有多少石料呢"
      assert character(conn).meta.marks["job/gw_stone"] == nil
    end

    test "成功：扣库存、生成货车实例、写标记与临时标记" do
      room = test_room("gw")
      start_room(room, %{"product/stone" => 5000})
      config = config("guanwai", room)

      case Communication.register("rooms:#{room}", Kantele.RoomChannel, room_id: room) do
        :ok -> :ok
        {:error, :already_registered} -> :ok
      end

      opts = [character: %Kalevala.Character{id: "sub-a5i-success", room_id: room}]
      :ok = Communication.subscribe("rooms:#{room}", opts)
      on_exit(fn -> Communication.unsubscribe("rooms:#{room}", opts) end)

      conn = TransitJob.run(conn(room), config, data(room))
      character = character(conn)

      assert character.meta.marks["job/gw_stone"] == 3000
      assert character.meta.temp["job/gw_cart"] == 1
      assert Room.get_state_by_id(room, "product/stone") == 2000

      instances =
        :sys.get_state(:global.whereis_name({Kalevala.World.Room, room})).private.item_instances

      assert [instance] = instances
      assert instance.item_id == "clone_lib:cart"
      assert instance.meta["goods/id"] == "stone"
      assert instance.meta["goods/amount"] == 3000
      assert instance.meta["owner_id"] == @player_id

      broadcasts =
        for _ <- 1..3 do
          assert_receive {:room_message, msg}
          msg
        end

      assert Enum.any?(broadcasts, &String.contains?(&1, "送到长安工部石厂去"))
      assert out_text(conn) =~ "交给你一斤石料"
    end
  end

  describe "hangzhou 门序" do
    test "经验门 50000 / 库存矿 300 / 成功扣 1000" do
      room = test_room("hz")
      start_room(room, %{"product/cuprum_ore" => 1200})
      config = config("hangzhou", room)

      assert out_text(TransitJob.run(conn(room, exp: 49_999), config, data(room))) =~
               "本事太差"

      success = TransitJob.run(conn(room), config, data(room))
      assert out_text(success) =~ "交给你一斤铜矿石"
      assert Room.get_state_by_id(room, "product/cuprum_ore") == 200
      assert character(success).meta.temp["job/hz_cart"] == 1
    end
  end
end

defmodule Kantele.World.InquiryHandlers.WeiwangTest do
  @moduledoc """
  北京 NPC `ask_weiwang()`（威望/江湖威望）定向测试。
  
  覆盖：
    - 私有 tell 读取 `meta.stats.weiwang`
    - 两次 `say()` 广播的逐字文案（多数派变体 + 徐天川变体）
    - `asker_id` 防御
    - `beijing.ucl` 8 名 NPC / 16 个关键词全部由占位符切到 `kind = "weiwang"`
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.InquiryHandlers.Weiwang
  alias Kantele.World.Loader

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp conn(weiwang \\ 42) do
    meta = %PlayerMeta{
      vitals: %Kantele.Character.Vitals{qi: 80, max_qi: 100},
      stats: %Stats{combat_exp: 100_000, skills: %{}, weiwang: weiwang},
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "beijing:tiandihui",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data(opts \\ []) do
    %{
      asker_id: Keyword.get(opts, :asker_id, "player:test"),
      asker_name: "测试玩家",
      npc_id: Keyword.get(opts, :npc_id, "beijing_fangang"),
      npc_name: Keyword.get(opts, :npc_name, "樊纲"),
      npc_room_id: Keyword.get(opts, :npc_room_id, "beijing:tiandihui")
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> IO.iodata_to_binary(data)
      %Conn.EventText{text: %Conn.Text{data: data}} -> IO.iodata_to_binary(data)
      _ -> ""
    end)
    |> Enum.join()
  end

  defp channel_texts(conn) do
    # Conn.publish_message 把新事件 cons 到表头；Foreman 真正下发时再 reverse，
    # 这里同样反转，断言顺序才与玩家看到的 LPC 两次 say() 顺序一致。
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  test "kind 已注册到共享分发器" do
    assert InquiryHandlers.lookup("weiwang") == Weiwang
  end

  test "私有 tell 输出当前江湖威望" do
    result = Weiwang.run(conn(37), %{}, data())

    assert output_text(result) =~ "你现在的江湖威望是 37\n"
  end

  test "多数派：两次 say 广播逐字对齐樊纲 LPC" do
    result = Weiwang.run(conn(), %{}, data())

    assert length(result.private.channel_changes) == 2

    assert channel_texts(result) ==
             "\n樊纲说：如果你威望值很高，有些人见了你不但不会杀你，还会教你武功，送你宝贝。\n" <>
               "而且你还可以加入帮会，率领会众去攻打目标，就连去钱庄取钱也会有利息 。。。。。\n" <>
               "樊纲又说：杀某些坏人或救某些好人可以提高江湖威望。\n"
  end

  test "徐天川变体：interest_suffix 覆写为句号且无省略点" do
    config = %{"kind" => "weiwang", "interest_suffix" => "。"}

    result = Weiwang.run(conn(), config, data(npc_id: "beijing_xutianchuan", npc_name: "徐天川"))

    assert channel_texts(result) ==
             "\n徐天川说：如果你威望值很高，有些人见了你不但不会杀你，还会教你武功，送你宝贝。\n" <>
               "而且你还可以加入帮会，率领会众去攻打目标，就连去钱庄取钱也会有利息。\n" <>
               "徐天川又说：杀某些坏人或救某些好人可以提高江湖威望。\n"
  end

  test "asker_id 不是当前玩家 → 空操作" do
    conn0 = conn()
    result = Weiwang.run(conn0, %{}, data(asker_id: "player:other"))

    assert result == conn0
    assert output_text(result) == ""
    assert result.private.channel_changes == []
  end

  test "beijing.ucl：8 NPC 的 16 个威望问询全部回填，徐天川保留句号变体" do
    ucl = File.read!("data/world/beijing.ucl")

    assert length(Regex.scan(~r/kind = "weiwang"/, ucl)) == 16
    refute ucl =~ "inquire about weiwang (unimplemented)"
    assert ucl =~ ~s(interest_suffix = "。")

    for npc <- [
          "fangang",
          "fengjizhong",
          "guananji",
          "jialaoliu",
          "qianlaoben",
          "qibiaoqing",
          "xutianchuan",
          "zhuangyu"
        ] do
      assert ucl =~ "characters \"#{npc}\" {"
    end
  end

  test "Loader 加载后 8 NPC 的威望问询都解析为 weiwang 配置", %{world: world} do
    for {name, suffix} <- [
          {"樊纲", nil},
          {"风际中", nil},
          {"关安基", nil},
          {"贾老六", nil},
          {"钱老本", nil},
          {"祁彪清", nil},
          {"徐天川", "。"},
          {"庄允城", nil}
        ] do
      npc = Enum.find(world.characters, &(&1.name == name)) || raise("#{name} not loaded")

      for key <- ["威望", "江湖威望"] do
        config = npc.meta.inquiries[key] || raise("#{name}/#{key} inquiry not found")
        assert config["kind"] == "weiwang"
        assert Map.get(config, "interest_suffix") == suffix
      end
    end
  end
end
