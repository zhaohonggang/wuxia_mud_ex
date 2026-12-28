defmodule Kantele.World.HengyangCommentsTest.FakeRoom do
  @moduledoc "房间 state 最小替身（room_id → `:global` 进程名）。"
  use GenServer

  def start_link({room_id, state}) do
    GenServer.start_link(__MODULE__, {room_id, state},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl true
  def init({room_id, state}) do
    {:ok, %{data: %Kantele.World.Room{id: room_id, state: state}, private: %{}}}
  end
end

defmodule Kantele.World.HengyangCommentsTest do
  @moduledoc """
  #60 衡阳 `hengyang.comments.txt` 迁移回归测试。

  覆盖：
  - 房间动作注册表（#60 新补 7 房 15 个 handler + 既有注册）
  - `HengyangTian` 田伯光 accept_fight（女性拒战）
  - `NpcInit.Hengyang` 店小二踢丐帮乞丐
  - 黑沙潭 `valid_leave` 三次轻功掷骰 veto
  - 猎人 `recognize_apprentice` 技能白名单
  - 水莲洞带火折进房 `init()`（`marks/点`）
  - `zigaihole` 石桌/坑 item_desc 与 `do_pick`
  - `henshan_chufang` `do_serve` 门控与发放
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Event
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.SectMaster
  alias Kantele.World.ItemDescHandlers
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Hengyang.CaveFireInit
  alias Kantele.World.HengyangCommentsTest.FakeRoom
  alias Kantele.World.NpcInit.Hengyang, as: XiaoerInit

  @handler Kalevala.World.Room.Callbacks.Kantele.World.Room

  setup do
    start_supervised!({FakeRoom, {"hengyang:zigaihole", %{}}}, id: :zigaihole)
    start_supervised!({FakeRoom, {"hengyang:henshan_chufang", %{"ricewater" => 5}}}, id: :chufang)
    :ok
  end

  # ---- 注册表 --------------------------------------------------------------

  describe "room_action_handlers 注册表" do
    @expected [
      {"hengyang:furong1", "do_climb"},
      {"hengyang:furong1", "do_pull"},
      {"hengyang:furong1", "do_think"},
      {"hengyang:zigaihole", "do_move"},
      {"hengyang:zigaihole", "do_pick"},
      {"hengyang:inzhushendong", "do_gua"},
      {"hengyang:inzhushendong", "do_canwu"},
      {"hengyang:liufugate", "do_knock"},
      {"hengyang:liufugate", "do_push"},
      {"hengyang:outzigai1", "do_push"},
      {"hengyang:outzigai1", "do_tiao"},
      {"hengyang:outzhushendong", "do_climb"},
      {"hengyang:outzigai", "do_climb"},
      {"hengyang:outzigai", "do_tiao"},
      {"hengyang:shuiliandong", "do_tiao"},
      {"hengyang:xuanyadi", "do_climb"},
      {"hengyang:inhole2", "do_use"},
      {"hengyang:inhole3", "do_use"},
      {"hengyang:inhole3", "do_zou"},
      {"hengyang:ontree2", "do_la"},
      {"hengyang:ontree2", "do_tiao"},
      {"hengyang:tianquan_hole", "do_ba"},
      {"hengyang:tianquan_hole", "do_he"},
      {"hengyang:tianquan_hole", "do_xue"},
      {"hengyang:xuanya", "do_climb"},
      {"hengyang:xuanya", "do_tiao"},
      {"hengyang:zigai4", "do_use"},
      {"hengyang:zigai4", "do_zou"},
      {"hengyang:henshan_chufang", "do_serve"}
    ]

    test "UCL 中全部 hengyang 房间动作均有 handler" do
      for {room_id, action} <- @expected do
        assert RoomActionHandlers.registered?(room_id, action),
               "缺少 #{room_id} #{action} 的 handler"
      end
    end

    test "item_desc_handlers 已登记 zigaihole 动态文案" do
      assert {:ok, _} = ItemDescHandlers.lookup("hengyang:zigaihole", "room_temp")
      assert {:ok, _} = ItemDescHandlers.lookup("hengyang:zigaihole", "room_temp_tiers")
    end
  end

  # ---- 田伯光 accept_fight -------------------------------------------------

  describe "田伯光 accept_fight" do
    test "女性攻击者被拒" do
      attacker = %{meta: %{env: %{"gender" => "女性"}}}

      assert {:deny, "田伯光笑道：花姑娘？杀了太可惜了的。\n"} =
               Kantele.NPC.HengyangTian.engage_decide(%{}, attacker, "fight")
    end

    test "男性攻击者放行" do
      attacker = %{meta: %{env: %{"gender" => "男性"}}}

      assert :allow = Kantele.NPC.HengyangTian.engage_decide(%{}, attacker, "fight")
    end
  end

  # ---- 店小二踢乞丐 --------------------------------------------------------

  describe "店小二 init / saying / kicking" do
    test "丐帮且 begging>10 触发喝斥与踢出" do
      player = %{
        pid: self(),
        meta: %{
          family: %{name: "丐帮"},
          stats: %Stats{skills: %{"begging" => 20}}
        }
      }

      assert :skip = XiaoerInit.init(%{name: "店小二"}, player, %Conn{})
      assert_receive %Event{topic: "npc/init/effects", data: %{effects: effects}}
      assert {:text, text} = Enum.at(effects, 0)
      assert String.contains?(text, "你这臭要饭的进来干什麽")
      assert {:vision, vision, exclude_actor: true} = Enum.at(effects, 1)
      assert String.contains?(vision, "{npc}")
      assert {:force_move, "hengyang:hengyang1"} = Enum.at(effects, 2)
    end

    test "非丐帮不触发" do
      player = %{
        pid: self(),
        meta: %{
          family: %{name: "少林派"},
          stats: %Stats{skills: %{"begging" => 20}}
        }
      }

      assert :skip = XiaoerInit.init(%{name: "店小二"}, player, %Conn{})
      refute_receive %Event{topic: "npc/init/effects"}
    end
  end

  # ---- 黑沙潭 valid_leave --------------------------------------------------

  describe "黑沙潭 up 跃瀑布" do
    test "轻功 0 必落第一档" do
      room = %Room{id: "hengyang:heishatan", exit_vetoes: []}
      mover = %{meta: %{stats: %Stats{skills: %{"dodge" => 0}}}}

      assert {:deny, "你使劲儿一蹦，离瀑布顶还有数丈远就掉了下来，摔的鼻青脸肿。\n"} =
               @handler.check_exit_vetoes(room, %{}, mover, "up")
    end

    test "轻功 200 可放行" do
      room = %Room{id: "hengyang:heishatan", exit_vetoes: []}
      mover = %{meta: %{stats: %Stats{skills: %{"dodge" => 200}}}}

      # 三次 random(200) 全部 > 40 的概率约 0.58；多试几次必有一次放行
      assert Enum.any?(1..20, fn _ ->
               @handler.check_exit_vetoes(room, %{}, mover, "up") == :allow
             end)
    end

    test "其他方向不受限" do
      room = %Room{id: "hengyang:heishatan", exit_vetoes: []}
      mover = %{meta: %{stats: %Stats{skills: %{"dodge" => 0}}}}

      assert :allow = @handler.check_exit_vetoes(room, %{}, mover, "down")
    end
  end

  # ---- 猎人 recognize_apprentice -------------------------------------------

  describe "猎人 recognize_apprentice" do
    test "未给捕兽夹时不触发技能白名单拒绝（由 valid_learn 报素无往来）" do
      teacher = %{id: "hengyang:hunter", name: "猎人", meta: %{}}
      student = %{meta: %{marks: %{}, stats: %Stats{}}}

      assert SectMaster.teachable?(teacher, student, "sword") !=
               {:error, "我只能传授你驭兽术(training)和狩猎技巧(hunting)。"}
    end

    test "已给捕兽夹但请求非训练技能 → 拒绝文案" do
      teacher = %{id: "hengyang:hunter", name: "猎人", meta: %{}}
      student = %{meta: %{marks: %{"hunter" => 1}, stats: %Stats{}}}

      assert {:error, "我只能传授你驭兽术(training)和狩猎技巧(hunting)。"} =
               SectMaster.teachable?(teacher, student, "sword")
    end

    test "已给捕兽夹且请求 hunting / training → 放行" do
      teacher = %{id: "hengyang:hunter", name: "猎人", meta: %{}}
      student = %{meta: %{marks: %{"hunter" => 1}, stats: %Stats{}}}

      assert SectMaster.teachable?(teacher, student, "hunting") !=
               {:error, "我只能传授你驭兽术(training)和狩猎技巧(hunting)。"}

      assert SectMaster.teachable?(teacher, student, "training") !=
               {:error, "我只能传授你驭兽术(training)和狩猎技巧(hunting)。"}
    end
  end

  # ---- 水莲洞带火折 init ---------------------------------------------------

  describe "水莲洞带火折进房" do
    test "zigai4 带火折置 marks/点，不带则清除" do
      fire = %{
        item: %Kalevala.World.Item{
          id: "xiyu:fire",
          name: "火折",
          meta: %{aliases: ["fire"]}
        }
      }

      conn = conn(inventory: [fire], temp: %{"marks/点" => nil})
      updated = CaveFireInit.on_enter(conn, "hengyang:zigai4")
      assert PlayerMeta.get_temp(character_of(updated).meta, "marks/点") == 1

      conn = conn(inventory: [], temp: %{"marks/点" => 1})
      updated = CaveFireInit.on_enter(conn, "hengyang:zigai4")
      assert PlayerMeta.get_temp(character_of(updated).meta, "marks/点") in [nil, false]
    end
  end

  # ---- zigaihole -----------------------------------------------------------

  describe "zigaihole do_pick" do
    test "未移石桌不能拿书" do
      out = run_action("hengyang:zigaihole", "do_pick", "pick", "book", conn())
      assert output(out) == "你要拿什么？\n"
      assert Room.get_state_by_id("hengyang:zigaihole", "marks/拿") in [nil, false]
    end

    test "移开石桌后可拿紫盖剑谱，并置 marks/拿" do
      Room.put_state_by_id("hengyang:zigaihole", "marks/移", 1)
      assert Room.get_state_by_id("hengyang:zigaihole", "marks/移") == 1
      out = run_action("hengyang:zigaihole", "do_pick", "pick", "book", conn())
      assert out.private.channel_changes != []
      assert Room.get_state_by_id("hengyang:zigaihole", "marks/拿") == 1
    end
  end

  # ---- henshan_chufang -----------------------------------------------------

  describe "henshan_chufang do_serve" do
    test "非衡山派领不到饭" do
      out = run_action("hengyang:henshan_chufang", "do_serve", "serve", "", conn())
      assert output(out) == "厨师大眼一瞪，说道：你又不是衡山派的，吃白食啊？\n"
    end

    test "衡山派领馒头与清水且 ricewater 递减" do
      char = %Kalevala.Character{
        id: "player:test",
        name: "张三",
        room_id: "hengyang:henshan_chufang",
        meta: %PlayerMeta{
          family: %{name: "衡山派"},
          temp: %{},
          vitals: %Kantele.Character.Vitals{}
        },
        inventory: []
      }

      conn = %Conn{character: char, private: %Private{channel_changes: []}, output: []}
      out = run_action("hengyang:henshan_chufang", "do_serve", "serve", "", conn)
      assert Room.get_state_by_id("hengyang:henshan_chufang", "ricewater") == 4
      assert published(out) != []
    end
  end

  # ---- helpers -------------------------------------------------------------

  defp conn(opts \\ []) do
    %Conn{
      character: %Kalevala.Character{
        id: "player:hengyang_test",
        name: "张三",
        room_id: "hengyang:zigaihole",
        meta: %PlayerMeta{
          temp: Keyword.get(opts, :temp, %{}),
          vitals: %Kantele.Character.Vitals{}
        },
        inventory: Keyword.get(opts, :inventory, [])
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
  end

  defp run_action(room_id, handler, verb, arg, conn) do
    case RoomActionHandlers.lookup(room_id, handler) do
      {:ok, {mod, fun}} ->
        apply(mod, fun, [conn, %{verb: verb, trailing: arg, room_id: room_id}])

      other ->
        flunk("未注册 #{room_id} #{handler}: #{inspect(other)}")
    end
  end
end
