defmodule Kantele.World.HuashanCommentsTest.FakeRoom do
  @moduledoc "房间 state / 角色最小替身（room_id → `:global` 进程名）。"
  use GenServer

  def start_link({room_id, state, characters}) do
    GenServer.start_link(__MODULE__, {room_id, state, characters},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl true
  def init({room_id, state, characters}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: state},
       private: %{characters: characters, item_instances: []}
     }}
  end

  def set_characters(room_id, characters) do
    :sys.replace_state({:global, {Kalevala.World.Room, room_id}}, fn state ->
      put_in(state, [:private, :characters], characters)
    end)
  end
end

defmodule Kantele.World.HuashanCommentsTest do
  @moduledoc """
  #64 华山 `huashan.comments.txt` 迁移回归测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Event
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.World.{HuashanTellerAccept, NpcActionHandlers, Room, RoomActionHandlers}
  alias Kantele.World.InquiryHandlers.HuashanTellerForge
  alias Kantele.World.ItemDescHandlers
  alias Kantele.World.NpcActions.HuashanDoctor
  alias Kantele.World.NpcGreeting.HuashanRenYingying
  alias Kantele.World.RoomActions.Huashan.{Buwei2, Common, Init, Jzroad5, LockPuzzle, Vetoes}
  alias Kantele.World.HuashanCommentsTest.FakeRoom

  @rooms ~w(
    huashan:buwei2
    huashan:chufang
    huashan:jinshedong
    huashan:jushi
    huashan:jzroad5
    huashan:jzroad6
    huashan:kuihua_1
    huashan:kuihua_2
    huashan:lianhua
    huashan:jianzhong
    huashan:lockroom1
    huashan:lockroom2
    huashan:lockroom3
    huashan:lockroom4
    huashan:lockroom5
    huashan:lockroom6
    huashan:s
    huashan:x
    huashan:sgyhole
    huashan:sgyhole1
    huashan:sgyhole2
    huashan:sgyhole3
    huashan:sgyhole4
    huashan:shanhongpb
    huashan:shufang
    huashan:stone
    huashan:xiaolu2
    huashan:xiuxishi
    huashan:yunuci
    huashan:ziqitai
    huashan:bingqifang
    huashan:chaopath2
    huashan:shandong
    huashan:doctorroom
    huashan:ren_yingying
  )

  setup do
    for id <- @rooms do
      start_supervised!({FakeRoom, {id, %{}, []}}, id: String.to_atom("room_" <> id))
    end

    for {id, name, meta} <- [
          {"huashan:paper", "信纸", %{aliases: ["letter paper", "paper"]}},
          {"huashan:letter", "手信", %{aliases: ["hand letter"]}},
          {"huashan:zhujian", "竹剑", %{aliases: ["zhujian", "jian", "sword"]}},
          {"clone_lib:silver", "白银", %{"is_money" => true, "amount" => 100, "value" => 100}},
          {"clone_lib:sword_book2", "剑法心得", %{}},
          {"xiyu:fire", "火折", %{aliases: ["fire", "huozhe"]}}
        ] do
      Kantele.World.Items.put(id, %Kalevala.World.Item{
        id: id,
        name: name,
        meta: meta,
        callback_module: Kantele.World.Item
      })
    end

    :ok
  end

  # ---- 注册表与 UCL --------------------------------------------------------

  describe "注册表与 UCL" do
    test "UCL 中全部华山房间动作均已有 handler" do
      expected = [
        {"huashan:buwei2", "do_move"},
        {"huashan:chaoyang", "do_la"},
        {"huashan:chaoyang", "do_jump"},
        {"huashan:chufang", "do_serve"},
        {"huashan:jianzhong", "do_move"},
        {"huashan:jianzhong", "do_pick"},
        {"huashan:jianzhong", "do_jump"},
        {"huashan:jinshedong", "do_ba"},
        {"huashan:jinshedong", "do_climb"},
        {"huashan:jinshedong", "do_wa"},
        {"huashan:jushi", "do_move"},
        {"huashan:jushi", "do_pick"},
        {"huashan:jzroad5", "do_use"},
        {"huashan:jzroad5", "do_zuan"},
        {"huashan:kuihua_1", "do_look"},
        {"huashan:kuihua_2", "do_climb"},
        {"huashan:lianhua", "do_tiao"},
        {"huashan:lianhua", "do_jump"},
        {"huashan:sgyhole", "do_mianbi"},
        {"huashan:sgyhole1", "do_break"},
        {"huashan:sgyhole2", "do_mianbi"},
        {"huashan:sgyhole2", "do_think"},
        {"huashan:sgyhole3", "do_mianbi"},
        {"huashan:sgyhole4", "do_mianbi"},
        {"huashan:shanhongpb", "do_cross"},
        {"huashan:shanhongpb", "do_jump"},
        {"huashan:shufang", "do_zhengli"},
        {"huashan:stone", "do_jump"},
        {"huashan:xiaolu2", "do_kick"},
        {"huashan:xiaolu2", "do_knock"},
        {"huashan:xiaolu2", "do_push"},
        {"huashan:xiuxishi", "do_close"},
        {"huashan:xiuxishi", "do_open"},
        {"huashan:yunuci", "do_jump"},
        {"huashan:ziqitai", "do_climb"}
      ]

      for {room_id, handler} <- expected do
        assert {:ok, {_mod, :run}} = RoomActionHandlers.lookup(room_id, handler),
               "缺少 #{room_id} #{handler}"
      end

      for n <- 1..6 do
        assert RoomActionHandlers.registered?("huashan:lockroom#{n}", "do_move")
      end
    end

    test "dynamic item_desc 与 doctor accept 已注册" do
      assert {:ok, {_m1, :run}} = ItemDescHandlers.lookup("huashan:xiaolu2", "look_men")
      assert {:ok, {_m2, :run}} = ItemDescHandlers.lookup("huashan:s", "look_door")

      assert {:ok, {_m3, :run}} =
               ItemDescHandlers.lookup("huashan:jinshedong", "room_state_tiers")

      assert NpcActionHandlers.registered?("huashan:doctorroom", "accept")
    end

    test "华山 UCL 李铁嘴的伪造问询与 accept 规则已特化" do
      text = File.read!("data/world/huashan.ucl")

      assert Regex.match?(~r/\{ key = "伪造" value = \{ kind = "huashan_teller_forge" \} \}/, text)
      assert Regex.match?(~r/\{ kind = "huashan_teller" accept = true \}/, text)
      refute Regex.match?(~r/\(: do_forge :\)/, text)
    end
  end

  # ---- 李铁嘴伪造书信状态机 -------------------------------------------------

  describe "HuashanTellerAccept / do_forge" do
    test "伪造问询写入 marks/李 并广播私聊" do
      c = conn(room: "huashan:stown")
      data = %{asker_id: c.character.id, npc_room_id: "huashan:stown", npc_name: "李铁嘴"}

      out = HuashanTellerForge.run(c, %{}, data)
      assert Common.truthy?(PlayerMeta.get_temp(current_char(out).meta, "marks/李"))
      assert output(out) =~ "每封信"
      assert vision_texts(out) |> Enum.join("") =~ "嘿嘿嘿"
    end

    test "marks/李 + 信纸 → marks/李3，并销毁信纸" do
      parent = self()
      instance = %{id: "paper-1", item_id: "huashan:paper"}

      HuashanTellerAccept.handle(
        conn(),
        %{id: "huashan:teller", room_id: "huashan:stown"},
        instance,
        %{
          from_temp_marks_li: 1,
          reply_to: parent,
          from_name: "张三",
          respect: "大侠"
        },
        "张三"
      )

      assert_receive %Event{topic: "give_character_object/result", data: data}
      assert data.ok == true
      assert data.instance_id == "paper-1"
      assert data.temp_set == %{"marks/李3" => 1, "marks/李" => 0}
      assert data.message =~ "五十两银子"
    end

    test "marks/李4 + 5000 文银 → 发放手信并清 marks/李4" do
      parent = self()
      instance = %{id: "silver-1", item_id: "clone_lib:silver", meta: %{amount: 5000}}

      HuashanTellerAccept.handle(
        conn(),
        %{id: "huashan:teller", room_id: "huashan:stown"},
        instance,
        %{
          from_temp_marks_li4: 1,
          reply_to: parent,
          from_name: "张三",
          respect: "少侠"
        },
        "张三"
      )

      assert_receive %Event{topic: "give_character_object/result", data: data}
      assert data.ok == true
      assert data.grant_items == ["huashan:letter"]
      assert data.temp_set == %{"marks/李4" => 0}
      assert data.message =~ "少侠"
    end

    test "500 文写条幅 / 50 文写信 / 低于 50 文拒收" do
      parent = self()
      npc = %{id: "huashan:teller", room_id: "huashan:stown"}

      for {amount, expected} <- [{500, true}, {50, true}, {10, false}] do
        HuashanTellerAccept.handle(
          conn(),
          npc,
          %{id: "silver-#{amount}", item_id: "clone_lib:silver", meta: %{amount: amount}},
          %{reply_to: parent, from_name: "张三"},
          "张三"
        )

        assert_receive %Event{topic: "give_character_object/result", data: data}
        assert data.ok == expected
      end
    end
  end

  # ---- 妙手郎中与任盈盈 -----------------------------------------------------

  describe "NPC 私有动作与问候" do
    test "doctor accept zigong 男性改无性并置 marks/自宫" do
      c = conn(room: "huashan:doctorroom")

      out =
        HuashanDoctor.run(c, %{verb: "accept", trailing: "zigong", room_id: "huashan:doctorroom"})

      assert out != :not_handled
      char = current_char(out)
      assert char.meta.env["gender"] == "无性"
      assert PlayerMeta.mark(char.meta, "自宫") == 1
    end

    test "doctor accept 非 zigong 放行全局命令" do
      c = conn(room: "huashan:doctorroom")

      assert HuashanDoctor.run(c, %{
               verb: "accept",
               trailing: "other",
               room_id: "huashan:doctorroom"
             }) ==
               :not_handled
    end

    test "任盈盈问候：dex/int 双 >=25 才托付并置 marks/feng-qingyang" do
      npc = %{id: "huashan:ren_yingying", name: "任盈盈", room_id: "huashan:ren_yingying"}
      high = conn(room: "huashan:ren_yingying", stats: %Stats{dex: 30, int: 30})
      low = conn(room: "huashan:ren_yingying", stats: %Stats{dex: 10, int: 30})

      assert {:say, [line], {:trap_effects, effects}} =
               HuashanRenYingying.greet(npc, high.character)

      assert line =~ "令狐大哥"
      assert {:set_mark, "marks/feng-qingyang", 1} in effects
      assert {:text, "任盈盈说道：请你务必找到我令狐大哥.\n"} in effects

      assert {:say, [_], {:trap_effects, effects2}} = HuashanRenYingying.greet(npc, low.character)
      refute Enum.any?(effects2, &match?({:set_mark, _, _}, &1))
    end
  end

  # ---- 房间拦阻与机关 -------------------------------------------------------

  describe "valid_leave 特化" do
    test "bingqifang 携带超过一把竹剑时拒绝离开" do
      inv = [
        %{item_id: "huashan:zhujian"},
        %{item_id: "huashan:zhujian"}
      ]

      mover = conn(inventory: inv).character
      assert {:deny, msg} = Vetoes.check(%{id: "huashan:bingqifang"}, nil, mover, "east")
      assert msg =~ "带走一把竹剑"

      mover1 = conn(inventory: [%{item_id: "huashan:zhujian"}]).character
      assert :allow = Vetoes.check(%{id: "huashan:bingqifang"}, nil, mover1, "east")
    end

    test "chaopath2 施戴子在场时挡非华山派与低经验" do
      FakeRoom.set_characters("huashan:chaopath2", [
        %{id: "huashan_shidaizi", meta: %{aliases: ["shi daizi"]}}
      ])

      mover = conn().character

      assert {:deny, _, effects: [{:vision, text}]} =
               Vetoes.check(%{id: "huashan:chaopath2"}, nil, mover, "eastup")

      assert text =~ "长老清修之处"
    end

    test "高根明 beg_huashan 与劳德诺剑宗 southup 守卫门" do
      mover = conn(temp: %{"beg_huashan" => 1}).character

      assert {:deny, msg, effects: [{:vision, text}]} =
               Vetoes.check(%{id: "huashan:square"}, nil, mover, "northeast")

      assert msg =~ "高根明"
      assert text =~ "奸细"

      sword = %PlayerMeta{
        temp: %{},
        vitals: %Vitals{qi: 300, max_qi: 300, jing: 100, max_jing: 100},
        stats: %Stats{},
        env: %{"gender" => "男性"},
        family: %{family_name: "华山剑宗"},
        combat: %Combat{}
      }

      jianzong = %{conn().character | meta: sword}

      assert {:deny, _, effects: [{:vision, advise}]} =
               Vetoes.check(%{id: "huashan:laojun"}, nil, jianzong, "southup")

      assert advise =~ "剑宗廿五年前"

      repented = %{jianzong | meta: %{sword | temp: %{"beg_huashan" => 1}}}
      assert :allow = Vetoes.check(%{id: "huashan:laojun"}, nil, repented, "southup")
    end

    test "shandong 进入山洞附过洞文案" do
      assert {:allow, effects: [{:text, text}]} =
               Vetoes.check(%{id: "huashan:shandong"}, nil, conn().character, "in")

      assert text =~ "四周漆黑一片"
    end
  end

  describe "六室石门机关" do
    test "get_result 对称差与 torch_description 格式" do
      assert LockPuzzle.get_result("1345", "236") == "14526"
      assert LockPuzzle.get_result("1345", "1345") == ""
      LockPuzzle.reset()
      assert LockPuzzle.torch_description() =~ "都熄灭了"
    end

    test "按正确顺序 F、A、B、C、D、E 可解锁并开启 enter 出口" do
      LockPuzzle.reset()

      assignment = %{
        "huashan:lockroom1" => "F",
        "huashan:lockroom2" => "A",
        "huashan:lockroom3" => "B",
        "huashan:lockroom4" => "C",
        "huashan:lockroom5" => "D",
        "huashan:lockroom6" => "E"
      }

      Common.put_room_state("huashan:s", "lock_assignment", assignment)
      Enum.each(~w(1 2 3 4 5), fn n -> LockPuzzle.openlock("huashan:lockroom#{n}") end)
      assert LockPuzzle.unlocked?() == false
      assert LockPuzzle.openlock("huashan:lockroom6") == "UNLOCKED"
      assert LockPuzzle.unlocked?() == true
      assert LockPuzzle.torch_description() =~ "石门陷入地下"
      assert Kantele.World.RoomActions.DynamicExit.open?("huashan:s", "enter")
      LockPuzzle.reset()
    end
  end

  # ---- 房间动作 -------------------------------------------------------------

  describe "房间动作样本" do
    test "buwei2 move desk 掉落一张纸（幂等）" do
      c = conn(room: "huashan:buwei2")
      c2 = Buwei2.Move.run(c, %{verb: "do_move", trailing: "desk", room_id: "huashan:buwei2"})
      assert vision_texts(c2) |> Enum.join("") =~ "飘落出一张纸"
      assert Room.get_state_by_id("huashan:buwei2", "hs_trigger") == 1

      c3 = Buwei2.Move.run(c2, %{verb: "do_move", trailing: "desk", room_id: "huashan:buwei2"})
      assert vision_texts(c3) |> Enum.join("") =~ "纹丝不动"
    end

    test "jzroad5 use fire 写 marks/钻1，zuan 经 jzroad6 后清除" do
      c = conn(room: "huashan:jzroad5", inventory: [%{item_id: "xiyu:fire"}])
      c2 = Jzroad5.run(c, %{verb: "do_use", trailing: "fire", room_id: "huashan:jzroad5"})
      assert output(c2) =~ "中条山"
      assert Common.truthy?(PlayerMeta.get_temp(current_char(c2).meta, "marks/钻1"))

      c3 = Jzroad5.run(c2, %{verb: "do_zuan", room_id: "huashan:jzroad5"})
      assert current_char(c3).room_id == "huashan:jzroad6"
      refute Common.truthy?(PlayerMeta.get_temp(current_char(c3).meta, "marks/钻1"))
    end

    test "xiaolu2 look_men 与 s look_door 动态 item_desc" do
      assert {:ok, {Kantele.World.ItemDescHandlers.HuashanXiaolu2Men, :run}} =
               ItemDescHandlers.lookup("huashan:xiaolu2", "look_men")

      assert {:ok, {Kantele.World.ItemDescHandlers.HuashanSLookDoor, :run}} =
               ItemDescHandlers.lookup("huashan:s", "look_door")
    end

    test "Init 巡山标记写入 xunshan/<room>" do
      c = conn(room: "huashan:chaopath2", temp: %{"xunshan/start" => 1})
      out = Init.on_enter(c, "huashan:chaopath2")
      assert PlayerMeta.get_temp(current_char(out).meta, "xunshan/chaoyang") == 1
    end
  end

  # ---- helper ---------------------------------------------------------------

  defp conn(opts \\ []) do
    stats =
      Keyword.get(opts, :stats, %Stats{
        str: 20,
        con: 20,
        per: 20,
        dex: 20,
        int: 20,
        skills: %{"literate" => 10},
        combat_exp: 30_000
      })

    vitals =
      Keyword.get(opts, :vitals, %Vitals{qi: 300, max_qi: 300, jing: 100, max_jing: 100, water: 0})

    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals: vitals,
      stats: stats,
      env: %{"gender" => "男性", "age" => 30},
      combat: %Combat{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:huashan_test",
        pid: nil,
        name: "张三",
        room_id: Keyword.get(opts, :room, "huashan:buwei2"),
        meta: meta,
        inventory: Keyword.get(opts, :inventory, [])
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp current_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current_char(%{character: c}), do: c

  defp output(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.flat_map(fn
      {:publish, _chan, %Event{data: %Event.Message{text: text}}, _opts, _err} -> [text]
      {:publish, _chan, %{data: %{data: text}}, _opts, _err} -> [text]
      _ -> []
    end)
  end
end
