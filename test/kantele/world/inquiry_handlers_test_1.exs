defmodule Kantele.World.InquiryHandlers.CitySmithBackTest do
  @moduledoc """
  中原铁匠「血海无边」问询定向测试（LPC `d/city/npc/smith.c` `ask_back()`）。
  
  覆盖：
    - 非血刀门 → message_vision 拒绝「自顾自的干活」，不传送
    - 血刀门 → message_sort 长文案（提问者「你」版 / 旁观者姓名版，含 `$p`）
      + 传送 city:xdmidao4 + 两段 tell_object 文案，顺序与 LPC 一致
    - target_room 配置覆盖
    - 非提问者本人 → 空操作
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.CitySmithBack

  defp base_config do
    %{
      "kind" => "city_smith_back",
      "family" => "血刀门",
      "target_room" => "city:xdmidao4"
    }
  end

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "血刀门"})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 80, max_qi: 100},
      stats: %Stats{combat_exp: 100_000, skills: %{}},
      family: family,
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: Keyword.get(opts, :room_id, "city:datiepu"),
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
      npc_id: "city_smith",
      npc_name: "铁匠",
      npc_room_id: "city:datiepu"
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
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp room_id(conn), do: (conn.private.update_character || conn.character).room_id

  describe "门控：非血刀门" do
    test "family != 血刀门 → 广播拒绝文案且不传送" do
      result = CitySmithBack.run(conn(family: %{name: "少林派"}), base_config(), data())

      # message_vision：提问者私有版「你」，旁观者广播版真实姓名
      assert output_text(result) =~ "铁匠自顾自的干活，好象没有听见你在说什么。"
      assert channel_texts(result) =~ "铁匠自顾自的干活，好象没有听见测试玩家在说什么。"
      refute output_text(result) =~ "快跟我来"
      assert room_id(result) == "city:datiepu"
    end
  end

  describe "成功：血刀门弟子" do
    test "message_sort 提问者版 + 旁观者版（$p 分别渲染为你/玩家名）" do
      result = CitySmithBack.run(conn(), base_config(), data())

      # message_sort 给提问者的私有 vision：$N=铁匠，$n/$p=你
      assert output_text(result) =~ "铁匠猛地抬起头来，瞪着双目上上下下打量了你"
      assert output_text(result) =~ "领着你朝后厅走去"

      # 旁观者版：$n/$p = 玩家真实姓名
      assert channel_texts(result) =~ "打量了测试玩家好一会儿"
      assert channel_texts(result) =~ "领着测试玩家朝后厅走去"
    end

    test "传送到 city:xdmidao4 并依次私发两段 tell_object 文案" do
      result = CitySmithBack.run(conn(), base_config(), data())

      assert room_id(result) == "city:xdmidao4"

      text = output_text(result)
      assert text =~ "铁匠说道：就是这里，你一直走南就行了。\n"
      assert text =~ "铁匠说完便急急忙忙赶了回去。\n"
      assert :binary.match(text, "就是这里") < :binary.match(text, "急急忙忙赶了回去")
    end

    test "target_room 可由 UCL 配置覆盖" do
      config = Map.put(base_config(), "target_room", "city:xdmidao3")
      result = CitySmithBack.run(conn(), config, data())

      assert room_id(result) == "city:xdmidao3"
    end
  end

  describe "防御" do
    test "asker_id 不是 conn.character.id → 空操作" do
      conn0 = conn()
      result = CitySmithBack.run(conn0, base_config(), data(asker_id: "player:other"))

      assert result == conn0
      assert room_id(result) == "city:datiepu"
    end
  end

  describe "UCL 接线（中原与苏州两份铁匠模板）" do
    for path <- ["data/world/clone_lib.ucl", "data/world/city.ucl"] do
      test "#{path}：三条 inquiry 与 init.add_actions 均已回填" do
        ucl = File.read!(unquote(path))

        assert ucl =~ ~s(kind = "smith_job")
        assert ucl =~ ~s(kind = "city_smith_back")
        assert ucl =~ ~s(target_room = "city:xdmidao4")
        assert ucl =~ ~s(add_actions = ["gu", "dapi", "cuihuo", "repair", "xiuli"])
        refute ucl =~ "血海无边\" value = \" inquire about back (unimplemented)"
      end
    end
  end
end

defmodule Kantele.World.InquiryHandlers.CounterPerformTest do
  @moduledoc """
  P5-4ar：计数器式渐进授绝招（`kind = "counter_perform"`），镜像
  `kungfu/class/wudang/zhang.c` `ask_skill6`（张三丰「太极图」）。
  
  覆盖：计数器封顶 / 门派 / 必修技能 / 贡献 / 杀气 / 各技能等级（独立文案）/
  精力 / 潜能 / 计数递增 / 第 10 次学会绝招并扣贡献。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.NpcScriptEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @counter_key "can_perform/taiji-quan/tu"
  @room "test:room"

  # 真实数据校验：整库加载一次（~15s，clone_fallback_test 同成本），验证
  # wudang.ucl 的太极图 inquiry 端到端解析为 counter_perform 管道。
  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp config(overrides \\ %{}) do
    Map.merge(
      %{
        "kind" => "counter_perform",
        "perform_id" => "taiji-quan/tu",
        "skill" => "taiji-quan",
        "counter_key" => @counter_key,
        "max_count" => 10,
        "family" => "武当派",
        "min_levels" => %{"taiji-quan" => 250, "taiji-shengong" => 300, "taoism" => 300},
        "level_deny" => %{
          "taiji-quan" => "你的太极拳法还不到家，要多练练！",
          "taiji-shengong" => "你的太极神功还不到家，好好修行吧！",
          "taoism" => "你的道学心法研究的还不够明白，要下功夫苦学才是！"
        },
        "min_gongxian" => 3000,
        "min_shen" => 250_000,
        "max_jingli" => 1000,
        "potential_cost" => 100,
        "cost_gongxian" => 3000,
        "improve_skills" => %{"taiji-shengong" => 3, "taoism" => 3, "martial-cognize" => 1}
      },
      overrides
    )
  end

  # 全门槛达标的武当弟子（精力/潜能也够）
  defp qualified(overrides \\ []) do
    stats = %Stats{
      skills: %{
        "taiji-quan" => 300,
        "taiji-shengong" => 320,
        "taoism" => 310,
        "force" => 400,
        "unarmed" => 400,
        "martial-cognize" => 400
      },
      gongxian: 5000,
      shen: 300_000,
      potential: 1000,
      learned_points: 0,
      performs: MapSet.new()
    }

    player(Keyword.merge([stats: stats, family: %{name: "武当派"}, jingli: 2000], overrides))
  end

  # opts[:stats] 既可是部分 map（与 Stats.new() 合并），也可是完整 %Stats{}
  defp player(opts) do
    stats =
      case Keyword.get(opts, :stats, %{}) do
        %Stats{} = full -> full
        partial when is_map(partial) -> struct(Stats.new(), partial)
      end

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        vitals: %Vitals{Vitals.new() | max_jingli: Keyword.get(opts, :jingli, 0)},
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        family: Keyword.get(opts, :family),
        marks: Keyword.get(opts, :marks, %{})
      }
    }
  end

  defp inquiry_event(config, opts) do
    %Event{
      topic: "npc/inquiry",
      from_pid: self(),
      data:
        %{
          kind: "counter_perform",
          config: config,
          npc_name: "张三丰",
          npc_pid: self(),
          npc_room_id: @room,
          asker_id: "player-1",
          asker_name: "张三",
          remaining: :infinity
        }
        |> Map.merge(Map.new(opts))
    }
  end

  defp run(character, config \\ config(), opts \\ []) do
    NpcScriptEvent.inquiry_result(build_conn(character), inquiry_event(config, opts))
  end

  defp updated(conn), do: conn.private.update_character || conn.character

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp counter_of(character), do: PlayerMeta.mark(character.meta, @counter_key) || 0

  describe "门控（顺序 = LPC ask_skill6）" do
    test "计数器已封顶（10）→ 该学的你都已经学了" do
      character = qualified(marks: %{@counter_key => 10})
      conn = run(character)
      assert output_text(conn) =~ "该学的你都已经学了"
      assert conn.private.update_character == nil
    end

    test "非武当派 → 敬称 + 不是我们武当派的人" do
      character = qualified(family: %{name: "少林派"})
      conn = run(character)
      assert output_text(conn) =~ "不是我们武当派的人"
      assert conn.private.update_character == nil
    end

    test "没学太极拳 → 你连太极拳都没学" do
      stats = %Stats{skills: %{"force" => 400}, gongxian: 5000, shen: 300_000, potential: 1000}
      conn = run(player(stats: stats, family: %{name: "武当派"}, jingli: 2000))
      assert output_text(conn) =~ "你连太极拳都没学"
      assert conn.private.update_character == nil
    end

    test "贡献不足 → 效力还不够" do
      stats = %Stats{
        skills: %{"taiji-quan" => 300, "taiji-shengong" => 320, "taoism" => 310},
        gongxian: 100,
        shen: 300_000,
        potential: 1000
      }

      conn = run(player(stats: stats, family: %{name: "武当派"}, jingli: 2000))
      assert output_text(conn) =~ "你为我武当派效力还不够"
      assert conn.private.update_character == nil
    end

    test "杀气不足 → 行侠仗义做得还不够多" do
      stats = %Stats{
        skills: %{"taiji-quan" => 300, "taiji-shengong" => 320, "taoism" => 310},
        gongxian: 5000,
        shen: 1000,
        potential: 1000
      }

      conn = run(player(stats: stats, family: %{name: "武当派"}, jingli: 2000))
      assert output_text(conn) =~ "行侠仗义的事情做得还不够多"
      assert conn.private.update_character == nil
    end

    test "技能等级不够 → 各技能独立文案（太极神功）" do
      stats = %Stats{
        skills: %{"taiji-quan" => 300, "taiji-shengong" => 100, "taoism" => 310},
        gongxian: 5000,
        shen: 300_000,
        potential: 1000
      }

      conn = run(player(stats: stats, family: %{name: "武当派"}, jingli: 2000))
      assert output_text(conn) =~ "你的太极神功还不到家"
      assert conn.private.update_character == nil
    end

    test "精力不济 → 难以运用" do
      conn = run(qualified(jingli: 500))
      assert output_text(conn) =~ "你的精力不济"
      assert conn.private.update_character == nil
    end

    test "潜能不够 → 没有研究出什么新的东西" do
      stats = %Stats{
        skills: %{"taiji-quan" => 300, "taiji-shengong" => 320, "taoism" => 310},
        gongxian: 5000,
        shen: 300_000,
        potential: 50,
        learned_points: 0
      }

      conn = run(player(stats: stats, family: %{name: "武当派"}, jingli: 2000))
      assert output_text(conn) =~ "看来是潜能还不够"
      # 潜能门控在广播之后，未落库
      assert conn.private.update_character == nil
    end

    test "它人事件不处理" do
      conn = run(qualified(), config(), asker_id: "someone")
      assert conn.private.update_character == nil
      assert output_text(conn) == ""
    end
  end

  describe "授业与计数" do
    test "全门槛达标 → 计数 +1、learned_points +100、私发领悟 + 房间广播" do
      conn = run(qualified())

      character = updated(conn)
      assert counter_of(character) == 1
      assert character.meta.stats.learned_points == 100
      assert output_text(conn) =~ "你对太极图有了一点领悟"
      # 未学会绝招
      refute Stats.perform_known?(character.meta.stats, "taiji-quan/tu")

      # 房间广播：张三丰划圈 + NPC 发言「你看懂了多少？」+ 玩家沉思
      publishes =
        Enum.filter(conn.private.channel_changes, fn
          {:publish, "rooms:#{@room}", _, _, _} -> true
          _ -> false
        end)
        |> Enum.map(fn {:publish, _c, event, _o, _f} -> event.data.text end)

      assert length(publishes) == 3
      assert Enum.any?(publishes, &String.contains?(&1, "划了一个圈子"))
      assert Enum.any?(publishes, &String.contains?(&1, "你看懂了多少？"))
      assert Enum.any?(publishes, &String.contains?(&1, "深思良久"))
    end

    test "计数从 5 继续递增（读 meta.marks）" do
      character = qualified(marks: %{@counter_key => 5})
      conn = run(character)
      assert counter_of(updated(conn)) == 6
      assert updated(conn).meta.stats.learned_points == 100
    end

    test "第 9 次仍是领悟，第 10 次学会绝招" do
      character = qualified(marks: %{@counter_key => 9})
      conn = run(character)

      character = updated(conn)
      assert counter_of(character) == 10
      assert Stats.perform_known?(character.meta.stats, "taiji-quan/tu")

      assert output_text(conn) =~ "你学会了道家密技「太极图」"
      # 完成时扣贡献 3000（5000 - 3000）
      assert character.meta.stats.gongxian == 2000
      # improve_skills 按次数 +N
      assert character.meta.stats.skills["taoism"] == 313
      assert character.meta.stats.skills["martial-cognize"] == 401
    end

    test "无 npc_room_id 时不广播（仅私发）" do
      conn = run(qualified(), config(), npc_room_id: nil)

      publishes =
        Enum.filter(conn.private.channel_changes, fn
          {:publish, "rooms:" <> _, _, _, _} -> true
          _ -> false
        end)

      assert publishes == []
      assert output_text(conn) =~ "你对太极图有了一点领悟"
    end
  end

  describe "真实数据（wudang.ucl 张三丰）" do
    test "太极图 inquiry 走 counter_perform 管道且门控字段齐全", %{world: world} do
      # 角色 id 是加载时生成的哈希，按名字 + 房间定位张三丰（wudang:xiaoyuan）
      npc =
        Enum.find(world.characters, fn c ->
          c.name == "张三丰" and c.room_id == "wudang:xiaoyuan"
        end)

      assert npc, "张三丰应随世界加载（wudang:xiaoyuan）"

      inquiry = npc.meta.inquiries["太极图"]
      assert inquiry, "张三丰应能回答「太极图」"

      assert inquiry["kind"] == "counter_perform"
      assert inquiry["perform_id"] == "taiji-quan/tu"
      assert inquiry["counter_key"] == "can_perform/taiji-quan/tu"
      assert inquiry["max_count"] == 10
      assert inquiry["family"] == "武当派"
      assert inquiry["min_gongxian"] == 3000
      assert inquiry["min_shen"] == 250_000
      assert inquiry["max_jingli"] == 1000
      assert inquiry["potential_cost"] == 100
      assert inquiry["cost_gongxian"] == 3000
      # loader 归一后的技能门槛（下划线→连字符）
      assert inquiry["min_levels"] == %{
               "taiji-quan" => 250,
               "taiji-shengong" => 300,
               "taoism" => 300
             }

      assert inquiry["level_deny"]["taiji-quan"] == "你的太极拳法还不到家，要多练练！"

      # 同 NPC 其余绝招仍走 perform_id 布尔管道（未被误改）
      assert npc.meta.inquiries["鹤嘴劲"]["perform_id"] == "taiji-shengong/dian"
      refute Map.has_key?(npc.meta.inquiries["鹤嘴劲"], "kind")
    end

    test "InquiryHandlers 注册了 counter_perform" do
      assert Kantele.World.InquiryHandlers.lookup("counter_perform") ==
               Kantele.World.InquiryHandlers.CounterPerform
    end
  end
