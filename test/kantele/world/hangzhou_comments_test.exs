defmodule Kantele.World.HangzhouCommentsTest.FakeRoom do
  @moduledoc "最小房间进程：`{:global, {Kalevala.World.Room, room_id}}`。"
  use GenServer

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl true
  def init({room_id, opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{
         id: room_id,
         name: Keyword.get(opts, :name, room_id),
         exits: Keyword.get(opts, :exits, []),
         state: Keyword.get(opts, :state, %{})
       },
       private: %{
         characters: Keyword.get(opts, :characters, []),
         item_instances: Keyword.get(opts, :item_instances, [])
       }
     }}
  end
end

defmodule Kantele.World.HangzhouCommentsTest do
  @moduledoc """
  #56 `data/world/hangzhou.comments.txt`（964 行 / 55 块）清理回归测试。
  
  覆盖：
  - `kedian` / `kedian3` / `tiejiangpu` `valid_leave`；`liuzhuang do_knock`；
  - `loveroom` `do_broadcast` / `valid_leave` / `init`（食物/饮水减半）；
  - `shuzhi fire` 暖房门槛与逐字播报；
  - `huo` / `qianlong` / `yuenv` `unconcious = "die"`；
  - `huo recognize_apprentice`（`hangzhou_huo` profile）；
  - `jiangong` `ask_mine` 六门、`do_mine`/`working` 16 步、`halt_working`、`accept_object`；
  - `xiaoer accept_object`；`yuenv teach_me` / `accept_ask("西子捧心")`；
  - `qianlong do_kneel` 与 `TransitJob` 既有覆盖的 UCL 接线核对。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.World
  alias Kantele.Character.GiveEvent
  alias Kantele.World.{HangzhouJiangongAccept, HangzhouXiaoerAccept}
  alias Kantele.World.{InquiryHandlers, Items, Loader, Room}
  alias Kantele.World.{RoomActionHandlers, RoomItemInit, RoomLeaveHandlers}
  alias Kantele.World.InquiryHandlers.{HangzhouMineJob, YuenvTeachMe}
  alias Kantele.World.NpcActions.HangzhouMine
  alias Kantele.World.RoomActions.Hangzhou.Loveroom.{Broadcast, Order}

  @handler Kalevala.World.Room.Callbacks.Kantele.World.Room
  @zone "hangzhou"
  @loveroom "hangzhou:loveroom"
  @kuangshan "hangzhou:kuangshan"
  @shuzhi "hangzhou:shuzhi"

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    Items.put("hangzhou:shuzhi", item(@shuzhi, "大树枝", %{fire_to: "clone_lib:needfire"}))
    Items.put("clone_lib:needfire", item("clone_lib:needfire", "篝火"))

    Items.put(
      "clone_lib:coin",
      item("clone_lib:coin", "铜钱", %{"is_money" => true, "amount" => 1})
    )

    Items.put(
      "clone_lib:gold",
      item("clone_lib:gold", "黄金", %{"is_money" => true, "amount" => 10_000})
    )

    start_supervised!(
      Supervisor.child_spec(
        {Kantele.World.HangzhouCommentsTest.FakeRoom, {@loveroom, name: "相约轩"}},
        id: :hangzhou_fake_loveroom
      )
    )

    start_supervised!(
      Supervisor.child_spec(
        {Kantele.World.HangzhouCommentsTest.FakeRoom, {@kuangshan, name: "铜矿"}},
        id: :hangzhou_fake_kuangshan
      )
    )

    start_supervised!(
      Supervisor.child_spec(
        {Kantele.World.HangzhouCommentsTest.FakeRoom, {"hangzhou:shuzhi_room", name: "山路"}},
        id: :hangzhou_fake_shuzhi_room
      )
    )

    :ok
  end

  # ---- 工具 ------------------------------------------------------------

  defp item(id, name, meta \\ %{}) do
    key = id |> String.split(":") |> List.last()
    meta = Map.put_new(meta, :aliases, [key])
    %Kalevala.World.Item{id: id, name: name, meta: meta, callback_module: Kantele.World.Item}
  end

  defp inst(id, item_id, meta \\ %{}) do
    item_def =
      case Items.get(item_id) do
        {:ok, found} -> found
        _ -> item(item_id, item_id)
      end

    %Instance{id: id, item_id: item_id, item: item_def, meta: meta}
  end

  defp conn(opts \\ []) do
    room_id = Keyword.get(opts, :room_id, @loveroom)

    stats = Keyword.get(opts, :stats, %Stats{combat_exp: 50_000, potential: 0, str: 28, dex: 30})
    stats = %{stats | skills: stats.skills || %{}}

    character = %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:hangzhou"),
      name: Keyword.get(opts, :name, "测试玩家"),
      room_id: room_id,
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals:
          Keyword.get(opts, :vitals, %Vitals{
            qi: 500,
            max_qi: 500,
            jing: 500,
            max_jing: 500,
            neili: 100,
            food: 100,
            water: 100
          }),
        stats: stats,
        combat: Keyword.get(opts, :combat, %Combat{}),
        temp: Keyword.get(opts, :temp, %{}),
        marks: Keyword.get(opts, :marks, %{}),
        env: Keyword.get(opts, :env, %{}),
        coins: Keyword.get(opts, :coins, 0)
      }
    }

    %Conn{
      character: character,
      private: %Conn.Private{
        room: %Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %{data: text} when is_binary(text) -> [text]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp final_char(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp final_char(%{character: character}), do: character

  defp loaded_char(world, key) do
    characters = Enum.find(world.zones, &(&1.id == @zone)) |> Map.get(:characters)
    Map.get(characters, key) || Map.get(characters, String.to_atom(to_string(key)))
  end

  defp loaded_room(world, key) do
    Enum.find(world.rooms, &(&1.id == "#{@zone}:#{key}"))
  end

  # ---- UCL 数据 / 既有覆盖接线 ------------------------------------------

  describe "UCL 数据与既有覆盖" do
    test "hangzhou UCL 通过校验且含全部关键 NPC/房间", %{world: world} do
      assert File.exists?("data/world/hangzhou.ucl")
      assert File.stat!("data/world/hangzhou.comments.txt").size == 0

      assert is_map(loaded_char(world, "huo"))
      assert is_map(loaded_char(world, "jiangong"))
      assert is_map(loaded_char(world, "xiaoer"))
      assert is_map(loaded_char(world, "yuenv"))
      assert is_map(loaded_room(world, "kedian"))
      assert is_map(loaded_room(world, "loveroom"))
    end

    test "huo / qianlong / yuenv unconcious = die", %{world: world} do
      for key <- ["huo", "qianlong", "yuenv"] do
        char = loaded_char(world, key)
        assert Map.get(char.meta || %{}, :unconcious) == "die", "#{key} 缺 unconcious = die"
      end
    end

    test "huo teach.recognize 配置 hangzhou_huo profile", %{world: world} do
      teach = Map.get(loaded_char(world, "huo").meta || %{}, :teach) || %{}
      recognize = Map.get(teach, :recognize)
      assert recognize.profile == "hangzhou_huo"
      assert recognize.allowed_skills == ["muslim"]
      assert recognize.once_temp == "can_learn/huoqingtong"
    end

    test "jiangong / xiaoer / yuenv inquiries 与 accept 接线", %{world: world} do
      jiangong = loaded_char(world, "jiangong").meta

      assert jiangong.inquiries["mine"]["kind"] == "hangzhou_mine_job"
      assert jiangong.inquiries["采矿"]["kind"] == "hangzhou_mine_job"
      assert jiangong.inquiries["transit"]["kind"] == "transit_job"
      assert jiangong.inquiries["运货"]["kind"] == "transit_job"

      assert Enum.any?(jiangong.accept, &(&1.kind == "hangzhou_jiangong"))

      xiaoer = loaded_char(world, "xiaoer").meta
      assert Enum.any?(xiaoer.accept, &(&1.kind == "hangzhou_xiaoer" and &1.min == 500))
      assert Enum.any?(xiaoer.accept, &(&1.kind == "any" and &1.accept == false))

      yuenv = loaded_char(world, "yuenv").meta
      assert yuenv.inquiries["越女剑术"]["kind"] == "yuenv_teach_me"

      assert yuenv.inquiries["西子捧心"]["kind"] == "sect_master_grant"
      assert yuenv.inquiries["西子捧心"]["perform_id"] == "yuenv-jian/xin"
    end

    test "kedian / kedian3 / tiejiangpu valid_leave 与 liuzhuang do_knock 覆盖", %{world: world} do
      kedian = loaded_room(world, "kedian").exit_vetoes

      assert Enum.any?(
               kedian,
               &(&1.direction == "up" and String.contains?(&1.condition, "rent_paid"))
             )

      assert Enum.any?(
               kedian,
               &(&1.direction == "west" and String.contains?(&1.condition, "rent_paid"))
             )

      tiejiangpu = loaded_room(world, "tiejiangpu").exit_vetoes

      assert Enum.any?(tiejiangpu, fn veto ->
               veto.condition && String.contains?(veto.condition, "marks/ouyezi")
             end)

      assert {:ok, {Kantele.World.RoomActions.MessageOnly, :run}} =
               RoomActionHandlers.lookup("hangzhou:liuzhuang", "do_knock")
    end
  end

  # ---- 房间离开副作用 / loveroom ----------------------------------------

  describe "kedian3 / loveroom" do
    test "kedian3 离房 out 清 rent_paid" do
      assert "hangzhou:kedian3" in RoomLeaveHandlers.rooms()
      c = conn(temp: %{"rent_paid" => 1})

      result = RoomLeaveHandlers.run(c, "hangzhou:kedian3", "out")
      temp = final_char(result).meta.temp
      assert Map.has_key?(temp, "rent_paid") == false
    end

    test "loveroom do_broadcast 注册且仅包租者可发三色江湖通告" do
      assert RoomActionHandlers.lookup(@loveroom, "do_broadcast") ==
               {:ok, {Broadcast, :run}}

      assert :not_handled = Broadcast.run(conn(), %{room_id: @loveroom, verb: "do_broadcast"})

      Room.put_state_by_id(@loveroom, "loveroom", %{owner: "player:hangzhou", type: "party"})
      c = Broadcast.run(conn(name: "张三"), %{room_id: @loveroom, verb: "do_broadcast"})
      assert is_struct(c, Conn)
      changes = c.private.channel_changes
      assert length(changes) == 3

      for {:publish, _channel, event, _opts, _error_fun} <- changes do
        assert event.data.text =~ "【江湖通告】"
        assert event.data.text =~ "张三在杭州楼外楼和某人幽会"
      end
    end

    test "loveroom valid_leave：包租者未 order end 时被拦，非包租者放行" do
      Room.put_state_by_id(@loveroom, "loveroom", %{owner: "player:hangzhou", type: "party"})

      assert {:deny, "先用 order end 结束后再走.\n"} =
               @handler.check_exit_vetoes(%Room{id: @loveroom}, %{}, conn().character, "out")

      assert :allow =
               @handler.check_exit_vetoes(
                 %Room{id: @loveroom},
                 %{},
                 conn(id: "player:other").character,
                 "out"
               )

      Order.run(order_conn(), %{room_id: @loveroom, verb: "do_order", trailing: "end"})

      assert :allow =
               @handler.check_exit_vetoes(%Room{id: @loveroom}, %{}, conn().character, "out")
    end

    test "loveroom init：有包租者时 food / water 减半" do
      c = conn(vitals: %Vitals{food: 99, water: 81, qi: 500, max_qi: 500})
      assert RoomItemInit.on_enter(c, @loveroom) == c

      Room.put_state_by_id(@loveroom, "loveroom", %{owner: "player:hangzhou", type: "party"})
      result = RoomItemInit.on_enter(c, @loveroom)
      vitals = final_char(result).meta.vitals
      assert vitals.food == 49
      assert vitals.water == 40
    end
  end

  # ---- hangzhou:shuzhi fire -------------------------------------------

  describe "大树枝 fire" do
    test "房间 warm >= 40 拒绝点火" do
      Room.put_state_by_id("hangzhou:shuzhi_room", "warm", 40)
      c = conn(room_id: "hangzhou:shuzhi_room", inventory: [inst("i1", @shuzhi)])

      result = Kantele.Character.FireCommand.run(c, %{"item_name" => "大树枝"})
      assert out_text(result) =~ "这里已经够热的了，你还是换个地方点火吧。"
      assert final_char(result).inventory |> Enum.any?(&(&1.id == "i1"))
    end

    test "warm < 40 时用专属播报点燃大树枝" do
      Room.put_state_by_id("hangzhou:shuzhi_room", "warm", 0)
      c = conn(room_id: "hangzhou:shuzhi_room", inventory: [inst("i1", @shuzhi)])

      result = Kantele.Character.FireCommand.run(c, %{"item_name" => "大树枝"})
      assert out_text(result) =~ "你用火折点燃了大树枝，一片红红的火光映红了四周。"
      assert final_char(result).inventory == []
    end
  end

  # ---- 霍青桐 recognize_apprentice ------------------------------------

  describe "霍青桐 recognize_apprentice" do
    test "非 muslim 技能拒绝；muslim 首次置 can_learn/huoqingtong，之后静默放行", %{world: world} do
      teacher = loaded_char(world, "huo")
      student = conn(id: "player:student", name: "学生").character

      assert {:error, msg} = Kantele.SectMaster.teachable?(teacher, student, "sword")
      assert msg =~ "找你师父去，别来烦我。"

      assert {:unlock, say, nil, [{:set_temp, "can_learn/huoqingtong", 1}]} =
               Kantele.SectMaster.teachable?(teacher, student, "muslim")

      assert say =~ "我就教你一些回文"

      student2 = %{
        student
        | meta: %{student.meta | temp: %{"can_learn/huoqingtong" => 1}}
      }

      assert :ok = Kantele.SectMaster.teachable?(teacher, student2, "muslim")
    end
  end

  # ---- 监工 ask_mine ---------------------------------------------------

  describe " HangzhouMineJob (ask_mine)" do
    test "注册表已切换为 HangzhouMineJob", %{world: world} do
      jiangong = loaded_char(world, "jiangong")

      for key <- ["mine", "采矿"] do
        assert jiangong.meta.inquiries[key]["kind"] == "hangzhou_mine_job"
      end

      assert HangzhouMineJob = InquiryHandlers.lookup("hangzhou_mine_job")
    end

    test "六道门逐字拒绝" do
      assert gate_text(%{temp: %{"job/mine" => 1}}) =~ "不是让你去采么？"
      assert gate_text(%{stats: %Stats{combat_exp: 9_999}}) =~ "滚开，就你这点本事"

      assert gate_text(%{
               stats: %Stats{combat_exp: 300_001, str: 28},
               marks: %{"job/mine2" => 1001}
             }) =~
               "干这活太委屈你了"

      assert gate_text(%{vitals: %Vitals{qi: 119, max_qi: 500}}) =~ "我看你已经快死了"
      assert gate_text(%{stats: %Stats{combat_exp: 50_000, str: 27}}) =~ "我说你有多点力气"
    end

    test "通过六门后置 job/mine = 1 并给领活文案" do
      c = conn(stats: %Stats{combat_exp: 50_000, str: 28})
      result = HangzhouMineJob.run(c, %{}, %{asker_id: "player:hangzhou"})
      assert out_text(result) =~ "好，你下井去采(mine)些矿石上来"

      assert Map.get(final_char(result).meta.temp, "job/mine") == 1
    end
  end

  defp gate_text(opts) do
    c = conn(Enum.to_list(opts))
    HangzhouMineJob.run(c, %{}, %{asker_id: "player:hangzhou"}) |> out_text()
  end

  # ---- 监工 do_mine / working / halt_working ---------------------------

  describe "HangzhouMine (do_mine / working / halt_working)" do
    test "未领活 / 忙 / 通过的三支判定" do
      assert HangzhouMine.run(conn(), %{room_id: @kuangshan}) |> out_text() =~
               "你又没领活，瞎忙活啥？"

      busy_combat = %Combat{busy: 1}

      assert HangzhouMine.run(conn(combat: busy_combat, temp: %{"job/mine" => 1}), %{
               room_id: @kuangshan
             })
             |> out_text() =~ "你正忙着呢，别着急。"

      result = HangzhouMine.run(conn(temp: %{"job/mine" => 1}), %{room_id: @kuangshan})
      assert out_text(result) =~ "你开始工作。"
      assert Map.get(final_char(result).meta.temp, "job/step") == 1
    end

    test "16 步 working 逐段推进并在第 16 步结算工钱/矿石/经验" do
      Room.put_state_by_id(@kuangshan, "product/cuprum_ore", 0)

      c =
        conn(
          temp: %{"job/mine" => 1, "job/step" => 1},
          stats: %Stats{combat_exp: 50_000, str: 30}
        )

      c = HangzhouMine.working(c)
      assert out_text(c) =~ "你快步的朝井上走去。"
      assert Map.get(final_char(c).meta.temp, "job/step") == 2

      # 直接推进到末段
      c = %{c | private: %{c.private | update_character: nil}}
      c = put_in(c.character.meta.temp, %{"job/mine" => 1, "job/step" => 16})
      c = HangzhouMine.working(c)
      text = out_text(c)
      assert text =~ "你摸了摸了汗，看看空篮子，总算是干完一趟了。"
      assert text =~ "监工看了你搬的石料，道：还行，马马虎虎吧。"
      assert text =~ "你去管事的那里领到了工钱。"
      assert text =~ "经过这次锻炼，你对武学也有了一些体会"

      char = final_char(c)
      assert Map.get(char.meta.temp, "job/mine") == nil
      assert Map.get(char.meta.temp, "job/step") == nil
      assert Map.get(char.meta.marks, "job/mine2") == 1
      assert char.meta.coins == 100 + (30 - 28) * 3
      assert char.meta.stats.combat_exp > 50_000
      assert Room.get_state_by_id(@kuangshan, "product/cuprum_ore") == 12
    end

    test "str >= 35 用监工夸奖文案；halt_working 清两枚 temp" do
      c =
        conn(
          temp: %{"job/mine" => 1, "job/step" => 16},
          stats: %Stats{combat_exp: 50_000, str: 35}
        )

      assert HangzhouMine.working(c) |> out_text() =~ "监工看了你采上来的矿石，点点头道：很好"

      c2 = conn(temp: %{"job/mine" => 1, "job/step" => 3})
      result = HangzhouMine.halt_working(c2)
      char = final_char(result)
      assert Map.get(char.meta.temp, "job/mine") == nil
      assert Map.get(char.meta.temp, "job/step") == nil
    end
  end

  # ---- 店小二 / 监工 accept_object -------------------------------------

  describe "accept_object 专用处理器" do
    test "xiaoer >= 500 钱币置 rent_paid" do
      pid = self()
      c = conn()
      data = %{reply_to: pid}
      item = inst("coin1", "clone_lib:coin", %{amount: 500})

      HangzhouXiaoerAccept.handle(c, nil, item, data, "你")
      assert_receive %Event{topic: "give_character_object/result", data: result}
      assert result.ok == true
      assert result.temp_set == %{"rent_paid" => 1}
      assert result.message =~ "多谢您老，客官请上楼歇息。"

      HangzhouXiaoerAccept.handle(
        c,
        nil,
        inst("coin2", "clone_lib:coin", %{amount: 499}),
        data,
        "你"
      )

      refute_receive %Event{topic: "give_character_object/result", data: %{ok: true}}
    end

    test "jiangong 欠货赔款不足 / 足额 / 无欠货三支" do
      pid = self()
      npc = %{room_id: @kuangshan}
      data = %{reply_to: pid, from_name: "张三", from_job_hz_cuprum_ore: 100}

      HangzhouJiangongAccept.handle(
        conn(),
        npc,
        inst("c1", "clone_lib:coin", %{amount: 999_9}),
        data,
        "张三"
      )

      assert_receive %Event{topic: "give_character_object/result", data: result}
      assert result.ok == false
      assert result.reason == "就这点？一边儿去！"

      HangzhouJiangongAccept.handle(
        conn(),
        npc,
        inst("c2", "clone_lib:coin", %{amount: 10_000}),
        data,
        "张三"
      )

      assert_receive %Event{topic: "give_character_object/result", data: result}
      assert result.ok == true
      assert result.delete_marks == ["job/hz_cuprum_ore"]

      HangzhouJiangongAccept.handle(
        conn(),
        npc,
        inst("c3", "clone_lib:coin", %{amount: 1}),
        %{
          reply_to: pid,
          from_name: "张三",
          from_job_hz_cuprum_ore: 0
        },
        "张三"
      )

      assert_receive %Event{topic: "give_character_object/result", data: result}
      assert result.ok == true
      assert Map.get(result, :delete_marks) == nil
    end

    test "GiveEvent.result_character_object 应用 delete_marks" do
      c = conn(marks: %{"job/hz_cuprum_ore" => 100})

      event = %Event{
        topic: "give_character_object/result",
        data: %{ok: true, delete_marks: ["job/hz_cuprum_ore"]}
      }

      result = GiveEvent.result_character_object(c, event)
      assert Map.has_key?(final_char(result).meta.marks, "job/hz_cuprum_ore") == false
    end
  end

  # ---- 越女 teach_me / 西子捧心 ----------------------------------------

  describe "越女 teach_me 与西子捧心" do
    test "注册表与四门逐字拒绝" do
      assert YuenvTeachMe = InquiryHandlers.lookup("yuenv_teach_me")

      assert Kantele.World.InquiryHandlers.SectMasterGrant =
               InquiryHandlers.lookup("sect_master_grant")

      data = %{asker_id: "player:hangzhou"}

      assert YuenvTeachMe.run(conn(env: %{"gender" => "男性"}), %{}, data) |> out_text() =~
               "这剑法只适合女性修炼"

      known_stats =
        %Stats{dex: 36, skills: %{}}
        |> Stats.set_skill("dodge", 270)
        |> Stats.set_skill("yuenv-jian", 1)

      assert YuenvTeachMe.run(conn(env: %{"gender" => "女性"}, stats: known_stats), %{}, data)
             |> out_text() =~ "你不是已经会了吗"

      assert YuenvTeachMe.run(conn(env: %{"gender" => "女性"}, stats: %Stats{dex: 35}), %{}, data)
             |> out_text() =~ "你先天身法不够"

      assert YuenvTeachMe.run(conn(env: %{"gender" => "女性"}, stats: %Stats{dex: 36}), %{}, data)
             |> out_text() =~ "你轻功火候不足"
    end

    test "四门通过授 yuenv-jian 10 级" do
      c = conn(env: %{"gender" => "女性"}, stats: %Stats{dex: 36})
      stats_with_dodge = Stats.set_skill(c.character.meta.stats, "dodge", 270)
      c = put_in(c.character.meta.stats, stats_with_dodge)

      result = YuenvTeachMe.run(c, %{}, %{asker_id: "player:hangzhou"})
      assert out_text(result) =~ "恩，那好吧，我就教你越女剑术。"
      assert out_text(result) =~ "你学会了越女剑术！"
      assert out_text(result) =~ "下去好好练习吧。"
      assert Stats.skill(final_char(result).meta.stats, "yuenv-jian") == 10
    end
  end

  # ---- 辅助 -----------------------------------------------------------

  defp order_conn do
    c = conn(coins: 20_000)
    Order.run(c, %{room_id: @loveroom, verb: "do_order", trailing: "party"})
  end
end
