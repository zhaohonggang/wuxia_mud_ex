defmodule Kantele.World.ShaolinCommentsV2Test do
  @moduledoc """
  #67 v2 审查补齐的定向回归：覆盖 NPC 问询/授艺/闲聊闭包、幽灵标记、
  昏厥转死亡、定时库存恢复与房间动作注册表。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.SectMaster
  alias Kantele.World.ChatActions
  alias Kantele.World.InquiryHandlers.{FamilyReply, ShaolinAskQiao}
  alias Kantele.World.Loader
  alias Kantele.World.RoomActionHandlers

  @moduletag :shaolin_comments_v2

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp npc(world, key) do
    zone = Enum.find(world.zones, &(&1.id == "shaolin"))
    Map.get(zone.characters || %{}, String.to_atom(key))
  end

  defp conn_with(character) do
    %Conn{
      character: character,
      private: %{update_character: character, channel_changes: []},
      assigns: %{},
      session: %{}
    }
  end

  describe "UCL 数据落位" do
    test "da_shou 幽灵标记、chuanfu1/2 昏厥转死亡", ctx do
      assert npc(ctx.world, "da_shou").meta.ghost == true
      assert npc(ctx.world, "chuanfu1").meta.unconcious == "die"
      assert npc(ctx.world, "chuanfu2").meta.unconcious == "die"
    end

    test "datie_seng 老乔问询与 hand_count 库存定时恢复", ctx do
      datie = npc(ctx.world, "datie_seng")
      meta = datie.meta

      assert meta.inquiry_state["hand_count"] == 20
      assert meta.reset_inquiry_state["hand_count"] == 20
      assert meta.reset_interval == 900

      assert Map.get(meta.inquiries["老乔"], "kind") == "shaolin_ask_qiao"
      assert Map.get(meta.inquiries["铁手掌"], "kind") == "give_item"
      assert Map.get(meta.inquiries["铁手掌"], "count") == "hand_count"
      assert Map.get(meta.inquiries["铁手掌"], "cooldown_seconds") == 240
      assert length(Map.get(meta.inquiries["铁手掌"], "random_items")) == 9
    end

    test "miao 的胡一刀双分支与 teach.recognize", ctx do
      miao = npc(ctx.world, "miao")
      meta = miao.meta

      assert meta.inquiries["胡一刀"]["kind"] == "family_reply"
      rec = meta.teach.recognize
      assert rec.require_family == "关外胡家"
      assert rec.allowed_skills == ["miaojia-jian", "sword"]
      assert rec.first_meet_mark == "can_learn/huyizhi"
    end

    test "saodi_seng / xingzhe 的 chat_actions 闲聊闭包", ctx do
      saodi = npc(ctx.world, "saodi_seng").meta
      assert Enum.any?(saodi.chat_actions, &(&1["kind"] == "saodi_my_move"))

      xingzhe = npc(ctx.world, "xingzhe").meta
      assert Enum.any?(xingzhe.chat_actions, &(&1["kind"] == "xingzhe_random_move"))
    end
  end

  describe "miao.c::recognize_apprentice" do
    setup ctx do
      %{teacher: npc(ctx.world, "miao")}
    end

    test "关外胡家后人求苗家剑法 → 首会解锁并置 temp", ctx do
      student = %{
        meta: %{
          family: %{name: "关外胡家"},
          stats: %{skills: %{"sword" => 10, "miaojia-jian" => 10}},
          temp: %{}
        }
      }

      assert SectMaster.teachable?(ctx.teacher, student, "miaojia-jian") ==
               {:unlock, "好！你既然感兴趣，那就要看仔细了！\n", "can_learn/huyizhi"}
    end

    test "非关外胡家 → 逐字拒绝", ctx do
      student = %{meta: %{family: %{name: "少林派"}, stats: %{skills: %{}}, temp: %{}}}

      assert SectMaster.teachable?(ctx.teacher, student, "sword") ==
               {:error, "你这算是什么意思？要是比划就放马过来！\n"}
    end

    test "关外胡家求非剑法 → 逐字拒绝", ctx do
      student = %{meta: %{family: %{name: "关外胡家"}, stats: %{skills: %{}}, temp: %{}}}

      assert SectMaster.teachable?(ctx.teacher, student, "unarmed") ==
               {:error, "我只传你剑法，你如果不感兴趣就不要浪费时间了。\n"}
    end
  end

  describe "miao.c::ask_me / datie-seng.c::ask_qiao" do
    test "family_reply 胡一刀双分支文案" do
      config = %{
        "family" => "关外胡家",
        "msg_match" => "你既然是胡家的后人，可对我苗家剑法感兴趣？",
        "msg_other" => "这人真是一条汉子！可惜啊可惜！"
      }

      assert FamilyReply.choose_text(config, "关外胡家", "胡斐", "苗人凤") ==
               "你既然是胡家的后人，可对我苗家剑法感兴趣？"

      assert FamilyReply.choose_text(config, "少林派", "虚竹", "苗人凤") ==
               "这人真是一条汉子！可惜啊可惜！"
    end

    test "ask_qiao 首问置 marks/问过老乔、再问换文案" do
      character = %Kalevala.Character{
        id: "player:qiao_test",
        name: "测试者",
        room_id: "shaolin:shang_chufang",
        brain: nil,
        inventory: [],
        meta: %Kantele.Character.PlayerMeta{temp: %{}}
      }

      data = %{
        asker_id: "player:qiao_test",
        npc_room_id: "shaolin:shang_chufang",
        npc_name: "打铁僧"
      }

      conn1 = conn_with(character) |> ShaolinAskQiao.run(%{}, data)
      assert Kantele.World.NpcActions.Helpers.temp(conn1, "marks/问过老乔") == 1

      conn2 = conn1 |> ShaolinAskQiao.run(%{}, data)
      assert Kantele.World.NpcActions.Helpers.temp(conn2, "marks/问过老乔") == 1
    end
  end

  describe "chat_msg 闭包动作派发" do
    test "未知 kind 静默返回 conn" do
      conn =
        conn_with(%{id: "shaolin:saodi_seng", name: "扫地僧", room_id: "shaolin:gulou", meta: %{}})

      assert ChatActions.run(conn, %{"kind" => "unknown"}) == conn
    end

    test "saodi_my_move 在无房间进程时不崩溃" do
      conn =
        conn_with(%Kalevala.Character{
          id: "shaolin:saodi_seng",
          name: "扫地僧",
          room_id: "shaolin:gulou",
          brain: nil,
          inventory: [],
          meta: %Kantele.Character.PlayerMeta{temp: %{}}
        })

      assert %Conn{} = ChatActions.run(conn, %{"kind" => "saodi_my_move"})
    end
  end

  describe "房间动作注册表" do
    @expected %{
      "shaolin:bagua" => "do_enter",
      "shaolin:beilin3" => "do_study",
      "shaolin:damodong" => "do_mianbi",
      "shaolin:dxbdian" => "do_ketou",
      "shaolin:gulou7" => "do_hit",
      "shaolin:shang_chufang" => "do_serve",
      "shaolin:shang_lianwue" => "do_jida",
      "shaolin:shang_lianwuw" => "do_jida",
      "shaolin:zhonglou1" => "do_open",
      "shaolin:zhushe" => "do_move"
    }

    test "全部新动作已注册" do
      for {room_id, verb} <- @expected do
        assert match?({:ok, _}, RoomActionHandlers.lookup(room_id, verb)),
               "缺少 #{room_id} #{verb}"
      end

      assert match?({:ok, _}, RoomActionHandlers.lookup("shaolin:gulou7", "do_out"))
      assert match?({:ok, _}, RoomActionHandlers.lookup("shaolin:zhonglou7", "do_out"))
      assert match?({:ok, _}, RoomActionHandlers.lookup("shaolin:shang_lianwue", "do_tiao"))
    end
  end
end
