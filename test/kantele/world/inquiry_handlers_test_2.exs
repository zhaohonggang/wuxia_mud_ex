defmodule Kantele.World.InquiryHandlers.GiveItemTaohuaCanLearnTest do
  @moduledoc """
  GAP #908 LPC huang.c ask_book1/ask_book2：family == "桃花岛" OR can_learn/huang/count。
  
  验证 `give_item.ex` 的 `can_learn_mark` 配置键：已持有该 mark 的玩家
  不受 `family = "桃花岛"` 门限制，等价于 LPC 的 `||` 关系。
  
  测试 `run/3` 通过 `gate_denial/3` → `family_denial/2` → `family_denied?/2`。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "丐帮", master_id: "gaibang:hong"})
    marks = Keyword.get(opts, :marks, %{})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: %Stats{combat_exp: 2_000_000, shen: 0, skills: %{}},
      family: family,
      marks: marks
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "taohua:huang",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Kalevala.Character.Conn.Text{data: data} -> data
      %Kalevala.Character.Conn.EventText{text: %Kalevala.Character.Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp base_config do
    %{
      "kind" => "give_item",
      "item" => "clone_lib:hetu",
      "match" => "hetu",
      "family" => "桃花岛",
      "family_deny" => "给我滚开！",
      "can_learn_mark" => "can_learn/huang/count",
      "vision_name" => "黄药师"
    }
  end

  defp base_data do
    %{
      asker_id: "player:test",
      npc_id: "taohua:huang",
      npc_name: "黄药师"
    }
  end

  describe "can_learn_mark OR 门控（huang 河图/洛书）" do
    test "非桃花岛门派 + 持有 can_learn/huang/count mark：family 门放行，不返回 family_deny" do
      conn0 = conn(marks: %{"can_learn/huang/count" => 1})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "给我滚开！"
    end

    test "非桃花岛门派 + 未持有 can_learn/huang/count mark：family 门拒绝，返回 family_deny" do
      conn0 = conn(marks: %{})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "给我滚开！"
    end

    test "桃花岛门派 + 未持有 mark：family 门放行，不返回 family_deny" do
      conn0 = conn(family: %{name: "桃花岛", master_id: "taohua:huang"}, marks: %{})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "给我滚开！"
    end

    test "未配置 can_learn_mark 时：非桃花岛门派仍按原逻辑拒绝" do
      conn0 = conn(marks: %{})
      config = Map.delete(base_config(), "can_learn_mark")
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "给我滚开！"
    end
  end
end

defmodule Kantele.World.InquiryHandlers.GiveItemXiakedaoTest do
  @moduledoc """
  `Kantele.World.InquiryHandlers.GiveItem` 的 #800 侠客岛「赏善罚恶令」give_ling 多状态门控，
  镜像 LPC `kungfu/class/xiakedao/zhangsan2.c:78-129`。
  
  覆盖：shen < -100000 翻脸开打（emote+say+kill_ob）/ weiwang < 100000 拒绝 /
  force < 200 / martial-cognize < 200 技能门 / 全部门控通过不拒绝。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: %Stats{
        combat_exp: 2_000_000,
        shen: Keyword.get(opts, :shen, 0),
        weiwang: Keyword.get(opts, :weiwang, 200_000),
        skills: Keyword.get(opts, :skills, %{"force" => 300, "martial-cognize" => 300})
      },
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "xiakedao:xiake dao",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Kalevala.Character.Conn.Text{data: data} -> data
      %Kalevala.Character.Conn.EventText{text: %Kalevala.Character.Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp publishes(conn) do
    Enum.filter(conn.private.channel_changes, fn
      {:publish, "rooms:" <> _, _, _, _} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _channel, event, _options, _fun} -> event.data.text end)
  end

  defp base_config do
    %{
      "kind" => "give_item",
      "item" => "clone_lib:shangfaling",
      "unique" => true,
      "hostile_shen" => -100_000,
      "hostile_emote" => "哼了一声",
      "hostile_say" => "尔等邪魔歪道，我正欲相除，你却反找上门来了！",
      "min_weiwang" => 100_000,
      "min_weiwang_deny" => "阁下非江湖成名人士，还是请回吧！",
      "min_skill_levels" => %{"force" => 200, "martial_cognize" => 200},
      "min_skill_deny" => "阁下内功不济，这腊八粥你还是喝不得！",
      "success" => "拿去吧，记得上侠客岛喝腊八粥！",
      "already" => "阁下也太贪心了吧！"
    }
  end

  defp base_data do
    %{
      asker_id: "player:test",
      npc_id: "xiakedao_zhangsan2",
      npc_name: "张三",
      npc_pid: self(),
      npc_room_id: "xiakedao:xiake dao"
    }
  end

  describe "shen 低于 -100000：翻脸开打（LPC give_ling 首项）" do
    test "shen < -100000：广播 emote 与 say，双方收 combat/start，且不私发文本" do
      conn0 = conn(shen: -200_000)
      config = base_config()
      data = base_data()

      conn2 = GiveItem.run(conn0, config, data)

      # `Conn.publish_message` prepend 到 channel_changes：调用序 emote→say，断言序 say→emote。
      assert publishes(conn2) == [
               "张三说道：尔等邪魔歪道，我正欲相除，你却反找上门来了！\n",
               "张三哼了一声。\n"
             ]

      assert conn2.output == []

      assert_receive %Kalevala.Event{
                       topic: "combat/start",
                       data: %{type: "kill", enemy: %{id: "xiakedao_zhangsan2"}}
                     },
                     200

      assert_receive %Kalevala.Event{
                       topic: "combat/start",
                       data: %{type: "kill", enemy: %{id: "player:test"}}
                     },
                     200
    end

    test "shen = -100000 不触发敌对，后续 weiwang/force 均达标则不拒绝" do
      conn0 = conn(shen: -100_000)
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "邪魔歪道"
      refute output_text(result) =~ "请回吧"
      refute output_text(result) =~ "内功不济"
    end
  end

  describe "weiwang 门控" do
    test "weiwang < 100000：返回 min_weiwang_deny" do
      conn0 = conn(weiwang: 50000)
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "阁下非江湖成名人士，还是请回吧！"
    end

    test "weiwang >= 100000：不拒绝，继续门控" do
      conn0 = conn(weiwang: 100_000)
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "请回吧"
    end
  end

  describe "技能门控" do
    test "force < 200：返回 min_skill_deny" do
      conn0 = conn(skills: %{"force" => 100, "martial-cognize" => 300})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "阁下内功不济，这腊八粥你还是喝不得！"
    end

    test "martial-cognize < 200（force 达标）：返回 min_skill_deny" do
      conn0 = conn(skills: %{"force" => 300, "martial-cognize" => 100})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "阁下内功不济，这腊八粥你还是喝不得！"
    end

    test "force >= 200 且 martial-cognize >= 200：不拒绝" do
      conn0 = conn(skills: %{"force" => 300, "martial-cognize" => 300})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "内功不济"
    end
  end
end