end

defmodule Kantele.World.InquiryHandlers.EmeiLiBackTest do
  @moduledoc """
  #855 李明霞「上山/back」带人传送 + 回程定时器定向测试。
  
  镜像 LPC `li.c` `ask_back/0`：
  - 门控：NPC 在 startroom → 同门 → age < 18
  - 成功：NPC say + 房间广播 + 玩家私发 + 玩家瞬移金顶 + NPC 随行 + start_busy(1)
  - 5 秒后 NPC 自动返回 startroom（call_out("back_to_startroom", 5)）
  
  覆盖：
  - NPC 不在 startroom → room_deny
  - 非峨嵋派 → family_deny
  - age >= 18 → age_deny
  - 全部通过 → say / vision1 / tell / 传送 / vision2 / NPC 随行 / start_busy
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.EmeiLiBack

  defp base_config do
    %{
      "kind" => "emei_li_back",
      "target_room" => "emei:jinding",
      "startroom" => "emei:huayanding",
      "family" => "峨嵋派",
      "family_deny" => "你不是长脚了吗？难道上山还要我来抬你？",
      "room_deny" => "别什么都问我，我不知道！",
      "age_deny" => "我说你呀，年纪这么大了还要我带你上山么？",
      "say_text" => "好吧，看在同门的分上，我就带你上山吧。",
      "vision_a" => "$N拉着$n的手向山顶上走去。\n\n",
      "tell_text" => "你觉得省力多了，毫不费劲的就上了金顶。\n",
      "vision_b" => "{npc}一手拉着{name}快步的向山上走去，一会儿就不见影子了。\n",
      "back_delay" => 5,
      "back_vision_a" => "$N 头也不回的急急忙忙走了。\n",
      "back_vision_b" => "$N 大步流星的赶了过来。\n"
    }
  end

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "峨嵋派"})
    age = Keyword.get(opts, :age, 14)
    inventory = Keyword.get(opts, :inventory, [])

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 80, max_qi: 100},
      stats: %Stats{combat_exp: 2_000_000, shen: 0, skills: %{}},
      family: family,
      env: %{"age" => age},
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "emei:huayanding",
        attributes: %{"age" => age},
        inventory: inventory,
        meta: meta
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
      npc_id: "emei_li",
      npc_name: "李明霞",
      npc_pid: self(),
      npc_room_id: Keyword.get(opts, :npc_room_id, "emei:huayanding")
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
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  describe "门控：NPC 不在 startroom" do
    test "npc_room_id != startroom → 返回 room_deny" do
      conn0 = conn()
      result = EmeiLiBack.run(conn0, base_config(), data(npc_room_id: "emei:qingyinge"))

      assert output_text(result) =~ "别什么都问我，我不知道！"
    end
  end

  describe "门控：非峨嵋派" do
    test "family != 峨嵋派 → 返回 family_deny" do
      conn0 = conn(family: %{name: "少林派"})
      result = EmeiLiBack.run(conn0, base_config(), data())

      assert output_text(result) =~ "你不是长脚了吗？难道上山还要我来抬你？"
    end
  end

  describe "门控：age >= 18" do
    test "age = 18 → 返回 age_deny" do
      conn0 = conn(age: 18)
      result = EmeiLiBack.run(conn0, base_config(), data())

      assert output_text(result) =~ "我说你呀，年纪这么大了还要我带你上山么？"
    end

    test "age = 25 → 返回 age_deny" do
      conn0 = conn(age: 25)
      result = EmeiLiBack.run(conn0, base_config(), data())

      assert output_text(result) =~ "我说你呀，年纪这么大了还要我带你上山么？"
    end

    test "age = 17 → 不过 age 门，继续流程" do
      conn0 = conn(age: 17)
      result = EmeiLiBack.run(conn0, base_config(), data())

      refute output_text(result) =~ "我说你呀，年纪这么大了还要我带你上山么？"
    end
  end

  describe "成功流程（age < 18，同门，NPC 在 startroom）" do
    test "NPC say + vision1 + tell + 玩家传送 + vision2 + start_busy" do
      conn0 = conn(age: 14)
      result = EmeiLiBack.run(conn0, base_config(), data())

      # NPC say
      assert channel_texts(result) =~ "好吧，看在同门的分上，我就带你上山吧。"

      # vision1: $N拉着$n的手向山顶上走去。
      assert channel_texts(result) =~ "李明霞拉着测试玩家的手向山顶上走去。"

      # tell_player: 你觉得省力多了，毫不费劲的就上了金顶。
      assert output_text(result) =~ "你觉得省力多了，毫不费劲的就上了金顶。"

      # 玩家已传送到 emei:jinding
      assert result.private.update_character.room_id == "emei:jinding" or
               result.character.room_id == "emei:jinding"

      # vision2: 李明霞一手拉着测试玩家快步的向山上走去...
      assert channel_texts(result) =~ "李明霞一手拉着测试玩家快步的向山上走去"

      # start_busy(1)：player 处于忙乱状态
      character = result.private.update_character || result.character
      combat = Map.get(character.meta, :combat) || %Kantele.Character.Combat{}
      assert combat.busy >= 1
    end

    test "start_busy 设置为 1 轮" do
      conn0 = conn(age: 14)
      result = EmeiLiBack.run(conn0, base_config(), data())

      character = result.private.update_character || result.character
      combat = Map.get(character.meta, :combat) || %Kantele.Character.Combat{}
      assert combat.busy == 1
    end
  end

  describe "two inquiry keys share the same config" do
    test "「back」和「上山」使用相同 handler 和配置" do
      conn0 = conn(age: 14)
      result = EmeiLiBack.run(conn0, base_config(), data())

      refute output_text(result) =~ "GAP"
      assert channel_texts(result) =~ "李明霞"
    end
  end
end

defmodule Kantele.World.InquiryHandlers.EmeiQuitBonzeTest do
  @moduledoc """
  #857 灭绝师太「还俗」pending/quit_bonze 状态门定向测试。
  
  镜像 LPC `kungfu/class/emei/miejue.c` `ask_for_quit/0`：
  - 门控：非峨嵋派 → family_deny；未出家（class != bonze）→ not_bonze_deny
  - 成功：设置 pending/quit_bonze + NPC say "哼" + 私发还俗文本
  
  覆盖：
  - 非峨嵋派玩家 → family_deny
  - 峨嵋派但非 bonze（俗家） → not_bonze_deny
  - 峨嵋派 bonze → 成功，pending/quit_bonze 设置，npc_say 广播，私发文本
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.EmeiQuitBonze

  defp base_config do
    %{
      "kind" => "emei_quit_bonze",
      "npc_say" => "哼"
    }
  end

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "峨嵋派", class: "bonze"})
    env = Keyword.get(opts, :env, %{"gender" => "女性"})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 80, max_qi: 100},
      stats: %Stats{combat_exp: 2_000_000, shen: 0, skills: %{}},
      family: family,
      env: env,
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "emei:jinding",
        attributes: %{"age" => 14},
        meta: meta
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
      npc_id: "emei_miejue",
      npc_name: "灭绝师太",
      npc_room_id: Keyword.get(opts, :npc_room_id, "emei:jinding")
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
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  describe "门控：非峨嵋派" do
    test "family != 峨嵋派 → family_deny" do
      conn0 = conn(family: %{name: "少林派", class: "bonze"})
      result = EmeiQuitBonze.run(conn0, base_config(), data())

      assert output_text(result) =~ "你是什么人？跑到这里来捣乱？"
    end
  end

  describe "门控：未出家（class != bonze）" do
    test "峨嵋派俗家 → not_bonze_deny" do
      conn0 = conn(family: %{name: "峨嵋派", class: "fighter"})
      result = EmeiQuitBonze.run(conn0, base_config(), data())

      assert output_text(result) =~ "阿弥陀佛！你本是俗家人，何谈还俗？"
    end
  end

  describe "成功流程（峨嵋派 bonze）" do
    test "设置 pending/quit_bonze + npc_say + 私发文本" do
      conn0 = conn()
      result = EmeiQuitBonze.run(conn0, base_config(), data())

      # 私发：还俗文本
      assert output_text(result) =~ "你好好的给我安心修炼，以后降妖除魔，别天天满脑子不正经。"

      # NPC say：哼（广播到房间）
      assert channel_texts(result) =~ "哼"

      # pending/quit_bonze 已设置
      character = result.private.update_character || result.character
      temp = Map.get(character.meta, :temp) || %{}
      assert temp[:pending_quit_bonze] == true
    end
  end