defmodule Kantele.World.InquiryHandlers.GiveItemXingxiuTest do
  @moduledoc """
  `Kantele.World.InquiryHandlers.GiveItem` 的 #814 星宿派 丁春秋 香料：
  NPC 忙/战斗门控、玩家 cooldown_temp 冷却门控。
  
  随机发放数量（amount_base + random(amount_random)）走 `Helpers.give_items/3`，
  需 Items 缓存与 Records 落盘，与既有 give_item 单元测试一致不在此直接覆盖；
  逻辑通过 `give_amount/1` 的分支与 UCL `amount_base`/`amount_random` 保证。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem

  defp conn(opts \\ []) do
    temp = Keyword.get(opts, :temp, %{})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: %Stats{combat_exp: 2_000_000, shen: 0, skills: %{"poison" => 50}},
      family: %{name: "星宿派"},
      temp: temp
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "xingxiu:chadian",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Kalevala.Character.Conn.Text{data: data} -> data
      %Kalevala.Character.Conn.EventText{text: %Kalevala.Character.Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp base_config do
    %{
      "kind" => "give_item",
      "item" => "clone_lib:xiangliao",
      "match" => "xiangliao",
      "unique" => false,
      "family" => "星宿派",
      "family_deny" => "与我星宿派素无渊源，不知此话从何说起。",
      "npc_busy_deny" => "等会儿，没看我这正忙着呢么？",
      "cooldown_temp" => "get_xiangliao",
      "cooldown_seconds" => 180,
      "cooldown_deny" => "刚才不是给了你吗？不会这么快就用完了吧？",
      "amount_base" => 100,
      "amount_random" => 50,
      "npc_start_busy" => 2,
      "min_skill_levels" => %{"poison" => 40},
      "min_skill_deny" => "你的毒技火候太差，还是练练再说吧！",
      "success" => "好吧，这些香料你拿去慢慢用吧。",
      "exhausted" => "你来晚了，现在没什么剩下的香料了，你还是去仓库找找看吧！"
    }
  end

  defp base_data do
    %{
      asker_id: "player:test",
      npc_id: "xingxiu:ding_chunqiu",
      npc_name: "丁春秋",
      npc_pid: self()
    }
  end

  describe "NPC 忙/战斗门控（#814：家族后、技能门前）" do
    test "npc_busy 为 true：返回 npc_busy_deny 文案，不进入后续门控" do
      conn0 = conn()
      config = base_config()
      data = Map.put(base_data(), :npc_busy, true)

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "正忙着"
    end

    test "npc_fighting 为 true：返回 npc_busy_deny 文案" do
      conn0 = conn()
      config = base_config()
      data = Map.put(base_data(), :npc_fighting, true)

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "正忙着"
    end

    test "NPC 未忙亦未战斗：不触发 busy 门控，继续后续门控" do
      conn0 = conn()
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "正忙着"
    end
  end

  describe "玩家 cooldown_temp 冷却门控（#814：技能门后、库存前）" do
    test "temp[get_xiangliao] 在 180 秒窗口内：返回 cooldown_deny 文案" do
      last = System.system_time(:second) - 60
      conn0 = conn(temp: %{"get_xiangliao" => last})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "用完了吧"
    end

    test "temp[get_xiangliao] 超过 180 秒：不触发冷却门控" do
      last = System.system_time(:second) - 200
      conn0 = conn(temp: %{"get_xiangliao" => last})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "用完了吧"
    end

    test "未设置 temp[get_xiangliao]：不触发冷却门控" do
      conn0 = conn(temp: %{})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "用完了吧"
    end
  end
end

defmodule Kantele.World.InquiryHandlersHireHelperTest do
  @moduledoc """
  #801 侠客岛黄衣使者雇助：ask_rent 七门 / 师兄弟列表 / try_to_hire 价目表
  + accept_object 付款分支 + 玩家侧销毁钱币与随从跟随。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kalevala.World.Item
  alias Kantele.Character.BeastState
  alias Kantele.Character.GiveEvent
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.HireHelper
  alias Kantele.World.Items
  alias Kantele.World.XiakedaoRentAccept

  @helper %{
    "id" => "xiakedao_helper_three",
    "name" => "侠客岛弟子丙",
    "npc_level" => 3,
    "combat_exp" => 200_000,
    "family" => "侠客岛"
  }

  setup do
    BeastState.ensure!()
    BeastState.reset()

    Items.put("xiakedao:gold", %Item{
      id: "xiakedao:gold",
      name: "黄金",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{"is_money" => true, "amount" => 250_000}
    })

    :ok
  end

  defp player(opts \\ []) do
    # Stats 结构体没有 dps/wpk 字段；LPC 的 combat/DPS、combat/WPK
    # 在本端口是可选扩展键，测试用裸 map 直接注入。
    stats = %{
      combat_exp: Keyword.get(opts, :combat_exp, 500_000),
      score: Keyword.get(opts, :score, 20_000),
      weiwang: Keyword.get(opts, :weiwang, 2_000),
      dps: Keyword.get(opts, :dps, 0),
      wpk: Keyword.get(opts, :wpk, 0),
      skills: %{}
    }

    temp = Keyword.get(opts, :temp, %{})

    %Conn{
      character: %Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "xiakedao:test",
        meta: %PlayerMeta{vitals: %Vitals{qi: 100}, stats: stats, temp: temp}
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp npc_conn(helpers \\ [@helper]) do
    %Conn{
      character: %Character{
        id: "xiakedao_renter",
        name: "黄衣使者",
        room_id: "xiakedao:test",
        meta: %NonPlayerMeta{
          inquiry_state: %{"rent_helpers" => helpers},
          combat_config: nil,
          combat: nil
        }
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data(opts \\ []) do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "xiakedao_renter",
      npc_name: "黄衣使者",
      npc_pid: self(),
      npc_room_id: "xiakedao:test",
      npc_family: "侠客岛",
      perform_name: Keyword.get(opts, :perform_name, ""),
      helpers: Keyword.get(opts, :helpers, [@helper])
    }
  end

  defp updated(conn) do
    Map.get(conn.private || %{}, :update_character) || conn.character
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: text} -> text
      %Conn.EventText{text: %Conn.Text{data: text}} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp publishes(conn) do
    Enum.filter(conn.private.channel_changes, fn
      {:publish, "rooms:" <> _, _, _, _} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _channel, event, _options, _fun} -> event.data.text end)
  end

  describe "ask_rent 七道门（LPC renter.c:125-151）" do
    test "weiwang < 1000" do
      result = HireHelper.run(player(weiwang: 999), %{}, data())

      assert output_text(result) =~ "你这点名头也能使唤人？算了吧！"
    end

    test "score < 10000" do
      result = HireHelper.run(player(score: 9_999), %{}, data())

      assert output_text(result) =~ "你江湖阅历太浅，还是免了。"
    end

    test "combat_exp < 100000" do
      result = HireHelper.run(player(combat_exp: 99_999), %{}, data())

      assert output_text(result) =~ "你的武功太差，想支使谁呀？"
    end

    test "combat/DPS > 30 与 combat/WPK > 30 分别拒绝" do
      assert output_text(HireHelper.run(player(dps: 31), %{}, data())) =~
               "你这人，伤人太多"

      assert output_text(HireHelper.run(player(wpk: 31), %{}, data())) =~
               "辣手无情，杀人无算"
    end

    test "已有同门随从" do
      conn = player(temp: %{"hire" => [@helper]})
      result = HireHelper.run(conn, %{}, data())

      assert output_text(result) =~ "现在不是有侠客岛弟子丙和你在一起么？"
    end

    test "无可用师兄弟" do
      result = HireHelper.run(player(), %{}, data(helpers: []))

      assert output_text(result) =~ "我的师兄弟都走啦，你还是等两天再来吧。"
    end
  end

  describe "ask_rent 列表（LPC renter.c:153-172）" do
    test "列出全部 helper，按等级排序并带随机收尾" do
      result = HireHelper.run(player(), %{"closing" => "test closing"}, data())

      [text] = publishes(result)
      assert text =~ "{npc}笑了笑，道：“现在我身边的师兄弟有这么几个，你看看吧。”"
      assert text =~ "侠客岛弟子丙(xiakedao_helper_three)"
      assert text =~ "等级：3"
      assert text =~ "test closing"
    end
  end

  describe "try_to_hire（LPC renter.c:267-297）" do
    test "已有同门 → 拒绝文案与 ask_rent 不同" do
      conn = player(temp: %{"hire" => [@helper]})

      result =
        HireHelper.run(conn, %{"mode" => "hire"}, data(perform_name: "xiakedao_helper_three"))

      assert output_text(result) =~ "现在不是正和你在一起么？还不够啊？"
    end

    test "玩家 exp 低于 helper exp 的 2/3 → 拒绝" do
      conn = player(combat_exp: 100_000)

      result =
        HireHelper.run(conn, %{"mode" => "hire"}, data(perform_name: "xiakedao_helper_three"))

      assert output_text(result) =~ "武功也强你太多"
    end

    test "玩家 exp 高于 helper exp 的 2 倍 → 拒绝" do
      conn = player(combat_exp: 400_001)

      result =
        HireHelper.run(conn, %{"mode" => "hire"}, data(perform_name: "xiakedao_helper_three"))

      assert output_text(result) =~ "恐怕帮不上你什么忙吧"
    end

    test "exp 比例通过 → 按 npc_level 3 定价 25 两，写 pending/rent" do
      conn = player(combat_exp: 200_000)

      result =
        HireHelper.run(conn, %{"mode" => "hire"}, data(perform_name: "xiakedao_helper_three"))

      [combined] = publishes(result)
      assert combined =~ "我们侠客岛开销也不小的"
      assert combined =~ "二十五两黄金"

      temp = updated(result).meta.temp
      assert Map.get(temp, "pending/rent/cost") == 25
      assert Map.get(temp, "pending/rent/helper")["id"] == "xiakedao_helper_three"
      assert Map.get(temp, "pending/rent")["cost"] == 25
    end

    test "exp 边界：2/3 与 2 倍都可通过" do
      low =
        HireHelper.run(
          player(combat_exp: 133_334),
          %{"mode" => "hire"},
          data(perform_name: "xiakedao_helper_three")
        )

      high =
        HireHelper.run(
          player(combat_exp: 400_000),
          %{"mode" => "hire"},
          data(perform_name: "xiakedao_helper_three")
        )

      refute output_text(low) =~ "强你太多"
      refute output_text(high) =~ "帮不上你"
    end
  end

  describe "accept_object（LPC renter.c:175-246）" do
    defp money_instance(id \\ "inst-gold") do
      %Item.Instance{id: id, item_id: "xiakedao:gold", created_at: DateTime.utc_now()}
    end

    defp give_data(opts \\ []) do
      %{
        reply_to: self(),
        from_id: "player:test",
        from_name: "测试玩家",
        npc_room_id: "xiakedao:test",
        respect: "大侠",
        pending_rent: Keyword.get(opts, :pending_rent),
        treat_skill: Keyword.get(opts, :treat_skill, false)
      }
    end

    test "无 pending/rent → 说「赞助我们侠客岛么」" do
      result =
        XiakedaoRentAccept.handle(
          npc_conn(),
          npc_conn().character,
          money_instance(),
          give_data(),
          "测试玩家"
        )

      assert publishes(result) |> Enum.join() =~ "你给我钱干什么？赞助我们侠客岛么？"
    end

    test "钱不足且无 treat → 只说不能打折" do
      pending = %{"cost" => 30, "helper" => @helper}

      result =
        XiakedaoRentAccept.handle(
          npc_conn(),
          npc_conn().character,
          money_instance(),
          give_data(pending_rent: pending),
          "测试玩家"
        )

      assert publishes(result) |> Enum.join() =~ "我们这里可不能打折"
      refute_receive %Kalevala.Event{topic: "xiakedao/rent_return"}, 50
    end

    test "钱不足但有 treat 且 n*2 >= cost → 怜悯分支后成交" do
      pending = %{"cost" => 40, "helper" => @helper}

      result =
        XiakedaoRentAccept.handle(
          npc_conn(),
          npc_conn().character,
          money_instance(),
          give_data(pending_rent: pending, treat_skill: true),
          "测试玩家"
        )

      assert publishes(result) |> Enum.join() =~ "可怜可怜我这穷鬼吧"
      assert_receive %Kalevala.Event{topic: "xiakedao/rent_return", data: %{discount: true}}, 200
    end

    test "足额 → 发回执并从可雇列表移除 helper" do
      pending = %{"cost" => 25, "helper" => @helper}
      conn = npc_conn()

      result =
        XiakedaoRentAccept.handle(
          conn,
          conn.character,
          money_instance(),
          give_data(pending_rent: pending),
          "测试玩家"
        )

      assert publishes(result) |> Enum.join() =~ "送钱的上门了"

      assert_receive %Kalevala.Event{
                       topic: "xiakedao/rent_return",
                       data: %{
                         cost: 25,
                         discount: false,
                         helper: %{"id" => "xiakedao_helper_three"}
                       }
                     },
                     200

      assert updated(result).meta.inquiry_state["rent_helpers"] == []
    end
  end

  describe "玩家侧回执" do
    test "销毁钱币、写 hire、清 pending、生成随从并建立 BeastState" do
      instance = %Item.Instance{
        id: "inst-gold",
        item_id: "xiakedao:gold",
        created_at: DateTime.utc_now()
      }

      conn = %{
        player()
        | character: %{player().character | inventory: [instance]}
      }

      conn = %{
        conn
        | private:
            Map.put(conn.private, :xiakedao_spawn_helper, fn helper, room_id ->
              %{
                id: "spawned:#{helper["id"]}",
                name: helper["name"],
                pid: self(),
                room_id: room_id
              }
            end)
      }

      data = %{
        from_id: "player:test",
        from_name: "测试玩家",
        npc_room_id: "xiakedao:test",
        instance_id: "inst-gold",
        helper: @helper,
        cost: 25
      }

      result = GiveEvent.xiakedao_rent_returned(conn, %{data: data})

      player_after = updated(result)
      assert player_after.inventory == []
      assert Enum.map(player_after.meta.temp["hire"], & &1["id"]) == ["xiakedao_helper_three"]
      refute Map.has_key?(player_after.meta.temp, "pending/rent")

      state = BeastState.get("spawned:xiakedao_helper_three")
      assert state.owner_id == "player:test"
      assert state.leader_id == "player:test"
      assert is_integer(state.help_time)

      assert_receive %Kalevala.Event{topic: "follow/set-leader"}, 200
      assert_receive %Kalevala.Event{topic: "follow/register"}, 200
    end
  end
end

defmodule Kantele.World.InquiryHandlers.HostileTest do
  @moduledoc """
  P5-R23：问询触怒 NPC 直接开打（kind = "hostile"），镜像 LPC
  `d/fuzhou/npc/linzhennan.c` `ask_pixie()` 与
  `d/emei/npc/songqingshu.c` `ask_for_zhou()`。
  
  覆盖：kind 注册 / asker 守门 / message 缺省静默 / message_vision 放话 +
  combat/start 双方 / say + emote 链与 `{name}` 占位替换 / 无房间时不广播仍开打。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.InquiryHandlers.Hostile
  alias Kantele.World.Loader

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      vitals: Keyword.get(opts, :vitals, %Vitals{qi: 100})
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: Keyword.get(opts, :room_id, "fuzhou:pingying"),
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  # 林震南场景（LPC message_vision，无 say/emote）
  defp lin_data(overrides \\ %{}) do
    Map.merge(
      %{
        kind: "hostile",
        config: %{
          "message" => "林震南大怒，你竟敢窥视林家辟邪剑谱，看我林家剑法！"
        },
        npc_id: "npc-lin",
        npc_name: "林震南",
        npc_pid: self(),
        npc_room_id: "fuzhou:pingying",
        asker_id: "player:test"
      },
      overrides
    )
  end

  # 宋青书场景（LPC command("heng") + command("say ...")）
  defp song_data(overrides \\ %{}) do
    Map.merge(
      %{
        kind: "hostile",
        config: %{
          "message" => "{name}你是什么东西？敢直呼芷若的名字？",
          "say" => true,
          "emote" => "哼了一声"
        },
        npc_id: "npc-song",
        npc_name: "宋青书",
        npc_pid: self(),
        npc_room_id: "emei:lingjiu",
        asker_id: "player:test"
      },
      overrides
    )
  end

  defp publishes(conn) do
    Enum.filter(conn.private.channel_changes, fn
      {:publish, "rooms:" <> _, _, _, _} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _channel, event, _options, _fun} -> event.data.text end)
  end

  describe "run/3 守门" do
    test "kind 已注册（InquiryHandlers.lookup）" do
      assert InquiryHandlers.lookup("hostile") == Hostile
    end

    test "asker 不匹配 → 静默（无广播、无战斗事件）" do
      conn2 = Hostile.run(conn(), lin_data().config, lin_data(%{asker_id: "player:other"}))

      assert publishes(conn2) == []
      refute_received %Kalevala.Event{topic: "combat/start"}
    end

    test "message 缺省 → 静默" do
      data = lin_data(%{config: %{"say" => true}})
      conn2 = Hostile.run(conn(), data.config, data)

      assert publishes(conn2) == []
      refute_received %Kalevala.Event{topic: "combat/start"}
    end
  end

  describe "林震南（message_vision + kill_ob）" do
    test "房间广播放话原文" do
      data = lin_data()
      conn2 = Hostile.run(conn(), data.config, data)

      assert publishes(conn2) == ["林震南大怒，你竟敢窥视林家辟邪剑谱，看我林家剑法！\n"]
    end

    test "给问者发 combat/start（enemy 为 NPC）" do
      data = lin_data()
      Hostile.run(conn(), data.config, data)

      assert_receive %Kalevala.Event{
                       topic: "combat/start",
                       data: %{type: "kill", enemy: %{id: "npc-lin", name: "林震南"}}
                     },
                     200
    end

    test "给 NPC 发 combat/start（enemy 为问者）" do
      data = lin_data()
      Hostile.run(conn(), data.config, data)

      assert_receive %Kalevala.Event{
                       topic: "combat/start",
                       data: %{type: "kill", enemy: %{id: "player:test"}}
                     },
                     200
    end

    test "不私发任何文本（LPC return -1）" do
      data = lin_data()
      conn2 = Hostile.run(conn(), data.config, data)

      assert conn2.output == []
    end
  end

  describe "宋青书（heng + say + kill_ob）" do
    test "先播 emote、再播 say，say 前缀 NPC 名" do
      data = song_data()
      conn2 = Hostile.run(conn(), data.config, data)

      # `Conn.publish_message` 把新变更 **prepend** 到 channel_changes，
      # 故列表是「后发生的在前」：调用序 emote → say，断言序 say → emote。
      assert publishes(conn2) == [
               "宋青书说道：测试玩家你是什么东西？敢直呼芷若的名字？\n",
               "宋青书哼了一声。\n"
             ]
    end

    test "互相开战" do
      data = song_data()
      Hostile.run(conn(), data.config, data)

      assert_receive %Kalevala.Event{topic: "combat/start", data: %{type: "kill"}}, 200
      assert_receive %Kalevala.Event{topic: "combat/start", data: %{type: "kill"}}, 200
    end

    test "say 缺省 → 裸播 message（仍替换 {name}）" do
      data = song_data(%{config: %{"message" => "{name}哼什么哼？"}})
      conn2 = Hostile.run(conn(), data.config, data)

      assert publishes(conn2) == ["测试玩家哼什么哼？\n"]
    end
  end

  describe "降级" do
    test "npc_room_id 缺失 → 不广播但仍开打" do
      data = lin_data(%{npc_room_id: nil})
      conn2 = Hostile.run(conn(), data.config, data)

      assert publishes(conn2) == []
      assert_receive %Kalevala.Event{topic: "combat/start", data: %{type: "kill"}}, 200
    end
  end

  # #1043：LPC kungfu/class/shaolin/du-yuan.c:70-73,111-118 的 ask_me。
  # 两条 inquiry 都指向同一函数：红字 message_vision + kill_ob + return -1。
  describe "渡元禅师（#1043）" do
    @du_yuan_message "{color foreground=\"red\"}渡元禅师尖叫道：你怎么知道？今日要怪就只能怪你多嘴了！{/color}"

    test "UCL 两条占位已换成 hostile 配置，逐字文案与 HIR 红色标签都在" do
      npc = Enum.find(Kantele.World.TestWorld.load().characters, &(&1.name == "渡元禅师"))
      assert npc, "clone_lib:shaolin_du_yuan 应加载进 world.characters"

      for key <- ["葵花宝典", "辟邪剑法"] do
        config = Map.get(npc.meta.inquiries || %{}, key)

        assert %{"kind" => "hostile", "message" => @du_yuan_message} = config,
               "#{key} 的 inquiry 应走 hostile 并保留 LPC 原文：#{inspect(config)}"
      end
    end

    test "handler 广播红字原文 + 双方开战，且 return -1 无私发" do
      data =
        lin_data(%{
          config: %{"message" => @du_yuan_message},
          npc_id: "shaolin_du_yuan",
          npc_name: "渡元禅师"
        })

      conn2 = Hostile.run(conn(), data.config, data)

      assert publishes(conn2) == [@du_yuan_message <> "\n"]
      assert conn2.output == []
      assert_receive %Kalevala.Event{topic: "combat/start", data: %{type: "kill"}}, 200
      assert_receive %Kalevala.Event{topic: "combat/start", data: %{type: "kill"}}, 200
    end
  end
end

defmodule Kantele.World.InquiryHandlers.JobAskTest do
  @moduledoc """
  A-5-b：`job_ask` 问询处理器（平一指/书童/厨娘）与 11 个 UCL 占位回填的定向测试。
  
  LPC 源：
  - `d/city/npc/ping.c:113-145` ask_job()
  - `d/city/npc/shutong.c:45-83` ask_job()
  - `d/chengdu/npc/chuniang.c:67-105` ask_job()
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.InquiryHandlers.JobAsk
  alias Kantele.World.Loader

  @ping_config %{"kind" => "job_ask", "profile" => "city_ping"}
  @shutong_config %{"kind" => "job_ask", "profile" => "city_shutong"}
  @chuniang_config %{"kind" => "job_ask", "profile" => "chengdu_chuniang"}

  defp conn(opts \\ []) do
    stats = %Stats{
      combat_exp: Keyword.get(opts, :exp, 2000),
      int: Keyword.get(opts, :int, 25),
      skills: Keyword.get(opts, :skills, %{}),
      mapped: Keyword.get(opts, :mapped, %{}),
      tattoo: %{},
      reborn: %{}
    }

    vitals = %Vitals{
      qi: Keyword.get(opts, :qi, 100),
      jing: Keyword.get(opts, :jing, 100)
    }

    meta = %PlayerMeta{
      stats: stats,
      vitals: vitals,
      temp: Keyword.get(opts, :temp, %{}),
      marks: Keyword.get(opts, :marks, %{}),
      env: %{gender: Keyword.get(opts, :gender, "男性")}
    }

    private = %Conn.Private{channel_changes: []}

    private =
      case Keyword.get(opts, :occupants) do
        nil -> private
        occupants -> %{private | room: %{characters: occupants}}
      end

    %Conn{
      character: %Character{
        id: "player:test",
        name: "李四",
        room_id: Keyword.get(opts, :room_id, "chengdu:chufang"),
        meta: meta
      },
      private: private,
      output: []
    }
  end

  defp data(overrides \\ %{}) do
    Map.merge(
      %{
        asker_id: "player:test",
        asker_name: "李四",
        npc_name: "NPC",
        npc_room_id: "chengdu:chufang"
      },
      overrides
    )
  end

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp updated(conn) do
    conn.private.update_character || conn.character
  end

  test "job_ask 已注册；非问询者本人完全沉默" do
    assert InquiryHandlers.lookup("job_ask") == JobAsk

    result = JobAsk.run(conn(), @ping_config, data(%{asker_id: "player:other"}))
    assert out_text(result) == ""
  end

  describe "city_ping profile" do
    test "复用 CityPing 门序：经验不足拒绝" do
      result = JobAsk.run(conn(exp: 1000), @ping_config, data())
      assert out_text(result) =~ "端不起来"
      refute Map.has_key?(updated(result).meta.temp, "job/peiyao")
    end

    test "成功写 job/peiyao temp 并回原文" do
      result = JobAsk.run(conn(exp: 6000, qi: 50), @ping_config, data())
      assert out_text(result) =~ "好，你就帮我配药(peiyao)吧！喏，就这几味。"
      assert updated(result).meta.temp["job/peiyao"] == 1
    end
  end

  describe "city_shutong profile" do
    test "已领活 / 经验上下界 / 气血 / 精神 / 悟性门按 LPC 原序拒绝" do
      cases = [
        {[temp: %{"job/copy" => 1}], "让你抄的书你抄完了？", false},
        {[exp: 1000], "你经验太差", true},
        {[exp: 9000], "大侠你还是别抄书了", true},
        {[exp: 2000, qi: 10], "我看你脸色不行啊", true},
        {[exp: 2000, jing: 5], "我看你精神不行啊", true},
        {[exp: 2000, int: 10, skills: %{"literate" => 10}], "不太聪明", true}
      ]

      for {opts, expected, assert_no_temp} <- cases do
        result = JobAsk.run(conn(opts), @shutong_config, data())
        assert out_text(result) =~ expected

        if assert_no_temp do
          refute Map.has_key?(updated(result).meta.temp, "job/copy")
        end
      end
    end

    test "同房间已有他人在抄书 → 报出占用者姓名" do
      occupants = [
        %{id: "player:other", name: "张三", meta: %{temp: %{"job/copy" => 1}}}
      ]

      result = JobAsk.run(conn(occupants: occupants), @shutong_config, data())
      assert out_text(result) =~ "我这已经有张三在干活了，你等等吧。"
      refute Map.has_key?(updated(result).meta.temp, "job/copy")
    end

    test "成功写 job/copy temp 并回原文" do
      result = JobAsk.run(conn(), @shutong_config, data())
      assert out_text(result) =~ "好，你就帮我抄书(copy)吧！笔墨纸砚在这儿。"
      assert updated(result).meta.temp["job/copy"] == 1
    end
  end

  describe "chengdu_chuniang profile" do
    test "性别 / 经验 / 精神 / 老手 / 烹饪等级 / 映射门按 LPC 原序拒绝" do
      cases = [
        {[gender: "男性", exp: 1000], "你一个大老爷们"},
        {[gender: "女性", exp: 5000], "端得动盘子么"},
        {[gender: "女性", exp: 20_000, jing: 50], "你还是休息会儿吧"},
        {[gender: "女性", exp: 250_000, marks: %{"job_cook" => 2000}], "折杀小的"},
        {[gender: "女性", exp: 20_000, skills: %{"cooking" => 50}], "你的炒菜手艺那么差"},
        {[
           gender: "女性",
           exp: 20_000,
           skills: %{"cooking" => 80},
           mapped: %{"cooking" => "other-cooking"}
         ], "亮出你川菜的活儿"}
      ]

      for {opts, expected} <- cases do
        result = JobAsk.run(conn(opts), @chuniang_config, data())
        assert out_text(result) =~ expected
        refute Map.has_key?(updated(result).meta.temp, "job/cook")
      end
    end

    test "成功写 job/cook temp 并回原文" do
      result =
        JobAsk.run(
          conn(
            gender: "女性",
            exp: 20_000,
            skills: %{"cooking" => 80},
            mapped: %{"cooking" => "chuancai-jiyi"}
          ),
          @chuniang_config,
          data()
        )

      assert out_text(result) =~ "好吧，你就帮我炒菜(cook)吧！菜在这儿，灶台在那边。"
      assert updated(result).meta.temp["job/cook"] == 1
    end
  end

  test "UCL 11 个占位全部替换为 job_ask config，平一指两份块均挂 ask_handler" do
    # city:ping 与 clone_lib:city_ping 是两份数据；loader 以 clone_lib 为准，
    # 故两份 UCL 源都要检查，不能只看加载后的单一副本。
    city_ucl = File.read!("data/world/city.ucl")
    clone_ucl = File.read!("data/world/clone_lib.ucl")

    for ucl <- [city_ucl, clone_ucl] do
      assert ucl =~ ~s(ask_handler = "Kantele.NPC.CityPing")
      assert String.contains?(ucl, ~s(profile = "city_ping"))

      refute String.contains?(
               ucl,
               ~s[{ key = "job" value = " inquire about job (unimplemented)" }]
             )
    end

    world = Kantele.World.TestWorld.load()

    ping = Enum.find(world.characters, &(&1.name == "平一指" and &1.meta.zone_id == "clone_lib"))
    assert ping
    assert Map.get(ping.meta, :ask_handler) == "Kantele.NPC.CityPing"

    for key <- ["job", "工作", "配药"] do
      config = Map.get(ping.meta.inquiries, key)
      assert is_map(config)
      assert (config["kind"] || config[:kind]) == "job_ask"
      assert (config["profile"] || config[:profile]) == "city_ping"
    end

    # city:shutong 在当前世界里没有被房间引用，loader 不会实例化它；
    # 但该原型块仍属 11 个占位之一，必须按 UCL 源检查。
    assert length(Regex.scan(~r/profile = "city_shutong"/, city_ucl)) == 3

    chuniang = Enum.find(world.characters, &(&1.name == "厨娘" and &1.meta.zone_id == "chengdu"))
    assert chuniang

    for key <- ["job", "工作"] do
      config = Map.get(chuniang.meta.inquiries, key)
      assert (config["kind"] || config[:kind]) == "job_ask"
      assert (config["profile"] || config[:profile]) == "chengdu_chuniang"
    end
  end