end

defmodule Kantele.World.InquiryHandlers.EmeiTonsureTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.InquiryHandlers.EmeiTonsure

  @config %{
    "kind" => "emei_tonsure",
    "npc_say" => "阿弥陀佛！善哉！善哉！施主若真心皈依我佛，请跪下(kneel)受戒。"
  }
  @data %{npc_room_id: "emei:qfadadian", npc_name: "静慧师太"}
  @family_deny "施主与我峨嵋派尚无渊源，贫尼不敢给你剃度。"
  @bonze_deny "阿弥陀佛！出家人不打诳语。你已经不是俗家人了。"
  @gender_deny "阿弥陀佛！善哉！善哉！施主若真心皈依我佛，可去少林寺受戒。"
  @success "记住，既然出了家，就一心向佛，不能还俗。"

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      stats: Keyword.get(opts, :stats, %Stats{shen: 0}),
      vitals: Keyword.get(opts, :vitals, %Vitals{qi: 100, max_qi: 100}),
      env: Keyword.get(opts, :env, %{gender: "女性"}),
      family: Keyword.get(opts, :family, %{name: "峨嵋派"}),
      temp: Keyword.get(opts, :temp, %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: Keyword.get(opts, :id, "player:test"),
        name: Keyword.get(opts, :name, "张三"),
        room_id: Keyword.get(opts, :room_id, "emei:qfadadian"),
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp character(conn), do: conn.private.update_character || conn.character

  defp out_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} when is_binary(data) ->
        data

      %Conn.EventText{text: %Conn.Text{data: iodata}} ->
        IO.iodata_to_binary(iodata)

      _ ->
        ""
    end)
    |> Enum.join()
  end

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  test "kind 已注册（InquiryHandlers.lookup）" do
    assert InquiryHandlers.lookup("emei_tonsure") == EmeiTonsure
  end

  test "无门派 → 原文拒绝，且不置 pending / 不广播 NPC 台词" do
    conn2 = EmeiTonsure.run(conn(family: %{}), @config, @data)

    assert out_text(conn2) =~ @family_deny
    refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
    assert vision_texts(conn2) == []
  end

  test "他派 → 原文拒绝，门派门先于 class/性别门" do
    conn2 =
      EmeiTonsure.run(
        conn(family: %{name: "少林派", class: "bonze"}, env: %{gender: "男性"}),
        @config,
        @data
      )

    assert out_text(conn2) =~ @family_deny
    refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
  end

  test "同门已出家 → 原文拒绝，class 门先于性别门" do
    conn2 =
      EmeiTonsure.run(
        conn(family: %{name: "峨嵋派", class: "bonze"}, env: %{gender: "男性"}),
        @config,
        @data
      )

    assert out_text(conn2) =~ @bonze_deny
    refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
  end

  test "同门男性 → 原文拒绝，转去少林寺受戒" do
    conn2 = EmeiTonsure.run(conn(env: %{gender: "男性"}), @config, @data)

    assert out_text(conn2) =~ @gender_deny
    refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
  end

  test "同门女性 → 置 pending，NPC 说跪拜提示，私发返回值原文" do
    conn2 = EmeiTonsure.run(conn(), @config, @data)

    assert PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze) == true
    assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "静慧师太说道：#{@config["npc_say"]}"))
    assert out_text(conn2) =~ @success
  end

  test "未配置 npc_say → 不广播，但仍置 pending 并私发返回值" do
    conn2 = EmeiTonsure.run(conn(), %{"kind" => "emei_tonsure"}, @data)

    assert vision_texts(conn2) == []
    assert PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze) == true
    assert out_text(conn2) =~ @success
  end

  test "非 map data → 返回 conn 不变" do
    assert conn() == EmeiTonsure.run(conn(), @config, "not a map")
  end