end

defmodule Kantele.World.InquiryHandlers.JobsJobTest do
  @moduledoc """
  P5-1e：打工类领活问询（kind = "jobs_job"），镜像 LPC
  `shutong.c` / `zhu.c` / `zeng.c` / `jiangong.c` 的 `ask_job()`。
  
  覆盖：asker 守门 / 房间不在注册表 / 已领活追问 / 按 `character.room_id`
  分流写对应 `job/*` temp + 回话文案。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.JobsJob

  # 与 Kantele.World.InquiryHandlers.JobsJob @room_jobs 保持一致
  @room_jobs %{
    "guiyun:shufang" => "job/copy",
    "city:shuyuan" => "job/copy",
    "city:garments" => "job/sew",
    "guanwai:shichang" => "job/move",
    "hangzhou:kuangshan" => "job/mine"
  }

  defp conn(room_id, opts \\ []) do
    meta = %PlayerMeta{
      marks: Keyword.get(opts, :marks, %{}),
      temp: Keyword.get(opts, :temp, %{}),
      vitals: Keyword.get(opts, :vitals, %Vitals{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "玩家",
        room_id: room_id,
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp data(room_id, overrides \\ %{}) do
    Map.merge(
      %{
        kind: "jobs_job",
        config: %{},
        npc_name: "NPC",
        npc_room_id: room_id,
        asker_id: "player:test"
      },
      overrides
    )
  end

  # prompt 渲染条目的 data 不是 iodata（是 prompt 结构体），只取 Conn.Text。
  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp character(conn), do: conn.private.update_character || conn.character

  describe "run/3 守门" do
    test "kind 已注册（InquiryHandlers.lookup）" do
      assert Kantele.World.InquiryHandlers.lookup("jobs_job") == JobsJob
    end

    test "asker 不匹配 → 静默（无输出）" do
      conn2 =
        JobsJob.run(
          conn("guiyun:shufang"),
          %{},
          data("guiyun:shufang", %{asker_id: "player:other"})
        )

      assert out_text(conn2) == ""
    end

    test "data 缺 asker_id → 不改 conn（不崩）" do
      conn2 = JobsJob.run(conn("guiyun:shufang"), %{}, %{kind: "jobs_job"})
      assert out_text(conn2) == ""
    end

    test "房间不在 @room_jobs → 「这里没有可领的工作。」" do
      conn2 = JobsJob.run(conn("wuguan:guofu_dayuan2"), %{}, data("wuguan:guofu_dayuan2"))
      assert out_text(conn2) =~ "这里没有可领的工作。"
    end

    test "已领活（job/* temp 非空）→ 「你不是已经领了工作吗？」" do
      conn2 =
        JobsJob.run(conn("guiyun:shufang", temp: %{"job/copy" => 1}), %{}, data("guiyun:shufang"))

      assert out_text(conn2) =~ "你不是已经领了工作吗？还不快去做。"
      # temp 不被覆盖（仍是原值）
      assert character(conn2).meta.temp["job/copy"] == 1
    end

    test "temp 为 0 → 按未领处理（LPC 0 为假）→ 派新活" do
      conn2 =
        JobsJob.run(conn("guiyun:shufang", temp: %{"job/copy" => 0}), %{}, data("guiyun:shufang"))

      refute out_text(conn2) =~ "你不是已经领了工作吗"
      assert character(conn2).meta.temp["job/copy"] == 1
    end
  end

  describe "按房间分流领活（assign_job）" do
    for {room_id, job_key} <- @room_jobs do
      test "#{room_id} → 写 #{job_key} temp + 回话文案" do
        conn2 = JobsJob.run(conn(unquote(room_id)), %{}, data(unquote(room_id)))
        temp = character(conn2).meta.temp
        text = out_text(conn2)

        assert Map.get(temp, unquote(job_key)) == 1
        # 只写了唯一一个 job/*（不污染其他房间键）
        assert Enum.count(temp, fn {k, v} -> String.starts_with?(k, "job/") and v == 1 end) == 1
        assert text != "" and is_binary(text)
      end
    end

    test "guiyun:shufang 文案：开始抄书" do
      conn2 = JobsJob.run(conn("guiyun:shufang"), %{}, data("guiyun:shufang"))
      assert out_text(conn2) =~ "你先到文房四宝前开始抄书"
    end

    test "guanwai:shichang 文案：搬运石料（job/move）" do
      conn2 = JobsJob.run(conn("guanwai:shichang"), %{}, data("guanwai:shichang"))
      assert character(conn2).meta.temp["job/move"] == 1
      assert out_text(conn2) =~ "去搬运石料"
    end

    test "hangzhou:kuangshan 文案：采矿（job/mine）" do
      conn2 = JobsJob.run(conn("hangzhou:kuangshan"), %{}, data("hangzhou:kuangshan"))
      assert character(conn2).meta.temp["job/mine"] == 1
      assert out_text(conn2) =~ "去采矿"
    end
  end

  describe "已领活追问（不重复派活）" do
    test "job/copy 已领 → 提示已领且 temp 不变" do
      conn2 =
        JobsJob.run(conn("city:shuyuan", temp: %{"job/copy" => 1}), %{}, data("city:shuyuan"))

      assert out_text(conn2) =~ "你不是已经领了工作吗？还不快去做。"
      assert character(conn2).meta.temp["job/copy"] == 1
    end

    test "job/sew 已领（非空串）→ 同样提示已领" do
      conn2 =
        JobsJob.run(conn("city:garments", temp: %{"job/sew" => "缝补"}), %{}, data("city:garments"))

      assert out_text(conn2) =~ "你不是已经领了工作吗？还不快去做。"
      assert character(conn2).meta.temp["job/sew"] == "缝补"
    end
  end
end

defmodule Kantele.World.InquiryHandlersMessageSortTest do
  @moduledoc """
  #803 侠客岛腊八粥：`message_sort` 问询广播（问者「你」版 + 旁观者姓名版）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.MessageSort
  alias Kantele.World.Loader

  @text "这是本岛特有的东西，它主要由一味“断肠独骨腐心草”构成，要开花后效力方著，但这种草每十年才开一次花，所以一般人很难得到的，小兄弟想要就要看你的缘分了！"
  @config %{"kind" => "message_sort", "text" => "$N对$n说：“#{@text}”"}

  defp conn do
    %Conn{
      character: %Character{
        id: "player:test",
        name: "李四",
        room_id: "xiakedao:test",
        meta: %PlayerMeta{vitals: Vitals.new(), stats: Stats.new()}
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data(opts \\ []) do
    %{
      asker_id: Keyword.get(opts, :asker_id, "player:test"),
      asker_name: Keyword.get(opts, :asker_name, "李四"),
      npc_id: "xiakedao_long_hash",
      npc_name: Keyword.get(opts, :npc_name, "龙岛主"),
      npc_room_id: Keyword.get(opts, :npc_room_id, "xiakedao:test")
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: text} -> text
      %Conn.EventText{text: %Conn.Text{data: text}} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp publishes(conn) do
    Enum.filter(conn.private.channel_changes, fn
      {:publish, "rooms:" <> _, _, _, _} -> true
      _ -> false
    end)
  end

  test "问询玩家收到「龙岛主对你说…」私有 vision" do
    result = MessageSort.run(conn(), @config, data())
    assert output_text(result) == "龙岛主对你说：“#{@text}”"
  end

  test "旁观者收到「龙岛主对李四说…」房间广播，且排除问询玩家" do
    result = MessageSort.run(conn(), @config, data())

    assert [{:publish, channel, event, options, _fun}] = publishes(result)
    assert channel == "rooms:xiakedao:test"
    assert event.data.text == "龙岛主对李四说：“#{@text}”"
    assert options[:meta][:exclude_actor] == true
  end

  test "转换器归一化的 {npc}/{name} 占位同样按三视角渲染" do
    config = %{"kind" => "message_sort", "text" => "{npc}对{name}说道：“本岛特有。”"}
    result = MessageSort.run(conn(), config, data())

    assert output_text(result) == "龙岛主对你说道：“本岛特有。”"
    assert [{:publish, _channel, event, _options, _fun}] = publishes(result)
    assert event.data.text == "龙岛主对李四说道：“本岛特有。”"
  end

  test "无 npc_room_id 时只发私有文案，不广播" do
    result = MessageSort.run(conn(), @config, data(npc_room_id: nil))

    assert output_text(result) == "龙岛主对你说：“#{@text}”"
    assert publishes(result) == []
  end

  test "非问询者本人完全沉默" do
    result = MessageSort.run(conn(), @config, data(asker_id: "player:other"))

    assert output_text(result) == ""
    assert publishes(result) == []
  end

  test "未配置 text 时完全沉默" do
    result = MessageSort.run(conn(), %{"kind" => "message_sort"}, data())
    assert output_text(result) == ""
    assert publishes(result) == []
  end

  test "clone_lib 两名岛主的腊八粥均已落 message_sort 配置" do
    world = Kantele.World.TestWorld.load()

    for {block_id, npc_name} <- [{"xiakedao_long", "龙岛主"}, {"xiakedao_mu", "木岛主"}] do
      npc = Enum.find(world.characters, &(&1.name == npc_name))
      assert block_id in npc.meta.aliases
      config = Map.get(npc.meta.inquiries, "腊八粥")
      assert (config["kind"] || config[:kind]) == "message_sort"
      text = config["text"] || config[:text]
      assert String.contains?(text, "$N对$n说")
      assert String.contains?(text, "断肠独骨腐心草")
    end
  end
end

defmodule Kantele.World.InquiryHandlers.NpcReplyTest do
  @moduledoc """
  `Kantele.World.InquiryHandlers.NpcReply` 的 #1045 少林道果服务型问询：
  
  `dao-guo.c#ask_me` 四步逐条对应——门派门、NPC say、`follow <id>` 双向事件、
  `return "我们走罢！\\n"`（含 set_temp("pending/daoguo_repair", 1)）。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.NpcReply

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "少林派", generation: 39})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: %Stats{combat_exp: 2_000_000, shen: 0, skills: %{}},
      family: family,
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        pid: self(),
        room_id: "shaolin:twdian",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp channel_texts(conn) do
    (conn.private.channel_changes || [])
    |> Enum.map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp base_config do
    %{"kind" => "npc_reply"}
  end

  defp base_data(opts \\ []) do
    %{
      asker_id: "player:test",
      npc_id: "shaolin:dao_guo",
      npc_pid: Keyword.get(opts, :npc_pid, self()),
      npc_name: "道果禅师",
      npc_room_id: "shaolin:twdian"
    }
  end

  describe "少林派检查" do
    test "family == 少林派：say + follow 双向事件 + set_temp + 返回「我们走罢！」" do
      conn0 = conn()
      result = NpcReply.run(conn0, base_config(), base_data())

      # LPC command("say ...")：NPC 侧房间广播，不写玩家私有 output
      assert channel_texts(result) =~ "道果禅师说道：木人打坏了是吧？ 好吧，我跟你去看看。"

      # LPC command("follow " + ob->query("id"))：NPC 记 leader，玩家登记 follower
      assert_receive %Event{topic: "follow/set-leader", data: %{leader: leader}}
      assert leader.id == "player:test"
      assert leader.pid == self()

      assert_receive %Event{topic: "follow/register", data: %{follower: follower}}
      assert follower.id == "shaolin:dao_guo"
      assert follower.name == "道果禅师"

      # LPC set_temp("pending/daoguo_repair", 1)
      character = result.private.update_character || result.character
      temp = Map.get(character.meta, :temp) || %{}
      assert Map.get(temp, "pending/daoguo_repair") == 1
      assert Map.get(temp, :pending_daoguo_repair) == true

      # LPC return "我们走罢！\n"
      assert String.starts_with?(output_text(result), "我们走罢！\n")
    end

    test "family != 少林派：敬称 + 拒绝文案，不 say / 不 follow / 不设标记" do
      conn0 = conn(family: %{name: "武当派", generation: 35})
      result = NpcReply.run(conn0, base_config(), base_data())

      assert output_text(result) =~ "与本派素无来往，不知此话从何谈起？"
      refute channel_texts(result) =~ "木人打坏了是吧"
      refute_received %Event{topic: "follow/set-leader"}
      refute_received %Event{topic: "follow/register"}

      character = result.private.update_character || result.character
      temp = Map.get(character.meta, :temp) || %{}
      refute Map.get(temp, "pending/daoguo_repair") == 1
      refute Map.get(temp, :pending_daoguo_repair) == true
    end

    test "无 family：返回拒绝文案" do
      conn0 = conn(family: nil)
      result = NpcReply.run(conn0, base_config(), base_data())

      assert output_text(result) =~ "与本派素无来往"
      refute_received %Event{topic: "follow/set-leader"}
    end

    test "npc_pid 缺失：仍按 LPC 顺序 say + reply，但不发 follow 事件" do
      conn0 = conn()
      result = NpcReply.run(conn0, base_config(), base_data(npc_pid: nil))

      assert channel_texts(result) =~ "木人打坏了是吧？ 好吧，我跟你去看看。"
      assert output_text(result) =~ "我们走罢！"
      refute_received %Event{topic: "follow/set-leader"}
      refute_received %Event{topic: "follow/register"}
    end

    test "UCL 覆盖文案优先（family/npc_say/reply/{nl}）" do
      config = %{
        "kind" => "npc_reply",
        "family" => "少林派",
        "npc_say" => "自定义台词",
        "reply" => "自定义返回{nl}"
      }

      result = NpcReply.run(conn(), config, base_data())

      assert channel_texts(result) =~ "道果禅师说道：自定义台词"
      assert String.starts_with?(output_text(result), "自定义返回\n")
    end
  end
end

defmodule Kantele.World.InquiryHandlersQuestLilianTest do
  @moduledoc """
  #813 QUEST_D->accept_ask("历练"/"历炼"/"锻炼")：丁春秋门派历练流程。
  
  LPC `adm/daemons/questd.c:398-468` 的门序、正/邪/中立三分支、message_sort
  三视角、地图册提示、out_family 标记与 rumor 均需逐条落地。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.InquiryHandlers.QuestLilian
  alias Kantele.World.Loader

  @config %{
    "kind" => "quest_lilian",
    "family" => "星宿派",
    "npc_shen" => 0,
    "npc_shen_type" => -1,
    "min_combat_exp" => 50_000,
    "min_score" => 100,
    "family_deny" => "你是谁？找我有什么事情么？",
    "out_family_deny" => "去吧！{name}，好自为之！",
    "exp_deny" => "{npc}叹了一口气，看了看{name}道：你的武功基础还不太好，还是再好好锻炼吧。",
    "score_deny" => "{npc}摆摆手道：你的江湖阅历太少，现在不可外出独自行走江湖。",
    "good_msg" => "{npc}对{name}欣慰的点了点头，道：看来我们{family}又出了一位人才啊！",
    "bad_msg" => "{npc}对{name}哈哈大笑道：好！好！好！你可以出去走走看看了！",
    "neutral_msg" => "{npc}对{name}叮嘱道：以后你行走江湖常常是孤身一人！",
    "map_msg" => "{npc}翻出一本小册子，对{name}道：今后你行走江湖，许多山川地理都可以记录。",
    "map_got" => "你获得了师傅赠给你的地图册。",
    "map_help" => "请参见帮助(help quest)以获得更详细的信息。",
    "rumor" => "听说{name}已经开始闯荡江湖。"
  }

  defp conn(opts \\ []) do
    stats = %Stats{
      combat_exp: Keyword.get(opts, :combat_exp, 400_000),
      score: Keyword.get(opts, :score, 500),
      shen: -30_000
    }

    env =
      case Keyword.get(opts, :out_family, false) do
        true -> %{out_family: 1}
        _ -> %{}
      end

    %Conn{
      character: %Character{
        id: "player:test",
        name: "李四",
        room_id: "xiyu:riyuedong",
        meta: %PlayerMeta{
          vitals: Vitals.new(),
          stats: stats,
          env: env,
          family: %{name: Keyword.get(opts, :family, "星宿派")}
        }
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data(opts \\ []) do
    %{
      asker_id: Keyword.get(opts, :asker_id, "player:test"),
      asker_name: Keyword.get(opts, :asker_name, "李四"),
      npc_id: "xingxiu_ding_hash",
      npc_name: Keyword.get(opts, :npc_name, "丁春秋"),
      npc_room_id: Keyword.get(opts, :npc_room_id, "xiyu:riyuedong"),
      npc_family: Keyword.get(opts, :npc_family, "星宿派")
    }
  end

  # prompt 渲染的是 Conn.EventText（状态条），这里只收集 handler 自己 render 的正文。
  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: text} -> [text]
      _ -> []
    end)
    |> Enum.join()
  end

  defp publishes(conn) do
    Enum.filter(conn.private.channel_changes, fn
      {:publish, "rooms:" <> _, _, _, _} -> true
      _ -> false
    end)
  end

  defp updated(conn) do
    case conn.private do
      %{update_character: character} when not is_nil(character) -> character
      _ -> conn.character
    end
  end

  test "quest_lilian 已注册，且与张无忌任务 spec 的 quest 是两套机制" do
    assert InquiryHandlers.lookup("quest_lilian") == QuestLilian
    assert InquiryHandlers.lookup("quest") != QuestLilian
  end

  test "非问询者本人完全沉默" do
    result = QuestLilian.run(conn(), @config, data(asker_id: "player:other"))
    assert output_text(result) == ""
    assert publishes(result) == []
  end

  test "门派不符：只回原文拒绝，不设 out_family" do
    result = QuestLilian.run(conn(family: "少林派"), @config, data())
    assert output_text(result) =~ "你是谁？找我有什么事情么？"
    refute updated(result).meta.env[:out_family]
    assert publishes(result) == []
  end

  test "已有 out_family：回玩家名原文，不重复赠册" do
    result = QuestLilian.run(conn(out_family: true), @config, data())
    assert output_text(result) == "去吧！李四，好自为之！"
    assert publishes(result) == []
  end

  test "combat_exp < 50000：NPC 叹气 vision，不设 out_family" do
    result = QuestLilian.run(conn(combat_exp: 49_999), @config, data())
    assert output_text(result) == ""
    assert [{:publish, channel, event, _, _}] = publishes(result)
    assert channel == "rooms:xiyu:riyuedong"
    assert event.data.text =~ "丁春秋"
    assert event.data.text =~ "李四"
    assert event.data.text =~ "你的武功基础还不太好"
    refute updated(result).meta.env[:out_family]
  end

  test "score < 100：NPC 摆手 vision，不设 out_family" do
    result = QuestLilian.run(conn(score: 99), @config, data())
    assert [{:publish, _, event, _, _}] = publishes(result)
    assert event.data.text =~ "你的江湖阅历太少"
    refute updated(result).meta.env[:out_family]
  end

  test "邪派分支：message_sort 三视角 + 地图册提示 + out_family 落库" do
    result = QuestLilian.run(conn(), @config, data())
    text = output_text(result)

    assert text =~ "丁春秋对你哈哈大笑道：好！好！好！你可以出去走走看看了！"
    assert text =~ "丁春秋翻出一本小册子，对你道：今后你行走江湖"
    assert text =~ "你获得了师傅赠给你的地图册。"
    assert text =~ "请参见帮助(help quest)以获得更详细的信息。"

    broadcasts = publishes(result)
    assert length(broadcasts) == 2

    bad = Enum.find(broadcasts, fn {:publish, _, event, _, _} -> event.data.text =~ "哈哈大笑" end)
    map = Enum.find(broadcasts, fn {:publish, _, event, _, _} -> event.data.text =~ "小册子" end)

    assert {:publish, _, bad_event, bad_opts, _} = bad
    assert {:publish, _, map_event, map_opts, _} = map
    assert bad_event.data.text =~ "丁春秋对李四哈哈大笑道"
    assert map_event.data.text =~ "丁春秋翻出一本小册子，对李四道"
    assert bad_opts[:meta][:exclude_actor] == true
    assert map_opts[:meta][:exclude_actor] == true

    assert updated(result).meta.env[:out_family] == 1
  end

  test "正派分支：shen_type=1 走欣慰文案并把门派名嵌入我们{family}" do
    config = Map.put(@config, "npc_shen_type", 1)
    result = QuestLilian.run(conn(), config, data())
    assert output_text(result) =~ "丁春秋对你欣慰的点了点头，道：看来我们星宿派又出了一位人才啊！"
    assert updated(result).meta.env[:out_family] == 1
  end

  test "中立分支：shen/shen_type 均未越界走叮嘱文案" do
    config = @config |> Map.put("npc_shen", 0) |> Map.put("npc_shen_type", 0)
    result = QuestLilian.run(conn(), config, data())
    assert output_text(result) =~ "丁春秋对你叮嘱道：以后你行走江湖常常是孤身一人！"
    assert updated(result).meta.env[:out_family] == 1
  end

  test "shen 原值也能定正邪：shen > 500 / shen < -500 与 shen_type 等价" do
    good = QuestLilian.run(conn(), Map.put(@config, "npc_shen", 501), data())
    bad = QuestLilian.run(conn(), Map.put(@config, "npc_shen", -501), data())

    assert output_text(good) =~ "欣慰的点了点头"
    assert output_text(bad) =~ "哈哈大笑道"
  end

  test "clone_lib 丁春秋三键全部落 quest_lilian 配置，阈值与三分支文案齐全" do
    world = Kantele.World.TestWorld.load()
    npc = Enum.find(world.characters, &(&1.name == "丁春秋"))
    assert npc

    for key <- ["历练", "历炼", "锻炼"] do
      config = Map.get(npc.meta.inquiries, key)
      assert is_map(config), "#{key} 应为配置 map"
      assert (config["kind"] || config[:kind]) == "quest_lilian"
      assert (config["family"] || config[:family]) == "星宿派"
      assert (config["min_combat_exp"] || config[:min_combat_exp]) == 50_000
      assert (config["min_score"] || config[:min_score]) == 100
      assert String.contains?(config["bad_msg"], "自认所谓大侠之辈")
      assert String.contains?(config["map_msg"], "地图册")
    end
  end

  test "clone_lib 莫大三键全部落 quest_lilian 配置，门派为衡山派且为正派分支" do
    world = Kantele.World.TestWorld.load()
    npc = Enum.find(world.characters, &(&1.name == "莫大"))
    assert npc

    for key <- ["历练", "历炼", "锻炼"] do
      config = Map.get(npc.meta.inquiries, key)
      assert is_map(config), "#{key} 应为配置 map"
      assert (config["kind"] || config[:kind]) == "quest_lilian"
      assert (config["family"] || config[:family]) == "衡山派"
      assert (config["npc_shen_type"] || config[:npc_shen_type]) == 1
      assert (config["min_combat_exp"] || config[:min_combat_exp]) == 50_000
      assert (config["min_score"] || config[:min_score]) == 100
      assert String.contains?(config["good_msg"], "欣慰")
      assert String.contains?(config["map_got"], "地图册")
    end
  end

  test "A-5-a 六个剩余 QUEST_D NPC 全部落 quest_lilian 配置" do
    world = Kantele.World.TestWorld.load()

    npcs = [
      {"岳不群", "华山派", 1},
      {"岳夫人", "华山派", 1},
      {"裘千尺", "绝情谷", 1},
      {"公孙止", "绝情谷", 0},
      {"左冷禅", "嵩山派", -1},
      {"裘千仞", "铁掌帮", -1}
    ]

    for {name, family, shen_type} <- npcs do
      npc = Enum.find(world.characters, &(&1.name == name))
      assert npc, "#{name} 应随世界加载"

      for key <- ["历练", "历炼", "锻炼"] do
        config = Map.get(npc.meta.inquiries, key)

        assert is_map(config), "#{name}/#{key} 须为已实现的 inquiry config map"
        assert (config["kind"] || config[:kind]) == "quest_lilian"
        assert (config["family"] || config[:family]) == family
        assert (config["npc_shen"] || config[:npc_shen]) == 0
        assert (config["npc_shen_type"] || config[:npc_shen_type]) == shen_type
        assert (config["min_combat_exp"] || config[:min_combat_exp]) == 50_000
        assert (config["min_score"] || config[:min_score]) == 100
        assert String.contains?(config["family_deny"], "你是谁")
        assert String.contains?(config["out_family_deny"], "好自为之")
        assert String.contains?(config["exp_deny"], "武功基础还不太好")
        assert String.contains?(config["score_deny"], "江湖阅历太少")
        assert String.contains?(config["good_msg"], "欣慰的点了点头")
        assert String.contains?(config["bad_msg"], "哈哈大笑道")
        assert String.contains?(config["neutral_msg"], "叮嘱道")
        assert String.contains?(config["map_msg"], "地图册")
        assert config["map_got"] == "你获得了师傅赠给你的地图册。"
        assert config["map_help"] == "请参见帮助(help quest)以获得更详细的信息。"
        assert config["rumor"] == "听说{name}已经开始闯荡江湖。"
      end
    end
  end

  test "#1003 clone_lib 李莫愁三键落 quest_lilian，走 shen_type=-1 邪派大笑分支" do
    world = Kantele.World.TestWorld.load()
    npc = Enum.find(world.characters, &(&1.name == "李莫愁"))
    assert npc

    for key <- ["历练", "历炼", "锻炼"] do
      config = Map.get(npc.meta.inquiries, key)

      assert is_map(config), "李莫愁/#{key} 须为已实现的 inquiry config map"
      assert (config["kind"] || config[:kind]) == "quest_lilian"
      assert (config["family"] || config[:family]) == "古墓派"
      assert (config["npc_shen"] || config[:npc_shen]) == 0
      assert (config["npc_shen_type"] || config[:npc_shen_type]) == -1
      assert (config["min_combat_exp"] || config[:min_combat_exp]) == 50_000
      assert (config["min_score"] || config[:min_score]) == 100
      assert String.contains?(config["bad_msg"], "哈哈大笑道")
      assert String.contains?(config["map_msg"], "地图册")
    end

    config = Map.get(npc.meta.inquiries, "历练")

    result =
      QuestLilian.run(
        conn(family: "古墓派"),
        config,
        data(npc_name: "李莫愁", npc_family: "古墓派")
      )

    assert output_text(result) =~ "哈哈大笑道"
    assert updated(result).meta.env[:out_family] == 1
  end

  test "#1003 clone_lib 林朝英三键落 quest_lilian，走 shen_type=1 正派欣慰分支" do
    world = Kantele.World.TestWorld.load()
    npc = Enum.find(world.characters, &(&1.name == "林朝英"))
    assert npc

    for key <- ["历练", "历炼", "锻炼"] do
      config = Map.get(npc.meta.inquiries, key)

      assert is_map(config), "林朝英/#{key} 须为已实现的 inquiry config map"
      assert (config["kind"] || config[:kind]) == "quest_lilian"
      assert (config["family"] || config[:family]) == "古墓派"
      assert (config["npc_shen_type"] || config[:npc_shen_type]) == 1
      assert (config["min_combat_exp"] || config[:min_combat_exp]) == 50_000
      assert (config["min_score"] || config[:min_score]) == 100
      assert String.contains?(config["good_msg"], "欣慰的点了点头")
      assert String.contains?(config["map_msg"], "地图册")
    end

    config = Map.get(npc.meta.inquiries, "历练")

    result =
      QuestLilian.run(
        conn(family: "古墓派"),
        config,
        data(npc_name: "林朝英", npc_family: "古墓派")
      )

    assert output_text(result) =~ "欣慰的点了点头"
    assert updated(result).meta.env[:out_family] == 1
  end
end

defmodule Kantele.World.InquiryHandlers.QuestTest do
  @moduledoc """
  明教 #948/#955：张无忌 "历练"/"历炼"/"锻炼" → kind="quest" 问询 handler。
  LPC 依据：`kungfu/class/mingjiao/zhangwuji.c:158-162`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.{InquiryHandlers, Loader}
  alias Kantele.World.InquiryHandlers.Quest

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    :ok
  end

  defp conn(overrides \\ []) do
    meta = %PlayerMeta{
      stats: Keyword.get(overrides, :stats, %Stats{shen: -10000}),
      vitals: %Vitals{qi: 100, max_qi: 100},
      env: %{},
      family: %{name: "明教", master_id: "mingjiao_zhangwuji"},
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "mingjiao:dadian",
        inventory: Keyword.get(overrides, :inventory, []),
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp cfg(overrides \\ %{}) do
    %{
      "kind" => "quest",
      "file" => "mingjiao_lilian",
      "master_name" => "张无忌",
      "master_id" => "mingjiao_zhangwuji",
      "place" => "明教大殿"
    }
    |> Map.merge(overrides)
  end

  defp data(overrides) do
    %{
      kind: "quest",
      config: cfg(),
      npc_id: "mingjiao_zhangwuji",
      npc_name: "张无忌",
      npc_room_id: "mingjiao:dadian",
      asker_id: "player:test",
      asker_name: "测试玩家",
      owner: nil
    }
    |> Map.merge(Map.new(overrides))
  end

  defp run(c, overrides \\ []), do: Quest.run(c, cfg(), data(overrides))

  defp out_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} when is_binary(data) -> data
      %Conn.EventText{text: %Conn.Text{data: iodata}} -> IO.iodata_to_binary(iodata)
      _ -> ""
    end)
    |> Enum.join()
  end

  defp character(conn), do: conn.private.update_character || conn.character

  describe "UCL 数据落地" do
    test "张无忌 历练/历炼/锻炼 指向 kind=quest 且携带 file", %{world: world} do
      zhangwuji = Enum.find(world.characters, &(&1.name == "张无忌"))

      assert zhangwuji.meta.inquiries["历练"]["kind"] == "quest"
      assert zhangwuji.meta.inquiries["历练"]["file"] == "mingjiao_lilian"

      assert zhangwuji.meta.inquiries["历炼"]["kind"] == "quest"
      assert zhangwuji.meta.inquiries["历炼"]["file"] == "mingjiao_lilian"

      assert zhangwuji.meta.inquiries["锻炼"]["kind"] == "quest"
      assert zhangwuji.meta.inquiries["锻炼"]["file"] == "mingjiao_lilian"
    end

    test "quest kind 已注册" do
      assert InquiryHandlers.lookup("quest") == Kantele.World.InquiryHandlers.Quest
    end
  end

  describe "任务接取" do
    test "首次接取 → 登记到 meta.quests.todo 并渲染接受文案" do
      conn2 = run(conn())

      assert out_text(conn2) =~ "张无忌道：「好，这mingjiao_lilian之事便托付给你了，务必小心。」"

      quests = PlayerMeta.quests(character(conn2).meta)
      assert Map.has_key?(quests.todo, "mingjiao_lilian")
      assert quests.todo["mingjiao_lilian"].meta.master_name == "张无忌"
      assert quests.todo["mingjiao_lilian"].meta.place == "明教大殿"
    end

    test "重复接取（同一任务在办中）→ :duplicate 文案" do
      # 预先把任务塞进 todo，模拟已在办
      c0 = conn()
      state0 = PlayerMeta.quests(c0.character.meta)
      state1 = Kantele.Quest.set_todo(state0, %{file: "mingjiao_lilian", kill: [], item: []})
      {:ok, state1} = state1
      meta1 = PlayerMeta.put_quests(c0.character.meta, state1)

      c1 = %Conn{
        c0
        | character: %{c0.character | meta: meta1}
      }

      conn2 = run(c1)
      assert out_text(conn2) =~ "这差事你已在办，何必再问？"
    end

    test "无效 spec（缺 file）→ :invalid 文案" do
      c = conn()
      conn2 = Quest.run(c, %{"kind" => "quest"}, data(%{}))
      assert out_text(conn2) =~ "这差事不似真的，恕老夫不相托付。"
    end
  end

  describe "边界" do
    test "非提问者的回执 → conn 不变" do
      c = conn()
      assert c == Quest.run(c, cfg(), data(asker_id: "player:other"))
    end

    test "非 map data → 返回 conn 不变" do
      c = conn()
      assert c == Quest.run(c, cfg(), "not a map")
    end

    test "非 map config → 返回 conn 不变" do
      c = conn()
      assert c == Quest.run(c, "not a map", data(%{}))
    end
  end
end

defmodule Kantele.World.InquiryHandlers.SmithJobTest do
  @moduledoc """
  P5-9：铁匠派活问询（kind = "smith_job"），镜像 LPC
  `/inherit/char/smith.c` `ask_me()`。
  
  覆盖：asker 守门 / 打工次数上限 / 气血不足 / 三个进行中活计的追问 /
  random(3) 派活写 temp。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.SmithJob

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      marks: Keyword.get(opts, :marks, %{}),
      temp: Keyword.get(opts, :temp, %{}),
      vitals: Keyword.get(opts, :vitals, %Vitals{qi: 100})
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "玩家",
        room_id: "xiangyang:tiejiangpu",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp data(overrides \\ %{}) do
    Map.merge(
      %{
        kind: "smith_job",
        config: %{},
        npc_name: "铁匠",
        npc_room_id: "xiangyang:tiejiangpu",
        asker_id: "player:test"
      },
      overrides
    )
  end

  # prompt 渲染条目的 data 不是 iodata（是 prompt 结构体），只取 Conn.Text
  # （counter_perform 测试同款helper）。
  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp character(conn), do: conn.private.update_character || conn.character

  describe "run/3 守门" do
    test "kind 已注册（InquiryHandlers.lookup）" do
      assert Kantele.World.InquiryHandlers.lookup("smith_job") == SmithJob
    end

    test "asker 不匹配 → 静默（无输出）" do
      conn2 = SmithJob.run(conn(), %{}, data(%{asker_id: "player:other"}))

      assert out_text(conn2) == ""
    end

    test "mark/job_smith > 10000 → 「不会真想做一辈子」" do
      conn2 = SmithJob.run(conn(marks: %{"mark/job_smith" => 10_001}), %{}, data())

      assert out_text(conn2) =~ "您老不会真想做一辈子的铁匠吧？"
    end

    test "mark/job_smith == 10000 → 不触发（LPC 为严格大于）" do
      conn2 = SmithJob.run(conn(marks: %{"mark/job_smith" => 10_000}), %{}, data())

      refute out_text(conn2) =~ "不会真想做一辈子"
    end

    test "qi < 50 → 「还是歇会儿吧」" do
      conn2 = SmithJob.run(conn(vitals: %Vitals{qi: 49}), %{}, data())

      assert out_text(conn2) =~ "你还是歇会儿吧！要是出了人命我可承担不起。"
    end
  end

  describe "进行中活计的追问（不重复派活）" do
    test "smith/gu → 「你怎么还磨蹭？」" do
      conn2 = SmithJob.run(conn(temp: %{"smith/gu" => 1}), %{}, data())

      assert out_text(conn2) =~ "让你去鼓(gu)一会儿风箱，你怎么还磨蹭？"
      assert character(conn2).meta.temp["smith/gu"] == 1
    end

    test "smith/dapi → 「你打了没有？」" do
      conn2 = SmithJob.run(conn(temp: %{"smith/dapi" => 1}), %{}, data())

      assert out_text(conn2) =~ "叫你打的坯(dapi)你打了没有？"
    end

    test "smith/cuihuo → 「快给我淬火去！」" do
      conn2 = SmithJob.run(conn(temp: %{"smith/cuihuo" => 1}), %{}, data())

      assert out_text(conn2) =~ "干活怎么尽偷懒？快给我淬火(cuihuo)去！"
    end

    test "temp 为 0 → 按未领处理（LPC 0 为假）→ 派新活" do
      conn2 = SmithJob.run(conn(temp: %{"smith/gu" => 0}), %{}, data())

      refute out_text(conn2) =~ "怎么还磨蹭"
      assert assigned_one_job?(character(conn2).meta.temp)
    end
  end

  describe "random(3) 派活" do
    test "恰好写一个 smith/* temp，文案与派活对应" do
      conn2 = SmithJob.run(conn(), %{}, data())
      temp = character(conn2).meta.temp
      text = out_text(conn2)

      assert assigned_one_job?(temp)

      cond do
        temp["smith/gu"] == 1 -> assert text =~ "好！你帮我鼓(gu)一会儿风箱。"
        temp["smith/dapi"] == 1 -> assert text =~ "这样吧，你帮我打(dapi)一下坯吧！"
        temp["smith/cuihuo"] == 1 -> assert text =~ "去帮我把这些刚出炉的淬(cuihuo)一下火。"
      end
    end

    test "data 缺 asker_id → 不改 conn（不崩）" do
      conn2 = SmithJob.run(conn(), %{}, %{kind: "smith_job"})

      assert out_text(conn2) == ""
    end
  end

  # LPC 真值语义：0/false/nil/"" 均为假（query_temp 未设置返回 0）。
  # 注意 Elixir 里 0 是 truthy，必须显式排除——旧值 smith/gu=0 会在派新活后
  # 残留（LPC set_temp 也只写新键，行为一致）。
  defp assigned_one_job?(temp) do
    Enum.count(["smith/gu", "smith/dapi", "smith/cuihuo"], fn key ->
      case Map.get(temp, key) do
        nil -> false
        false -> false
        0 -> false
        "" -> false
        _ -> true
      end
    end) == 1
  end
end