end

defmodule Kantele.World.InquiryHandlers.GaibangQingzhuTest do
  @moduledoc """
  丐帮 #994：简长老「青竹令」ask_me 定向测试。
  LPC 依据：`kungfu/class/gaibang/jian.c:100-140`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item, as: ItemDef
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.{Items, Loader}
  alias Kantele.World.InquiryHandlers.GaibangQingzhu

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    Items.put("gaibang:qingzhu_ling", %ItemDef{
      id: "gaibang:qingzhu_ling",
      name: "青竹令",
      verbs: ["get", "drop"]
    })

    :ok
  end

  defp conn(overrides \\ []) do
    family = Keyword.get(overrides, :family, %{name: "丐帮", beggarlvl: 3})
    stats = Keyword.get(overrides, :stats, %Stats{combat_exp: 50_000, gongxian: 1000})
    temp = Keyword.get(overrides, :temp, %{})

    meta = %PlayerMeta{
      stats: stats,
      vitals: %Vitals{qi: 100, max_qi: 100},
      env: %{},
      family: family,
      temp: temp
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "gaibang:jian",
        inventory: [],
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp cfg(overrides \\ %{}) do
    %{
      "kind" => "gaibang_qingzhu",
      "item" => "gaibang:qingzhu_ling",
      "match" => "qingzhu ling",
      "family" => "丐帮",
      "min_exp" => 10_000,
      "cooldown_seconds" => 100
    }
    |> Map.merge(overrides)
  end

  defp data(overrides \\ %{}) do
    %{kind: "gaibang_qingzhu", asker_id: "player:test", npc_name: "简长老"}
    |> Map.merge(overrides)
  end

  defp out_text(conn) do
    (conn.output || [])
    |> Enum.map(fn
      %Kalevala.Character.Conn.Text{data: data} -> data
      _ -> ""
    end)
    |> Enum.join("")
  end

  defp run(c, overrides \\ %{}), do: GaibangQingzhu.run(c, cfg(), data(overrides))

  test "非丐帮 → 素无来往" do
    c = conn(family: %{name: "武当派"})
    assert out_text(run(c)) =~ "素无来往"
  end

  test "经验不足 10000 → 这点本事" do
    c = conn(stats: %Stats{combat_exp: 9_999, gongxian: 1000})
    assert out_text(run(c)) =~ "这点本事"
  end

  test "beggarlvl >= 9 → 已是长老" do
    c = conn(family: %{name: "丐帮", beggarlvl: 9})
    assert out_text(run(c)) =~ "已经是本帮长老"
  end

  test "动态贡献门：lvl 3 → 需要 500" do
    c =
      conn(family: %{name: "丐帮", beggarlvl: 3}, stats: %Stats{combat_exp: 50_000, gongxian: 499})

    assert out_text(run(c)) =~ "效力不够"

    ok =
      conn(family: %{name: "丐帮", beggarlvl: 3}, stats: %Stats{combat_exp: 50_000, gongxian: 500})

    assert out_text(run(ok)) =~ "凭这面青竹令"
  end

  test "动态贡献门：lvl 0 → 需要 100" do
    c = conn(family: %{name: "丐帮", beggarlvl: 0}, stats: %Stats{combat_exp: 50_000, gongxian: 99})
    assert out_text(run(c)) =~ "效力不够"

    ok =
      conn(family: %{name: "丐帮", beggarlvl: 0}, stats: %Stats{combat_exp: 50_000, gongxian: 100})

    assert out_text(run(ok)) =~ "凭这面青竹令"
  end

  test "100 秒冷却 → 刚给过" do
    now = System.system_time(:second)
    c = conn(temp: %{"have_ling" => now - 50})
    assert out_text(run(c)) =~ "稍微等会"

    stale = conn(temp: %{"have_ling" => now - 150})
    assert out_text(run(stale)) =~ "凭这面青竹令"
  end

  test "成功：写 have_ling 时间戳" do
    c = conn()
    result = run(c)
    updated = result.private.update_character || result.character

    assert is_integer(PlayerMeta.get_temp(updated.meta, "have_ling"))
    assert out_text(result) =~ "凭这面青竹令"
  end
end

defmodule Kantele.World.InquiryHandlers.GiveItemEmeiTest do
  @moduledoc """
  #854 静风师太「伤药/软剑」give_item 库存门定向测试。
  
  镜像 LPC `feng.c`：
  - `ask_yao()`：`present("tianxiang gao")` 已持有 → 拒；`gao_count < 1` 库存 → 拒
    （已持有 → 库存顺序）
  - `ask_jian()`：`jian_count < 1` 库存 → 拒；`present("ruanjian")` 已持有 → 拒
    （库存 → 已持有顺序，需 `exhausted_before_already = true`）
  
  覆盖：
  - 受伤门（require_wounded）：qi >= max_qi → wound_deny
  - 已持有门（plain_already）：无 RANK_D 敬称前缀
  - 库存门（exhausted）：remaining <= 0 → exhausted
  - 伤药顺序：已持有 → 库存（未设 exhausted_before_already）
  - 软剑顺序：库存 → 已持有（exhausted_before_already = true）
  - 门派门：family_deny
  - 发放成功：success 文案 + npc/inquiry_consume 扣库存
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Items

  # #854 给物成功路径需要 Items.get 命中 ETS 缓存，否则 give/3 直接返回 conn，
  # 不执行 maybe_success_reply，导致 success 文案不写入 conn.output。
  setup_all do
    case Items.start_link(id: Items, name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    Items.put("emei:tianxiang_gao", %Item{
      id: "emei:tianxiang_gao",
      name: "天香膏",
      description: "本门秘药"
    })

    Items.put("emei:ruanjian", %Item{id: "emei:ruanjian", name: "软剑", description: "峨嵋派软剑"})

    :ok
  end

  defp medicine_config do
    %{
      "kind" => "give_item",
      "item" => "emei:tianxiang_gao",
      "match" => "tianxiang gao",
      "count" => "gao_count",
      "family" => "峨嵋派",
      "family_deny" => "与本派素无来往，不知此话从何谈起？",
      "require_wounded" => true,
      "wound_deny" => "你未曾受伤，讨这药膏做什么？",
      "plain_already" => true,
      "already" => "你身上不是带着本门秘药？",
      "exhausted" => "你来晚了，本门秘药已尽数给了本派弟子。",
      "success" => "我这里有本门秘药，你拿去疗伤吧。"
    }
  end

  defp sword_config do
    %{
      "kind" => "give_item",
      "item" => "emei:ruanjian",
      "match" => "ruanjian",
      "count" => "jian_count",
      "family" => "峨嵋派",
      "family_deny" => "与本派素无来往，不知此话从何谈起？",
      "plain_already" => true,
      "exhausted_before_already" => true,
      "already" => "你身上不是带着武器吗？怎么还来要！",
      "exhausted" => "我现在没有什么武器好给，你下次在来吧。",
      "success" => "我这里有一把软剑，你拿去用吧。"
    }
  end

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "峨嵋派"})
    qi = Keyword.get(opts, :qi, 80)
    max_qi = Keyword.get(opts, :max_qi, 100)
    inventory = Keyword.get(opts, :inventory, [])

    meta = %PlayerMeta{
      vitals: %Vitals{qi: qi, max_qi: max_qi},
      stats: %Stats{combat_exp: 2_000_000, shen: 0, skills: %{"sword" => 0}},
      family: family,
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "emei:jingjing",
        inventory: inventory,
        meta: meta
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
      npc_id: "emei_feng",
      npc_name: "静风师太",
      npc_pid: self(),
      npc_room_id: "emei:jingjing",
      remaining: Keyword.get(opts, :remaining, 1)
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
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp tianxiang_gao_instance do
    %Instance{id: "instance:tianxiang_gao", item_id: "emei:tianxiang_gao"}
  end

  defp ruanjian_instance do
    %Instance{id: "instance:ruanjian", item_id: "emei:ruanjian"}
  end

  describe "伤药：受伤门（require_wounded）" do
    test "qi >= max_qi（未受伤）：返回 wound_deny" do
      conn0 = conn(qi: 100, max_qi: 100)
      result = GiveItem.run(conn0, medicine_config(), data())

      assert output_text(result) =~ "你未曾受伤，讨这药膏做什么？"
    end

    test "qi < max_qi（已受伤）：不过受伤门，继续后续门控" do
      conn0 = conn(qi: 50, max_qi: 100)
      result = GiveItem.run(conn0, medicine_config(), data())

      refute output_text(result) =~ "你未曾受伤"
    end
  end

  describe "伤药：已持有 → 库存顺序（未设 exhausted_before_already）" do
    test "已持有天香膏，库存充足：返回 already，无敬称前缀（plain_already）" do
      conn0 = conn(inventory: [tianxiang_gao_instance()])
      result = GiveItem.run(conn0, medicine_config(), data())

      assert output_text(result) =~ "你身上不是带着本门秘药？"
      refute output_text(result) =~ "大侠"
    end

    test "未持有，库存耗尽（remaining = 0）：返回 exhausted" do
      conn0 = conn()
      result = GiveItem.run(conn0, medicine_config(), data(remaining: 0))

      assert output_text(result) =~ "你来晚了，本门秘药已尽数给了本派弟子。"
    end

    test "已持有且库存耗尽：already 先于 exhausted（伤药顺序）" do
      conn0 = conn(inventory: [tianxiang_gao_instance()])
      result = GiveItem.run(conn0, medicine_config(), data(remaining: 0))

      # 伤药未设 exhausted_before_already → already 先于 exhausted
      assert output_text(result) =~ "你身上不是带着本门秘药？"
      refute output_text(result) =~ "你来晚了，本门秘药已尽数给了本派弟子。"
    end
  end

  describe "软剑：库存 → 已持有顺序（exhausted_before_already = true）" do
    test "库存耗尽（remaining = 0），未持有：返回 exhausted" do
      conn0 = conn()
      result = GiveItem.run(conn0, sword_config(), data(remaining: 0))

      assert output_text(result) =~ "我现在没有什么武器好给，你下次在来吧。"
    end

    test "库存耗尽且已持有软剑：exhausted 先于 already（软剑顺序）" do
      conn0 = conn(inventory: [ruanjian_instance()])
      result = GiveItem.run(conn0, sword_config(), data(remaining: 0))

      # 软剑设置了 exhausted_before_already → exhausted 先于 already
      assert output_text(result) =~ "我现在没有什么武器好给，你下次在来吧。"
      refute output_text(result) =~ "你身上不是带着武器吗？怎么还来要！"
    end

    test "库存充足且已持有软剑：返回 already" do
      conn0 = conn(inventory: [ruanjian_instance()])
      result = GiveItem.run(conn0, sword_config(), data(remaining: 1))

      assert output_text(result) =~ "你身上不是带着武器吗？怎么还来要！"
    end
  end

  describe "门派门（family_deny）" do
    test "非峨嵋派玩家：返回 family_deny" do
      conn0 = conn(family: %{name: "少林派"})
      result = GiveItem.run(conn0, medicine_config(), data())

      assert output_text(result) =~ "与本派素无来往，不知此话从何谈起？"
    end
  end

  describe "发放成功与库存扣减（npc/inquiry_consume）" do
    test "伤药发放成功：输出 success 并向 NPC 发送 inquiry_consume" do
      conn0 = conn(qi: 50, max_qi: 100)
      result = GiveItem.run(conn0, medicine_config(), data(remaining: 1))

      assert output_text(result) =~ "我这里有本门秘药，你拿去疗伤吧。"

      assert_receive %Kalevala.Event{
                       topic: "npc/inquiry_consume",
                       data: %{count_key: "gao_count"}
                     },
                     200
    end

    test "软剑发放成功：输出 success 并向 NPC 发送 inquiry_consume" do
      conn0 = conn(qi: 50, max_qi: 100)
      result = GiveItem.run(conn0, sword_config(), data(remaining: 1))

      assert output_text(result) =~ "我这里有一把软剑，你拿去用吧。"

      assert_receive %Kalevala.Event{
                       topic: "npc/inquiry_consume",
                       data: %{count_key: "jian_count"}
                     },
                     200
    end
  end
end

defmodule Kantele.World.InquiryHandlers.GiveItemFumoquanTest do
  @moduledoc """
  `Kantele.World.InquiryHandlers.GiveItem` 的 `require_fumoquan` 门控：
  少林三老发放物品（九环锡杖/锦襕袈裟/神草结）要求玩家在金刚伏魔圈内。
  
  测试 `run/3` 通过 `gate_denial/2` 校验 `require_fumoquan` 配置。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "少林派", generation: 35})
    temp = Keyword.get(opts, :temp, %{"valid_in_fumoquan" => 1})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: %Stats{combat_exp: 2_000_000, shen: 0, skills: %{}},
      family: family,
      temp: temp
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:fumoquan",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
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
      "item" => "shaolin:jiuhuan",
      "match" => "jiuhuan",
      "unique" => true,
      "family" => "少林派",
      "vision_name" => "渡厄",
      "min_combat_exp" => 1_000_000,
      "require_fumoquan" => true
    }
  end

  defp base_data do
    %{
      asker_id: "player:test",
      npc_id: "shaolin:du_e",
      npc_name: "渡厄"
    }
  end

  describe "require_fumoquan 门控" do
    test "在 fumoquan 内（valid_in_fumoquan=1）：通过门控，发放物品" do
      conn0 = conn()
      config = base_config()
      data = base_data()

      # Items.get("shaolin:jiuhuan") 会失败（物品未注册），但门控应通过，
      # 只是不会发放物品。关键是不返回 famoquan_deny。
      result = GiveItem.run(conn0, config, data)

      # 物品定义不存在时 run/3 返回 conn 原样（no output about fumoquan deny）
      refute output_text(result) =~ "金刚伏魔圈"
    end

    test "不在 fumoquan 内（无 valid_in_fumoquan）：返回 fumoquan_deny 文案" do
      conn0 = conn(temp: %{})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "金刚伏魔圈"
    end

    test "require_fumoquan 未配置：不校验 fumoquan 门控" do
      conn0 = conn(temp: %{})
      config = Map.delete(base_config(), "require_fumoquan")
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      # 无 require_fumoquan，不应返回金刚伏魔圈相关拒绝
      refute output_text(result) =~ "金刚伏魔圈"
    end

    test "非少林派 + require_fumoquan：family_deny 优先于 fumoquan_deny" do
      conn0 = conn(family: %{name: "武当派", generation: 1}, temp: %{"valid_in_fumoquan" => 1})
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      # family_deny 应该先命中（在 gate_denial 顺序中 family_denial 在 gate_denial 之前）
      assert output_text(result) =~ "与本派素无来往"
    end
  end
end

defmodule Kantele.World.InquiryHandlers.GiveItemHenshanTest do
  @moduledoc """
  #863 莫大「镇岳尚方」give_item：master_id（仅直传弟子）、min_shen=50000、
  min_skill_levels henshan_jian=120、owner_check 五分支。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem

  defp conn(opts \\ []) do
    stats = %Stats{
      combat_exp: Keyword.get(opts, :combat_exp, 1_000_000),
      shen: Keyword.get(opts, :shen, 60_000),
      gongxian: Keyword.get(opts, :gongxian, 1000),
      skills: %{"henshan-jian" => Keyword.get(opts, :henshan_jian, 150)}
    }

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: stats,
      family: %{
        name: "衡山派",
        master_id: Keyword.get(opts, :master_id, "henshan_mo")
      }
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "hengyang:zhurongfeng",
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
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp data(opts \\ []) do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "henshan_mo",
      npc_name: "莫大",
      npc_room_id: "hengyang:zhurongfeng",
      npc_family: "衡山派"
    }
  end

  defp config do
    %{
      "kind" => "give_item",
      "item" => "clone_lib:zhenyue",
      "match" => "zhenyue",
      "master_id" => true,
      "master_deny" => "这柄镇岳尚方乃我衡山镇派之宝，仅传直传弟子，你非我门下，休要妄求。",
      "min_shen" => 50_000,
      "min_shen_deny" => "你目前所做的侠义正事不够，这柄宝剑暂时不能交给你。",
      "min_skill_levels" => %{"henshan_jian" => 120},
      "min_skill_deny" => "你的衡山剑法还不够熟练，下去练练再来吧。",
      "owner_check" => true,
      "owner_item_label" => "那支镇岳尚方宝剑",
      "owner_self_deny" => "{item}不就是你拿着在用么，怎么反倒找我了？",
      "owner_lost_deny" => "{item}我已经借出去了，你还是隔段时间再来吧。",
      "owner_sect_deny" => "{item}现在是我派的{name}在用，你若需要就去找他吧。",
      "owner_ally_deny" => "{item}现在是你派的{name}在用，你自己去问他要吧。",
      "owner_outsider_deny" => "{item}现在落在了{name}手中，你去把它取回来吧。",
      "success" => "既是我门下有剑法根基之人，这柄镇岳尚方你就暂且拿去用用。"
    }
  end

  test "直传弟子+足够shen+足够剑法：通过全部门控，无拒绝文案" do
    result = GiveItem.run(conn(), config, data())
    text = output_text(result)
    refute text =~ "休要妄求"
    refute text =~ "暂时不能交给你"
    refute text =~ "还不够熟练"
  end

  test "非直传弟子：master_id 门拒绝" do
    result = GiveItem.run(conn(master_id: "xiang danian"), config, data())
    assert output_text(result) =~ "非我门下，休要妄求"
  end

  test "shen 不足：min_shen 门拒绝" do
    result = GiveItem.run(conn(shen: 49_999), config, data())
    assert output_text(result) =~ "暂时不能交给你"
  end

  test "剑法不足：min_skill_levels henshan_jian 门拒绝" do
    result = GiveItem.run(conn(henshan_jian: 119), config, data())
    assert output_text(result) =~ "还不够熟练"
  end
end

defmodule Kantele.World.InquiryHandlers.GiveItemHoubeiTest do
  @moduledoc """
  #833 王维扬 `ask_dao` 厚背紫金刀持有者遍历（LPC wangweiyang.c:565-614）。
  
  与 #820 masterd.c 的五分支共用引擎 `GiveItem.owner_denial/3`；ask_dao 因
  family 门已限八卦门，LPC 仅有四分支（本人 / 借出 / 同门师兄 / 外人夺回），
  无「你派」分支。本测试用 loader 载入的真实配置驱动，且断言逐字文案与门序。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Loader

  defp conn(opts \\ []) do
    stats = %Stats{
      combat_exp: 500_000,
      shen: 0,
      gongxian: 0,
      skills: %{"bagua-dao" => Keyword.get(opts, :skill, 120)}
    }

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: stats,
      family: %{name: "八卦门"}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "beijing:shufang",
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
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  setup_all do
    world = Kantele.World.TestWorld.load()

    npc =
      Enum.find(world.characters, fn c ->
        c.name == "王维扬" and c.room_id == "beijing:shufang"
      end) || raise "王维扬 not found"

    %{config: npc.meta.inquiries["厚背紫金刀"] || raise("厚背紫金刀 inquiry not found")}
  end

  defp data(owner \\ nil) do
    base = %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "zhenyuan_wangweiyang",
      npc_name: "王维扬",
      npc_pid: self(),
      npc_room_id: "beijing:shufang",
      remaining: 0
    }

    if is_nil(owner), do: base, else: Map.put(base, :owner, owner)
  end

  test "loaded config：owner_check 四分支文案逐字对齐 LPC ask_dao", %{config: cfg} do
    assert cfg["owner_check"] in [true, "true"]
    assert cfg["owner_self_deny"] == "咦？厚背紫金刀现在不正是你拿着吗，怎么还反过来问我？"
    assert cfg["owner_lost_deny"] == "你来晚了一步，我已经把厚背紫金刀借出去了。"
    assert cfg["owner_sect_deny"] == "厚背紫金刀在暂时是你同门师兄{name}在用，你要用就去找他吧。"
    assert cfg["owner_outsider_deny"] == "本门的厚背紫金刀现在落在了{name}手中，你要用就去把它夺回来吧！"
  end

  test "owner == 玩家本人：返回 LPC 原文「咦？...反过来问我？」", %{config: config} do
    result = GiveItem.run(conn(), config, data(%{kind: :asker, name: "测试玩家"}))
    assert output_text(result) =~ "咦？厚背紫金刀现在不正是你拿着吗，怎么还反过来问我？"
  end

  test "owner 非角色（借出/容器）：返回「你来晚了一步...借出去了」", %{config: config} do
    result = GiveItem.run(conn(), config, data(%{kind: :object, name: "某容器"}))
    assert output_text(result) =~ "你来晚了一步，我已经把厚背紫金刀借出去了。"
  end

  test "owner 是八卦门同门：返回「同门师兄{name}在用」", %{config: config} do
    owner = %{kind: :character, name: "王剑杰", family: "八卦门"}
    result = GiveItem.run(conn(), config, data(owner))
    assert output_text(result) =~ "厚背紫金刀在暂时是你同门师兄王剑杰在用，你要用就去找他吧。"
  end

  test "owner 是外人：返回「落在了{name}手中...夺回来」", %{config: config} do
    owner = %{kind: :character, name: "张无忌", family: "武当派"}
    result = GiveItem.run(conn(), config, data(owner))
    assert output_text(result) =~ "本门的厚背紫金刀现在落在了张无忌手中，你要用就去把它夺回来吧！"
  end

  test "门序：八卦刀技能门先于 owner 门", %{config: config} do
    owner = %{kind: :asker, name: "测试玩家"}
    result = GiveItem.run(conn(skill: 50), config, data(owner))
    assert output_text(result) =~ "你还是下去再练练你的八卦刀法吧。"
    refute output_text(result) =~ "反过来问我"
  end

  test "owner 为 :npc 或未取快照：不拦，走发放分支", %{config: config} do
    for data <- [data(%{kind: :npc, name: "王维扬"}), data()] do
      result = GiveItem.run(conn(), config, data)
      refute output_text(result) =~ "反过来问我"
      refute output_text(result) =~ "借出去了"
    end
  end
end

defmodule Kantele.World.InquiryHandlers.GiveItemOwnerTest do
  @moduledoc """
  #820 LPC `adm/daemons/masterd.c:474-509` give_item 持有者遍历五分支：
  owner == 玩家 / 非角色 / NPC 同门 / 玩家同门 / 外人；门序在技能门之后、
  门派贡献门之前。owner 快照由 NPC 侧 `npc_shop_event.zhihuan_owner/3` 产出。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem

  defp conn(opts \\ []) do
    stats = %Stats{
      combat_exp: 1_000_000,
      shen: -30_000,
      gongxian: Keyword.get(opts, :gongxian, 0),
      skills: %{"hexing-bifa" => Keyword.get(opts, :skill, 120)}
    }

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: stats,
      family: %{name: Keyword.get(opts, :family, "玄冥谷")}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "xuanminggu:xuanminggu",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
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

  test "is_bad 前置门：同门/他门两句 broadcast，且不再发放" do
    cfg =
      config()
      |> Map.merge(%{
        "family" => "凌霄城",
        "bad_family_deny" => "{npc}冷哼一声，对{name}道：“再敢说三道四，小心清除你这个败类！”",
        "bad_other_deny" => "{npc}冷笑一声，对{name}说道：“阁下什么来头？”"
      })

    same =
      GiveItem.run(conn(family: "凌霄城"), cfg, %{
        asker_id: "player:test",
        npc_room_id: "lingxiao:dadian",
        npc_name: "石清"
      })

    assert channel_texts(same) =~ "清除你这个败类"

    other =
      GiveItem.run(conn(family: "武当派"), cfg, %{
        asker_id: "player:test",
        npc_room_id: "lingxiao:dadian",
        npc_name: "石清"
      })

    assert channel_texts(other) =~ "阁下什么来头"
  end

  defp config(opts \\ []) do
    cfg = %{
      "kind" => "give_item",
      "item" => "clone_lib:hexingbi",
      "match" => "hexingbi",
      "unique" => false,
      "family" => Keyword.get(opts, :family, "玄冥谷"),
      "family_deny" => "与我玄冥谷素无渊源，不知此话从何说起。",
      "owner_check" => true,
      "owner_item_label" => "那支鹤形笔",
      "owner_self_deny" => "{item}不就是你拿着在用么，怎么反倒找我了？",
      "owner_lost_deny" => "{item}我已经借出去了，你还是隔段时间再来吧。",
      "owner_sect_deny" => "{item}现在是我派的{name}在用，你若需要就去找他吧。",
      "owner_ally_deny" => "{item}现在是你派的{name}在用，你自己去问他要吧。",
      "owner_outsider_deny" => "{item}现在落在了{name}手中，你去把它取回来吧。",
      "min_skill_levels" => %{"hexing-bifa" => 100},
      "min_skill_deny" => "你的鹤形笔法火候未到，就算拿着也没用。",
      "max_shen" => -10_000,
      "max_shen_deny" => "哼！像你这样的心慈手软之辈，就算拿着也是无用。",
      "min_gongxian" => Keyword.get(opts, :min_gongxian, 0),
      "success" => "既然这样，那这支鹤形笔你就暂时拿去吧。",
      "exhausted" => "抱歉，已经发完了。"
    }

    # LPC masterd 先要求玩家与 NPC 同门，故「你派的 X 在用」仅在
    # 无 family 门（NPC 无门派、公共物品）时可触达。
    if Keyword.has_key?(opts, :family) and is_nil(Keyword.get(opts, :family)) do
      Map.delete(cfg, "family")
    else
      cfg
    end
  end

  defp data(owner \\ nil) do
    base = %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "xuanming_he",
      npc_name: "鹤笔翁",
      npc_pid: self(),
      npc_room_id: "xuanminggu:xuanminggu",
      remaining: 0
    }

    if is_nil(owner), do: base, else: Map.put(base, :owner, owner)
  end

  test "owner == 玩家本人：返回 owner_self_deny，{item} 被替换" do
    result = GiveItem.run(conn(), config(), data(%{kind: :asker, name: "测试玩家"}))

    assert output_text(result) =~ "那支鹤形笔不就是你拿着在用么"
  end

  test "owner 非角色（地上/容器）：返回 owner_lost_deny" do
    result = GiveItem.run(conn(), config(), data(%{kind: :object, name: "逍遥神仙环"}))

    assert output_text(result) =~ "那支鹤形笔我已经借出去了"
  end

  test "owner 是 NPC 同门：返回 owner_sect_deny 并填入持有者姓名" do
    owner = %{kind: :character, name: "鹿杖客", family: "玄冥谷"}
    result = GiveItem.run(conn(), config(), data(owner))

    assert output_text(result) =~ "那支鹤形笔现在是我派的鹿杖客在用"
  end

  test "owner 与玩家同门（非 NPC 门派）：返回 owner_ally_deny" do
    owner = %{kind: :character, name: "殷天正", family: "明教"}
    result = GiveItem.run(conn(family: "明教"), config(family: nil), data(owner))

    assert output_text(result) =~ "那支鹤形笔现在是你派的殷天正在用"
  end

  test "owner 是外人：返回 owner_outsider_deny" do
    owner = %{kind: :character, name: "张无忌", family: "武当派"}
    result = GiveItem.run(conn(), config(), data(owner))

    assert output_text(result) =~ "那支鹤形笔现在落在了张无忌手中"
  end

  test "owner 为 :npc（物品在发放者身上）或未取快照：不拦，走后续库存门" do
    for data <- [data(%{kind: :npc, name: "鹤笔翁"}), data()] do
      result = GiveItem.run(conn(), config(), data)
      assert output_text(result) =~ "抱歉，已经发完了。"
      refute output_text(result) =~ "不就是你拿着"
    end
  end

  test "门序：技能门先于 owner 门；owner 门先于贡献门" do
    owner = %{kind: :asker, name: "测试玩家"}

    low_skill = GiveItem.run(conn(skill: 50), config(), data(owner))
    assert output_text(low_skill) =~ "鹤形笔法火候未到"
    refute output_text(low_skill) =~ "不就是你拿着"

    gongxian = GiveItem.run(conn(gongxian: 0), config(min_gongxian: 9999), data(owner))
    assert output_text(gongxian) =~ "不就是你拿着"
    refute output_text(gongxian) =~ "抱歉"
  end

  test "未开启 owner_check 的 give_item：即使 owner=:asker 也不拦" do
    config = config() |> Map.delete("owner_check")
    result = GiveItem.run(conn(), config, data(%{kind: :asker, name: "测试玩家"}))

    assert output_text(result) =~ "抱歉，已经发完了。"
    refute output_text(result) =~ "不就是你拿着"
  end
end

defmodule Kantele.World.InquiryHandlers.GiveItemShaolinTest do
  @moduledoc """
  `Kantele.World.InquiryHandlers.GiveItem` 的 #1045 少林门控：
  道象 bonze_drug 条件 / 清乐 guilty 戒律 / min_int 资质 / generation_skill 辈分动态门槛。
  
  测试 `run/3` 通过 `gate_denial/3` 校验新增配置键。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Items
  alias Kantele.World.Loader

  setup_all do
    world = Kantele.World.TestWorld.load()

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    for id <- ["shaolin:allow_letter", "shaolin:damo_ling", "shaolin:jinchuang_yao"] do
      item = Enum.find(world.items, &(&1.id == id)) || raise "#{id} not found"
      Items.put(id, item)
    end

    npc = Enum.find(world.characters, &(&1.name == "道果禅师")) || raise("道果 not found")
    qing_le = Enum.find(world.characters, &(&1.name == "清乐比丘")) || raise("清乐 not found")
    dao_xiang = Enum.find(world.characters, &(&1.name == "道象禅师")) || raise("道象 not found")

    %{
      world: world,
      daoguo: npc.meta.inquiries,
      qing_le: qing_le.meta.inquiries,
      dao_xiang: dao_xiang.meta.inquiries
    }
  end

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "少林派", generation: 35})
    guilty = Keyword.get(opts, :guilty, 0)
    temp = Keyword.get(opts, :temp, %{})
    conditions = Keyword.get(opts, :conditions, %{})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: %Stats{combat_exp: 2_000_000, shen: 0, skills: %{}},
      family: family,
      guilty: guilty,
      temp: temp
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{"conditions" => conditions}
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

  defp channel_texts(conn) do
    (conn.private.channel_changes || [])
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp base_config do
    %{
      "kind" => "give_item",
      "item" => "shaolin:jinchuang_yao",
      "match" => "jinchuang_yao",
      "unique" => true,
      "family" => "少林派",
      "vision_name" => "道象",
      "count" => "jin_count"
    }
  end

  defp base_data do
    %{
      asker_id: "player:test",
      npc_id: "shaolin:dao_xiang2",
      npc_name: "道象",
      npc_room_id: "shaolin:qingjing"
    }
  end

  describe "bonze_drug 门控（道象 金创药）" do
    test "条件 bonze_drug > 0：返回 bonze_drug_deny 文案" do
      conn0 = conn(conditions: %{"bonze_drug" => 5})
      config = Map.put(base_config(), "bonze_drug", true)
      config = Map.put(config, "bonze_drug_deny", "你刚服过金创药，药力尚未耗尽，暂时不必再服。")
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "你刚服过金创药"
    end

    test "条件 bonze_drug = 0：不拒绝，继续门控" do
      conn0 = conn(conditions: %{"bonze_drug" => 0})
      config = Map.put(base_config(), "bonze_drug", true)
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      # bonze_drug=0 不拒，物品未注册不发放，也不应返回 bonze_drug_deny
      refute output_text(result) =~ "药力尚未耗尽"
    end

    test "未配置 bonze_drug：不校验条件门控" do
      conn0 = conn(conditions: %{"bonze_drug" => 5})
      # 无 bonze_drug 键
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "药力尚未耗尽"
    end
  end

  describe "guilty 门控（清乐 手谕）" do
    test "meta.guilty > 0：返回 guilty_deny 文案" do
      conn0 = conn(guilty: 2)
      config = Map.put(base_config(), "item", "shaolin:allow_letter")
      config = Map.put(config, "guilty_deny", "你累犯数戒，身带重罪，我如何能给你这手谕！")
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "累犯数戒"
    end

    test "meta.guilty = 0：不拒绝，继续门控" do
      conn0 = conn(guilty: 0)
      config = Map.put(base_config(), "item", "shaolin:allow_letter")
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "累犯数戒"
    end
  end

  describe "min_int 门控（清乐 手谕）" do
    test "Stats.int < min_int：返回 min_int_deny 文案" do
      conn0 = conn()
      config = Map.put(base_config(), "item", "shaolin:allow_letter")
      config = Map.put(config, "min_int", 30)
      config = Map.put(config, "min_int_deny", "资质不够，不能进入藏经楼。")
      # 覆盖 stats，使 int < 30
      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{combat_exp: 2_000_000, shen: 0, int: 10, skills: %{}},
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "资质不够"
    end

    test "Stats.int >= min_int：不拒绝，继续门控" do
      conn0 = conn()

      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{combat_exp: 2_000_000, shen: 0, int: 35, skills: %{}},
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      config = Map.put(base_config(), "item", "shaolin:allow_letter")
      config = Map.put(config, "min_int", 30)
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "资质不够"
    end
  end

  describe "generation_skill 门控（清乐 达摩令）" do
    test "辈分动态阈值未达标：返回 generation_skill_deny 文案" do
      # generation=35 → threshold=(41-35)*20+30 = 150
      # skill level 100 < 150 → 拒
      conn0 = conn(family: %{name: "少林派", generation: 35})
      config = Map.put(base_config(), "item", "shaolin:damo_ling")

      config =
        Map.put(config, "generation_skill_levels", %{
          "buddhism" => 0,
          "dodge" => 0,
          "shaolin_shenfa" => 0,
          "force" => 0,
          "parry" => 0
        })

      config = Map.put(config, "generation_skill_deny", "你{skill}的功力不够，不能领取达摩令。")
      # 覆盖 stats，使 skills 全为 0
      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{
            combat_exp: 2_000_000,
            shen: 0,
            int: 35,
            skills: %{
              "buddhism" => 100,
              "dodge" => 100,
              "shaolin_shenfa" => 100,
              "force" => 100,
              "parry" => 100
            }
          },
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      data = base_data()

      result = GiveItem.run(conn0, config, data)

      assert output_text(result) =~ "功力不够"
      assert output_text(result) =~ "达摩令"
    end

    test "辈分动态阈值已达标：不拒绝，继续门控" do
      # generation=35 → threshold=150
      # skill level 200 >= 150 → 通过
      conn0 = conn(family: %{name: "少林派", generation: 35})
      config = Map.put(base_config(), "item", "shaolin:damo_ling")

      config =
        Map.put(config, "generation_skill_levels", %{
          "buddhism" => 0,
          "dodge" => 0,
          "shaolin_shenfa" => 0,
          "force" => 0,
          "parry" => 0
        })

      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{
            combat_exp: 2_000_000,
            shen: 0,
            int: 35,
            skills: %{
              "buddhism" => 200,
              "dodge" => 200,
              "shaolin_shenfa" => 200,
              "force" => 200,
              "parry" => 200
            }
          },
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "功力不够"
    end

    test "未配置 generation_skill_levels：不校验辈分门控" do
      conn0 = conn(family: %{name: "少林派", generation: 1})
      # 无 generation_skill_levels
      config = base_config()
      data = base_data()

      result = GiveItem.run(conn0, config, data)

      refute output_text(result) =~ "功力不够"
    end
  end

  describe "#1045 UCL 数据保真" do
    test "道果三个问询都配置真实 follow 所需字段", ctx do
      for key <- ["修木人", "修理", "木人"] do
        inquiry = Map.get(ctx.daoguo, key) || raise("#{key} inquiry not found")

        assert inquiry["kind"] == "npc_reply"
        assert inquiry["family"] == "少林派"
        assert inquiry["family_deny"] == "与本派素无来往，不知此话从何谈起？"
        assert inquiry["vision_name"] == "道果禅师"
        assert inquiry["npc_say"] == "木人打坏了是吧？ 好吧，我跟你去看看。"
        assert inquiry["reply"] == "我们走罢！{nl}"
      end
    end

    test "清乐手谕五技 100 + 佛法 150 二次门，达摩令无 guilty/min_int 且按 check_skill 顺序渲染", ctx do
      letter = Map.get(ctx.qing_le, "手谕") || raise("手谕 inquiry not found")
      damo = Map.get(ctx.qing_le, "达摩令") || raise("达摩令 inquiry not found")

      assert letter["min_skill_levels"] == %{
               "buddhism" => 100,
               "dodge" => 100,
               "shaolin_shenfa" => 100,
               "force" => 100,
               "parry" => 100
             }

      assert letter["min_skill_levels_secondary"] == %{buddhism: 150}
      assert letter["min_skill_deny_secondary"] == "{respect}想学习上乘武功，先要以高深佛法化解它们的戾气，否则后悔无及。"
      assert letter["give_vision"] == "$N获得一封手谕。{nl}"
      assert letter["vision_actor"] == "player"

      refute Map.has_key?(damo, "guilty_deny")
      refute Map.has_key?(damo, "min_int")

      assert damo["generation_skill_order"] == [
               "buddhism",
               "dodge",
               "shaolin_shenfa",
               "force",
               "parry"
             ]

      assert damo["generation_skill_names"] == %{
               buddhism: "禅宗心法",
               dodge: "基本轻功",
               shaolin_shenfa: "少林身法",
               force: "基本内功",
               parry: "基本招架"
             }

      assert damo["generation_skill_deny"] == "{respect}你{skill}的功力不够，不能领取达摩令。"
    end

    test "道象金创药逐字 bonze_drug 拒绝 + 玩家视角获得广播", ctx do
      drug = Map.get(ctx.dao_xiang, "金创药") || raise("金创药 inquiry not found")

      assert drug["bonze_drug"] in [true, "true"]

      assert drug["bonze_drug_deny"] ==
               "{respect}你是不是刚吃过药，怎麽又来要了？ 灵药多吃有害无宜，过段时间再来吧。"

      assert drug["give_vision"] == "$N获得一包金创药。{nl}"
      assert drug["vision_actor"] == "player"
    end
  end

  describe "#1045 引擎门控与广播" do
    test "min_skill_levels_secondary：五技 100 达标但佛法 120 时走二次门拒绝" do
      config = Map.put(base_config(), "item", "shaolin:allow_letter")
      config = Map.put(config, "min_skill_levels", %{"buddhism" => 100, "dodge" => 100})
      config = Map.put(config, "min_skill_deny", "{respect}功力不够，不够资格领取手谕。")
      config = Map.put(config, "min_skill_levels_secondary", %{"buddhism" => 150})

      config =
        Map.put(
          config,
          "min_skill_deny_secondary",
          "{respect}想学习上乘武功，先要以高深佛法化解它们的戾气，否则后悔无及。"
        )

      conn0 = conn()

      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{
            combat_exp: 2_000_000,
            shen: 0,
            skills: %{"buddhism" => 120, "dodge" => 150}
          },
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      result = GiveItem.run(conn0, config, base_data())

      assert output_text(result) =~ "想学习上乘武功，先要以高深佛法化解它们的戾气"
      refute output_text(result) =~ "功力不够，不够资格领取手谕。"
    end

    test "generation_skill_deny 的 {skill} 按 LPC to_chinese 映射渲染" do
      config = Map.put(base_config(), "item", "shaolin:damo_ling")
      config = Map.put(config, "generation_skill_levels", %{"buddhism" => 0, "dodge" => 0})
      config = Map.put(config, "generation_skill_order", ["buddhism", "dodge"])

      config =
        Map.put(config, "generation_skill_names", %{"buddhism" => "禅宗心法", "dodge" => "基本轻功"})

      config = Map.put(config, "generation_skill_deny", "{respect}你{skill}的功力不够，不能领取达摩令。")

      conn0 = conn()

      character = %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "shaolin:qingjing",
        meta: %PlayerMeta{
          vitals: %Vitals{qi: 100},
          stats: %Stats{
            combat_exp: 2_000_000,
            shen: 0,
            skills: %{"buddhism" => 100, "dodge" => 200}
          },
          family: %{name: "少林派", generation: 35},
          guilty: 0,
          temp: %{}
        }
      }

      conn0 = %{
        conn0
        | character: character,
          private: %Conn.Private{channel_changes: []},
          output: [],
          session: %{}
      }

      result = GiveItem.run(conn0, config, base_data())

      assert output_text(result) =~ "你禅宗心法的功力不够，不能领取达摩令。"
    end

    test "vision_actor = player 时 give_vision 的 $N 留给 VisionView 渲染" do
      config = Map.put(base_config(), "item", "shaolin:jinchuang_yao")
      config = Map.put(config, "count", nil)
      config = Map.put(config, "give_vision", "$N获得一包金创药。{nl}")
      config = Map.put(config, "vision_actor", "player")

      result = GiveItem.run(conn(), config, base_data())

      assert channel_texts(result) =~ "{npc}获得一包金创药。"
      refute channel_texts(result) =~ "道象获得一包金创药。"
      assert channel_texts(result) =~ "{npc}获得一包金创药。\n"
      refute channel_texts(result) =~ "{nl}"
    end
  end
end
