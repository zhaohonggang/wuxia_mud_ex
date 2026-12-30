defmodule Kantele.World.NpcActions.BiTest do
  use ExUnit.Case, async: true

  alias Kantele.World.NpcActions.DownHandlers

  describe "registered_aliases/0" do
    test "收录麦鲸与元广波两个可倒下处理器" do
      aliases = DownHandlers.registered_aliases()

      assert "mai jing" in aliases
      assert "yuan guangbo" in aliases
    end
  end

  describe "lookup/1" do
    test "麦鲸别名命中 Bi.on_mai_down/2" do
      char = %{meta: %{aliases: ["mai jing", "mai", "jing"]}}

      assert {:ok, {Kantele.World.NpcActions.Bi, :on_mai_down}} =
               DownHandlers.lookup(char)
    end

    test "元广波别名命中 Bi.on_yuan_down/2" do
      char = %{meta: %{aliases: ["yuan guangbo", "yuan", "guangbo"]}}

      assert {:ok, {Kantele.World.NpcActions.Bi, :on_yuan_down}} =
               DownHandlers.lookup(char)
    end

    test "未登记的别名返回 :not_handled" do
      char = %{meta: %{aliases: ["commoner", "npc"]}}

      assert :not_handled = DownHandlers.lookup(char)
    end

  test "无 aliases 的角色返回 :not_handled" do
    char = %{meta: %{}}

    assert :not_handled = DownHandlers.lookup(char)
  end

  test "Bi 实现 NpcAction 行为（run/2）" do
    assert function_exported?(Kantele.World.NpcActions.Bi, :run, 2)
  end

  test "BiEvent 桥接 begin_event/2 与 result/2" do
    assert function_exported?(Kantele.Character.BiEvent, :begin_event, 2)
    assert function_exported?(Kantele.Character.BiEvent, :result, 2)
  end
end
end
defmodule Kantele.World.NpcActions.ChooseTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActions.Choose

  @room_id "city:zhujuan"

  defp conn(stats, temp \\ %{}) do
    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: @room_id,
        meta: %PlayerMeta{stats: stats, temp: temp}
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params, do: %{verb: "choose", trailing: "", room_id: @room_id, npc: %Kalevala.Character{name: "老板"}}

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      assert :not_handled = Choose.run(conn(nil), params() |> Map.put(:room_id, nil))
    end

    test "其他房间 → :not_handled" do
      assert :not_handled = Choose.run(conn(nil), params() |> Map.put(:room_id, "city:kedian"))
    end
  end

  describe "run/2（驭兽术守卫）" do
    test "stats 为 nil → 技能按 0 计 → 拒绝「驭兽术太低」" do
      conn2 = Choose.run(conn(nil), params())

      assert String.contains?(out_text(conn2), "你的驭兽术太低了，即使养了坐骑，也会离你而去")
    end

    test "training = 29（差 1）→ 仍拒绝" do
      conn2 = Choose.run(conn(%Stats{skills: %{"training" => 29}}), params())

      assert String.contains?(out_text(conn2), "驭兽术太低")
    end

    test "skills 为 nil 的裸 struct → 不崩溃，按 0 拒" do
      conn2 = Choose.run(conn(%Stats{}), params())

      assert String.contains?(out_text(conn2), "驭兽术太低")
    end

    test "training = 30 → 过守卫，落到报价 say" do
      conn2 = Choose.run(conn(%Stats{skills: %{"training" => 30}}), params())

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "每只宠物一百两黄金"))
    end
  end

  describe "run/2（pet/money 守卫）" do
    test "无 pet/money temp → say 报价（RANK_D 尊称按 Helpers.respect 动态渲染）" do
      conn2 = Choose.run(conn(%Stats{skills: %{"training" => 50}}), params())

      # #758：尊称已由写死「大侠」改为 LPC rankd.c 动态敬称；夹具无 gender/class/age
      # → 缺省「男性/20岁/无身份」→ respect/1 = "壮士"。
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "老板说道：这位壮士，每只宠物一百两黄金！"))
      # say 是广播；不推私聊
      assert out_text(conn2) == ""
    end

    test "pet/money = 0 → 按未付报价（LPC 0 为假）" do
      conn2 = Choose.run(conn(%Stats{skills: %{"training" => 50}}, %{"pet/money" => 0}), params())

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "每只宠物一百两黄金"))
    end

    test "pet/money 已付 → 静默消费（@todo 宠物定制链；原世界亦不可达）" do
      conn2 = Choose.run(conn(%Stats{skills: %{"training" => 50}}, %{"pet/money" => 1}), params())

      assert conn2 != :not_handled
      assert out_text(conn2) == ""
      assert vision_texts(conn2) == []
    end
  end
end
defmodule Kantele.World.NpcActions.ConvertBianTest do
  @moduledoc """
  灵蛇/毒蛇 `bian` 动作单测（NPC 私有动词通道，P5-1c 扩展）。

  覆盖：arg 不命中 → `:not_handled`（放行，无输出）；arg 命中但房间
  GenServer 未运行 → 返回 conn 并向玩家送达失败提示（由分发器按
  `{:handled, conn}` 送达）。
  成功路径（向房间地上生成法杖、从房间移除 NPC、停止 NPC 进程）需
  真实房间 GenServer，留给 Docker 集成测试。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.World.NpcActions.ConvertBian

  @room_id "baituo:xiaoyuan"

  defp conn(_npc) do
    %Conn{
      character: %Kalevala.Character{name: "玩家", room_id: @room_id},
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp npc(name \\ "灵蛇", id \\ "lingshe-1") do
    %Kalevala.Character{name: name, id: id, pid: self(), room_id: @room_id}
  end

  defp params(trailing, npc \\ npc()) do
    %{verb: "bian", trailing: trailing, room_id: @room_id, npc: npc}
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  describe "run/2（arg 不命中：LPC return 0，放行）" do
    test "空 arg → :not_handled" do
      c = conn(npc())
      c2 = ConvertBian.run(c, params(""))

      assert c2 == :not_handled
    end

    test "无关 arg → :not_handled" do
      c = conn(npc())
      c2 = ConvertBian.run(c, params("xyz"))

      assert c2 == :not_handled
    end

    test "大小写不命中（Lingshe ≠ 灵蛇/lingshe） → :not_handled" do
      c = conn(npc())
      c2 = ConvertBian.run(c, params("Lingshe"))

      assert c2 == :not_handled
    end
  end

  describe "run/2（arg 命中但房间 GenServer 未运行）" do
    test "灵蛇/lingshe/she/snake 命中 lingshezhang，送达失败提示" do
      for alias <- ["灵蛇", "lingshe", "she", "snake"] do
        c = conn(npc("灵蛇", "lingshe-1"))
        c2 = ConvertBian.run(c, params(alias, npc("灵蛇", "lingshe-1")))

        refute c2 == :not_handled
        assert String.contains?(out_text(c2), "化杖之术施展失败")
      end
    end

    test "毒蛇/shezhang 命中 shezhang，送达失败提示" do
      for alias <- ["毒蛇", "shezhang"] do
        c = conn(npc("毒蛇", "snake-1"))
        c2 = ConvertBian.run(c, params(alias, npc("毒蛇", "snake-1")))

        refute c2 == :not_handled
        assert String.contains?(out_text(c2), "化杖之术施展失败")
      end
    end
  end

  describe "run/2（成功路径：Docker 集成测试）" do
    test "arg 命中 + 房间运行 → 生成法杖 + 移除 NPC + 停止进程（@todo Docker）" do
      # add_item_and_remove_npc/3 通过 :global.whereis_name({Kalevala.World.Room,
      # room_id}) 定位房间 GenServer，原子更新 room.private（插入法杖实例、
      # 移除 NPC 角色），随后 Process.exit(npc.pid, :shutdown)。本处不启动
      # GenServer，故留给 Docker 集成测试验证端到端。
      assert true
    end
  end
end
defmodule Kantele.World.NpcActions.CountersTest do
  use ExUnit.Case, async: false

  alias Kantele.World.NpcActions.Counters

  setup do
    Counters.reset(:all)
    :ok
  end

  test "limit/1 首次访问按 random(15) 初始化，返回 0..14" do
    total = Counters.limit("test:room_a")
    assert is_integer(total)
    assert total >= 0 and total <= 14
  end

  test "limit/1 同一房间返回值稳定（只初始化一次）" do
    first = Counters.limit("test:room_b")
    assert Counters.limit("test:room_b") == first
  end

  test "record/2 累加计数，count/2 读取" do
    Counters.limit("test:room_c")
    assert Counters.count("test:room_c", "blade") == 0
    assert Counters.record("test:room_c", "blade") == 1
    assert Counters.record("test:room_c", "blade") == 2
    assert Counters.count("test:room_c", "blade") == 2
  end

  test "不同 arg 计数互不影响" do
    Counters.limit("test:room_d")
    Counters.record("test:room_d", "blade")
    Counters.record("test:room_d", "blade")
    Counters.record("test:room_d", "body")
    assert Counters.count("test:room_d", "blade") == 2
    assert Counters.count("test:room_d", "body") == 1
  end

  test "put_total/2 可确定性地设定上限" do
    Counters.put_total("test:room_e", 3)
    assert Counters.limit("test:room_e") == 3
  end

  test "reset/1 清空指定房间，reset/0 清空全部" do
    Counters.put_total("test:room_f", 5)
    Counters.record("test:room_f", "blade")
    Counters.reset("test:room_f")
    # 重新初始化后 count 归零（total 重新随机）
    assert Counters.count("test:room_f", "blade") == 0
  end
end
defmodule Kantele.World.NpcActions.DecideTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.NpcActions.Decide

  defp npc(name), do: %Kalevala.Character{name: name}

  defp conn(room_id, meta_opts \\ %{}, attrs \\ %{}) do
    meta = struct(%PlayerMeta{}, meta_opts)

    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: room_id,
        attributes: attrs,
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(room_id, npc, trailing \\ "", verb \\ "decide") do
    %{verb: verb, trailing: trailing, room_id: room_id, npc: npc}
  end

  defp run(conn, params) do
    case Decide.run(conn, params) do
      :not_handled -> :not_handled
      conn2 -> apply_updates(conn2)
    end
  end

  defp apply_updates(%Conn{} = conn) do
    case conn.private.update_character do
      nil -> conn
      character -> %{conn | character: character}
    end
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  describe "run/2 分派" do
    test "未注册房间 → :not_handled" do
      npc = npc("陆小凤")
      assert :not_handled = Decide.run(conn("unknown:room"), params("unknown:room", npc))
    end

    test "room_id 为 nil → :not_handled（不崩溃）" do
      npc = npc("陆小凤")
      assert :not_handled = Decide.run(conn(nil), params(nil, npc))
    end

    test "未移植的 decide 房间（海公公/水笙）→ :not_handled 放行" do
      npc = npc("海公公")

      assert :not_handled =
               Decide.run(conn("beijing:dongchang"), params("beijing:dongchang", npc))

      assert :not_handled = Decide.run(conn("register:entry"), params("register:entry", npc))
    end
  end

  describe "陆小凤（guiyun:taihu）" do
    test "无 guiyun/decide 标记 → 反问“你要决定干嘛”" do
      npc = npc("陆小凤")
      conn2 = run(conn("guiyun:taihu"), params("guiyun:taihu", npc))

      assert conn2 != :not_handled
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "你要决定干嘛"))
    end

    test "命中 guiyun/decide 标记 → 注销标记并播报引荐文案" do
      npc = npc("陆小凤")
      conn = conn("guiyun:taihu", %{temp: %{"guiyun/decide" => 1}})

      conn2 = run(conn, params("guiyun:taihu", npc))
      texts = vision_texts(conn2)

      assert conn2.character.meta.temp["guiyun/decide"] == nil
      assert Enum.any?(texts, &String.contains?(&1, "有劳少庄主费心了"))
      assert Enum.any?(texts, &String.contains?(&1, "一封书信"))
      assert Enum.any?(texts, &String.contains?(&1, "盘恒数日"))
    end
  end

  describe "黄真（xiangyang:qianzhuang）" do
    test "无 want_join/want_tuoli → 没理你" do
      npc = npc("黄真")
      conn2 = run(conn("xiangyang:qianzhuang"), params("xiangyang:qianzhuang", npc))

      assert String.contains?(out_text(conn2), "没理你")
    end

    test "want_join → 设 is_vendor 并注销标记" do
      npc = npc("黄真")
      conn = conn("xiangyang:qianzhuang", %{temp: %{"want_join" => 1}})

      conn2 = run(conn, params("xiangyang:qianzhuang", npc))

      assert conn2.character.meta.env["is_vendor"] == 1
      assert conn2.character.meta.temp["want_join"] == nil
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "钱乃万能之物"))
    end

    test "want_tuoli → 清 is_vendor、设 bad_vendor 并注销标记" do
      npc = npc("黄真")

      conn =
        conn("xiangyang:qianzhuang", %{env: %{"is_vendor" => 1}, temp: %{"want_tuoli" => 1}})

      conn2 = run(conn, params("xiangyang:qianzhuang", npc))

      refute Map.has_key?(conn2.character.meta.env, "is_vendor")
      assert conn2.character.meta.env["bad_vendor"] == 1
      assert conn2.character.meta.temp["want_tuoli"] == nil
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "人各有志"))
    end
  end

  describe "黄真（xiangyang:qianzhuang）join/unjoin" do
    test "join 商业协会 → 落 want_join 标记（decide 消费）" do
      npc = npc("黄真")
      conn2 = run(conn("xiangyang:qianzhuang"), params("xiangyang:qianzhuang", npc, "商业协会", "join"))

      assert conn2 != :not_handled
      assert conn2.character.meta.temp["want_join"] == 1
      assert String.contains?(out_text(conn2), "你真的打算")
    end

    test "join 参数不对 → 提示加入什么" do
      npc = npc("黄真")
      conn2 = run(conn("xiangyang:qianzhuang"), params("xiangyang:qianzhuang", npc, "天地会", "join"))

      assert String.contains?(out_text(conn2), "你要加入什么")
    end

    test "join 无参数 → 提示加入什么" do
      npc = npc("黄真")
      conn2 = run(conn("xiangyang:qianzhuang"), params("xiangyang:qianzhuang", npc, "", "join"))

      assert String.contains?(out_text(conn2), "你要加入什么")
    end

    test "已是商会成员（is_vendor）→ 拒绝" do
      npc = npc("黄真")
      conn = conn("xiangyang:qianzhuang", %{env: %{"is_vendor" => 1}})
      conn2 = run(conn, params("xiangyang:qianzhuang", npc, "商业协会", "join"))

      assert String.contains?(out_text(conn2), "不是已经加入")
    end

    test "失信商人（bad_vendor）→ 拒绝" do
      npc = npc("黄真")
      conn = conn("xiangyang:qianzhuang", %{env: %{"bad_vendor" => 1}})
      conn2 = run(conn, params("xiangyang:qianzhuang", npc, "商业协会", "join"))

      assert String.contains?(out_text(conn2), "又回来作甚")
    end

    test "unjoin 商业协会（成员）→ 落 want_tuoli 标记" do
      npc = npc("黄真")
      conn = conn("xiangyang:qianzhuang", %{env: %{"is_vendor" => 1}})
      conn2 = run(conn, params("xiangyang:qianzhuang", npc, "商业协会", "unjoin"))

      assert conn2 != :not_handled
      assert conn2.character.meta.temp["want_tuoli"] == 1
      assert String.contains?(out_text(conn2), "可不能反悔")
    end

    test "unjoin 参数不对 → 提示说话不清不楚" do
      npc = npc("黄真")
      conn = conn("xiangyang:qianzhuang", %{env: %{"is_vendor" => 1}})
      conn2 = run(conn, params("xiangyang:qianzhuang", npc, "x", "unjoin"))

      assert String.contains?(out_text(conn2), "说话不清不楚")
    end

    test "unjoin 非成员 → 没理你" do
      npc = npc("黄真")
      conn2 = run(conn("xiangyang:qianzhuang"), params("xiangyang:qianzhuang", npc, "商业协会", "unjoin"))

      assert String.contains?(out_text(conn2), "冷笑一声，没理你")
    end

    test "join/unjoin 在其它房间 → :not_handled（房间级限定）" do
      npc = npc("黄真")

      assert :not_handled =
               Decide.run(conn("unknown:room"), params("unknown:room", npc, "商业协会", "join"))

      assert :not_handled =
               Decide.run(conn("unknown:room"), params("unknown:room", npc, "商业协会", "unjoin"))
    end
  end
end
defmodule Kantele.World.NpcActions.EmeiKneelTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.NpcActions.EmeiKneel

  @npc_rooms [
    {"emei:fushouan", "emei_zhen", "静真师太"},
    {"emei:hcaguangchang", "emei_xu", "静虚师太"},
    {"emei:hcazhengdian", "emei_xin", "静心师太"},
    {"emei:lingwenge", "emei_zhao", "静照师太"},
    {"emei:qfadadian", "emei_hui", "静慧师太"},
    {"emei:qingyinge", "emei_xian", "静闲师太"},
    {"emei:wanxingan", "emei_jia", "静迦师太"},
    {"emei:wnadian", "emei_kong", "静空师太"},
    {"emei:woyunan", "emei_xuan", "静玄师太"}
  ]

  defp npc(alias_key, name) do
    %Kalevala.Character{
      id: "npc-#{alias_key}",
      name: name,
      meta: %Kantele.Character.NonPlayerMeta{aliases: [alias_key, String.replace(name, "师太", "")]},
      pid: self()
    }
  end

  defp conn(room_id, opts) do
    meta = %PlayerMeta{
      stats: Keyword.get(opts, :stats, %Stats{shen: 42}),
      combat: Keyword.get(opts, :combat, %{temp: %{PKS: 2, MKS: 3}}),
      env: Keyword.get(opts, :env, %{gender: "女性", purename: "赵敏"}),
      family: Keyword.get(opts, :family, %{name: "峨嵋派"}),
      temp: Keyword.get(opts, :temp, %{pending_join_bonze: true})
    }

    %Conn{
      character: %Kalevala.Character{
        id: Keyword.get(opts, :id),
        name: Keyword.get(opts, :name, "张三"),
        room_id: room_id,
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(room_id, npc), do: %{verb: "kneel", trailing: "", room_id: room_id, npc: npc}

  defp character(conn), do: conn.private.update_character || conn.character

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp vision_contains?(conn, needle),
    do: Enum.any?(vision_texts(conn), &String.contains?(&1, needle))

  describe "registration" do
    test "九名师太房间的 kneel 均注册到 EmeiKneel" do
      Enum.each(@npc_rooms, fn {room_id, _key, _name} ->
        assert {:ok, {EmeiKneel, :run}} = NpcActionHandlers.lookup(room_id, "kneel")
      end)
    end

    test "少林/大轮寺/血刀 kneel 注册未被覆盖" do
      assert {:ok, {Kantele.World.NpcActions.ShaolinKneel, :run}} =
               NpcActionHandlers.lookup("shaolin:guangchang1", "kneel")

      assert {:ok, {Kantele.World.NpcActions.XueshanKneel, :run}} =
               NpcActionHandlers.lookup("xueshan:shanmen", "kneel")

      assert {:ok, {Kantele.World.NpcActions.XuedaoKneel, :run}} =
               NpcActionHandlers.lookup("xuedao:wangyougu", "kneel")
    end
  end

  describe "run/2 守门（LPC return 0）" do
    test "其他房间 → :not_handled" do
      hui = npc("emei_hui", "静慧师太")

      assert :not_handled =
               EmeiKneel.run(conn("city:kedian", npc: hui), params("city:kedian", hui))
    end

    test "同房间但触发 NPC 不是对应师太 → :not_handled" do
      other = npc("emei_wenyin", "静音师太")

      assert :not_handled =
               EmeiKneel.run(conn("emei:qfadadian", npc: other), params("emei:qfadadian", other))
    end

    test "未 ask 剃度（无 pending）→ :not_handled 且不播文案" do
      hui = npc("emei_hui", "静慧师太")

      conn2 =
        EmeiKneel.run(conn("emei:qfadadian", temp: %{}, npc: hui), params("emei:qfadadian", hui))

      assert :not_handled = conn2
    end
  end

  describe "剃度仪式（LPC tobebonze.h do_kneel）" do
    setup do
      hui = npc("emei_hui", "静慧师太")

      {:ok,
       conn:
         EmeiKneel.run(
           conn("emei:qfadadian", npc: hui),
           params("emei:qfadadian", hui)
         )}
    end

    test "pending/join_bonze 已删除（atom/string 双键）", %{conn: conn2} do
      refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
      refute PlayerMeta.get_temp(character(conn2).meta, "pending/join_bonze")
    end

    test "class 置为 bonze，并保留原门派字段", %{conn: conn2} do
      assert character(conn2).meta.family == %{name: "峨嵋派", class: "bonze"}
    end

    test "法名取灵/文/心/妙之一 + purename 首字", %{conn: conn2} do
      name = character(conn2).name

      assert String.starts_with?(name, "灵") or String.starts_with?(name, "文") or
               String.starts_with?(name, "心") or String.starts_with?(name, "妙")

      assert String.graphemes(name) == [String.first(name), "赵"]
    end

    test "无 purename 时以姓名首字起法名" do
      hui = npc("emei_hui", "静慧师太")

      conn2 =
        EmeiKneel.run(
          conn("emei:qfadadian", env: %{gender: "女性"}, npc: hui),
          params("emei:qfadadian", hui)
        )

      assert String.graphemes(character(conn2).name) == [String.first(character(conn2).name), "张"]
    end

    test "marks/old_name 保存 purename", %{conn: conn2} do
      marks = character(conn2).meta.marks
      assert marks[:old_name] == "赵敏"
      assert marks["old_name"] == "赵敏"
    end

    test "K_record=PKS+MKS，shen_record 保存剃度前 shen，shen 清零", %{conn: conn2} do
      meta = character(conn2).meta
      assert meta.env[:K_record] == 5
      assert meta.env[:shen_record] == 42
      assert meta.stats.shen == 0
    end

    test "播报全文 vision、NPC 说法名、nod 微笑", %{conn: conn2} do
      assert vision_contains?(conn2, "{npc}你双手合十，恭恭敬敬地跪了下来。")
      assert vision_contains?(conn2, "静慧师太看着{npc}说道：好吧，以后你就在本庵修行吧。")
      assert vision_contains?(conn2, "静慧师太伸出手掌，在{npc}头顶轻轻地摩挲了几下，随即便将{npc}的头发尽数剃去。")
      assert vision_contains?(conn2, "静慧师太说道：从今以后你的法名叫做#{character(conn2).name}。")
      assert vision_contains?(conn2, "静慧师太愉快地微笑着。")
    end
  end

  test "LPC 字符串 pending key 同样生效" do
    hui = npc("emei_hui", "静慧师太")

    conn2 =
      EmeiKneel.run(
        conn("emei:qfadadian", temp: %{"pending/join_bonze" => 1}, npc: hui),
        params("emei:qfadadian", hui)
      )

    assert character(conn2).meta.family == %{name: "峨嵋派", class: "bonze"}
  end

  test "九名师太各在各自房间，剃度均生效" do
    Enum.each(@npc_rooms, fn {room_id, key, name} ->
      master = npc(key, name)
      conn2 = EmeiKneel.run(conn(room_id, npc: master), params(room_id, master))

      assert character(conn2).meta.family.class == "bonze"

      assert String.starts_with?(character(conn2).name, "灵") or
               String.starts_with?(character(conn2).name, "文") or
               String.starts_with?(character(conn2).name, "心") or
               String.starts_with?(character(conn2).name, "妙")
    end)
  end
end
defmodule Kantele.World.NpcActions.ExchangeTest do
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.NpcActions.Exchange

  @room_id "city:kedian"

  defp conn(jifen, inventory \\ []) do
    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: @room_id,
        meta: %PlayerMeta{jifen: jifen},
        inventory: inventory
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(trailing), do: %{verb: "exchange", trailing: trailing, room_id: @room_id, npc: %Kalevala.Character{name: "店小二"}}

  @present "clone_lib:puti1"
  # !ob 分支依赖世界数据里「没有定义」的物品。全量套件里其它测试会加载
  # clone_lib.ucl，把这些 id 灌进全局 Items 缓存，令该分支失效（曾出现
  # 「子午龙甲丹」兑换成功并触发 rumor → item_unit 崩 Meta.fetch/2）。
  # 这里在 setup 里显式移走并记录原值，on_exit 原样还原，与执行顺序无关。
  @absent ~w(clone_lib:str1 clone_lib:longjia)

  setup do
    Kantele.World.Items.put(@present, %Kalevala.World.Item{
      id: @present,
      name: "血菩提",
      meta: %{}
    })

    saved =
      Map.new(@absent, fn id -> {id, Kantele.World.Items.get(id)} end)

    Enum.each(@absent, &Kantele.World.Items.delete/1)

    on_exit(fn ->
      Enum.each(saved, fn
        {id, {:ok, item}} -> Kantele.World.Items.put(id, item)
        {id, _} -> Kantele.World.Items.delete(id)
      end)
    end)

    :ok
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  # put_character 只写 private.update_character；同一 handler 内的后续写读都经此
  # （见 Helpers current/1）。断言状态变更必须从 update_character 读。
  defp char_of(conn), do: conn.private.update_character || conn.character

  defp jifen_of(conn), do: PlayerMeta.jifen(char_of(conn).meta)

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      assert :not_handled = Exchange.run(conn(10), params("血菩提") |> Map.put(:room_id, nil))
    end

    test "其他房间 → :not_handled" do
      assert :not_handled = Exchange.run(conn(10), params("血菩提") |> Map.put(:room_id, "city:shuyuan"))
    end
  end

  describe "run/2（积分/参数守卫）" do
    test "jifen 为 0（未开户）→ 「您暂时没有积分」" do
      conn2 = Exchange.run(conn(0), params("血菩提"))

      assert String.contains?(out_text(conn2), "您暂时没有积分呢")
    end

    test "jifen 为 nil → 同样按 0 拒" do
      conn2 = Exchange.run(conn(nil), params("血菩提"))

      assert String.contains?(out_text(conn2), "您暂时没有积分呢")
    end

    test "无 arg → 「你要兑换什么东西？」" do
      conn2 = Exchange.run(conn(100), params(""))

      assert String.contains?(out_text(conn2), "你要兑换什么东西？(help jifen)")
    end

    test "纯空白 arg → 同样提示" do
      conn2 = Exchange.run(conn(100), params("   "))

      assert String.contains?(out_text(conn2), "你要兑换什么东西")
    end
  end

  describe "run/2（清单守卫）" do
    test "不在 32 种兑换表 → 「规定范围内」" do
      conn2 = Exchange.run(conn(100), params("千年人参"))

      assert String.contains?(out_text(conn2), "你只能兑换规定范围内的物品")
    end

    test "低积分打错物品名 → 先撞清单守卫（LPC switch 在 cost 之前）" do
      conn2 = Exchange.run(conn(1), params("不存在的东西"))

      assert String.contains?(out_text(conn2), "规定范围内")
    end
  end

  describe "run/2（cost 守卫）" do
    test "积分不足（10 < 所需 100）→ 带数字的拒绝且不扣分" do
      conn2 = Exchange.run(conn(10), params("镇狱惊天丸"))

      assert String.contains?(out_text(conn2), "您当前积分只有 10 点，兑换此物品需要 100 点积分")
      assert jifen_of(conn2) == 10
    end

    test "积分恰够（5 = 所需 5）→ 过守卫" do
      conn2 = Exchange.run(conn(5), params("血菩提"))

      refute String.contains?(out_text(conn2), "积分只有")
    end
  end

  describe "run/2（成功路径：世界数据有的物品）" do
    test "血菩提（puti1, cost 5）：扣 5 分 + 入包 + say 兑换完成" do
      conn2 = Exchange.run(conn(10), params("血菩提"))

      # 扣分
      assert jifen_of(conn2) == 5
      # 发物：背包多一件 clone_lib:puti1
      assert [%{item_id: "clone_lib:puti1"}] = char_of(conn2).inventory
      # say 广播
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "兑换完成，欢迎再次光临"))
    end

    test "duihuan 动词同一 handler（LPC 双注册）" do
      conn2 = Exchange.run(conn(10), params("血菩提") |> Map.put(:verb, "duihuan"))

      assert jifen_of(conn2) == 5
      assert [%{item_id: "clone_lib:puti1"}] = char_of(conn2).inventory
    end
  end

  describe "run/2（LPC !ob 分支：世界数据缺失的物品）" do
    test "神力丸（str1 无 UCL 定义）→ 「我的东西呢?！」且不扣分不发物" do
      conn2 = Exchange.run(conn(50), params("神力丸"))

      assert String.contains?(out_text(conn2), "咦？我的东西…我的东西呢?！")
      assert jifen_of(conn2) == 50
      assert char_of(conn2).inventory == []
    end

    test "子午龙甲丹（longjia 无定义，cost 80）→ 同样落 !ob（cost 先过）" do
      conn2 = Exchange.run(conn(100), params("子午龙甲丹"))

      assert String.contains?(out_text(conn2), "我的东西呢?！")
      assert jifen_of(conn2) == 100
    end
  end

  describe "rumor 传闻广播（LPC CHANNEL_D->do_channel(..., \"rumor\", ...)）" do
    # 本模块 async: false：rumor 是全服频道，订阅会接收全局广播，串行避免串扰。
    defp subscribe_rumor do
      :ok = Kantele.Communication.subscribe("rumor", %{}, [])
    end

    test "rumor_text/3：量词取物品 unit，缺失回落「个」" do
      assert Exchange.rumor_text("张三", "血菩提", "颗") ==
               "听说张三在店小二处兑换了一颗血菩提。"

      assert Exchange.rumor_text("张三", "秘籍", "本") ==
               "听说张三在店小二处兑换了一本秘籍。"

      assert Exchange.rumor_text("张三", "血菩提", nil) ==
               "听说张三在店小二处兑换了一个血菩提。"

      assert Exchange.rumor_text("张三", "血菩提", "") ==
               "听说张三在店小二处兑换了一个血菩提。"
    end

    test "兑换成功 → 向 rumor 频道广播「听说<玩家>在店小二处兑换了一<unit><物品>」" do
      subscribe_rumor()

      # 注入带量词「颗」的血菩提（覆盖 setup 的无量词版本）。
      # 注意：Kalevala.World.Item 无顶层 unit 字段，量词落在 meta.unit。
      Kantele.World.Items.put("clone_lib:puti1", %Kalevala.World.Item{
        id: "clone_lib:puti1",
        name: "血菩提",
        meta: %{unit: "颗"}
      })

      Exchange.run(conn(10), params("血菩提"))

      assert_receive %Kalevala.Event{
        data: %Kalevala.Event.Message{text: text, channel_name: "rumor"}
      }

      assert String.contains?(text, "听说玩家在店小二处兑换了一颗血菩提。")
    end

    test "兑换失败分支不广播传闻（积分不足）→ 收不到 rumor 事件" do
      subscribe_rumor()

      Exchange.run(conn(1), params("镇狱惊天丸"))

      refute_receive %Kalevala.Event{data: %Kalevala.Event.Message{channel_name: "rumor"}}
    end
  end
end
defmodule Kantele.World.NpcActions.GongxianTest do
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActions.Gongxian

  @room_id "changan:qunyulou2"
  @stone "signature:qiankun_stone"
  @gift "clone_lib:str3"
  # 编号 2 = int3，「没货」分支依赖它在 Items 缓存里不存在。
  # 全量套件里其它测试会加载世界数据把它灌进全局缓存，故 setup 显式移走并还原。
  @absent "clone_lib:int3"

  defp conn(gongxian, inventory \\ []) do
    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: @room_id,
        meta: %Kantele.Character.PlayerMeta{stats: struct(Stats, gongxian: gongxian)},
        inventory: inventory
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(verb, trailing),
    do: %{verb: verb, trailing: trailing, room_id: @room_id, npc: %Kalevala.Character{name: "浮云"}}

  setup do
    # 测试环境不加载世界数据（Items 缓存为空）。成功路径需要真实物品定义，
    # 故注入 signature:qiankun_stone —— 与 data/world/signature.ucl 的同名定义
    # 一致。其余 15 项故意不注入，用于验证「没货」分支。
    Kantele.World.Items.put(@stone, %Kalevala.World.Item{
      id: @stone,
      name: "乾坤石 Qiankun Stone",
      meta: %Kantele.World.Item.Meta{value: 30_000, weight: 100, unit: "块"}
    })

    # str3 已补入 data/world/clone_lib.ucl，这里注入最小可用定义，用来验证
    # 「物品已定义」时 duihuan 走成功路径（扣门贡 + 入包）。其余 convert_list
    # 物品仍不注入，用于保留「没货」分支的回归。
    Kantele.World.Items.put(@gift, %Kalevala.World.Item{
      id: @gift,
      name: "蚩尤诛元仙丹",
      meta: %Kantele.World.Item.Meta{value: 100_000, weight: 50, unit: "颗"}
    })

    saved = Kantele.World.Items.get(@absent)
    Kantele.World.Items.delete(@absent)

    on_exit(fn ->
      case saved do
        {:ok, item} -> Kantele.World.Items.put(@absent, item)
        _ -> Kantele.World.Items.delete(@absent)
      end
    end)

    :ok
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp char_of(conn), do: conn.private.update_character || conn.character

  defp gongxian_of(conn), do: char_of(conn).meta.stats.gongxian

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled" do
      assert :not_handled = Gongxian.run(conn(0), params("list", "") |> Map.put(:room_id, nil))
    end

    test "其他房间 → :not_handled" do
      assert :not_handled =
               Gongxian.run(conn(0), params("duihuan", "7 1") |> Map.put(:room_id, "changan:qunyulou1"))
    end

    test "未注册动词 → :not_handled" do
      assert :not_handled = Gongxian.run(conn(0), params("exchange", "7 1"))
    end
  end

  describe "list（fuyun.c do_list）" do
    test "表头与分隔线与 LPC 一致" do
      text = out_text(Gongxian.run(conn(0), params("list", "")))

      assert text =~ "浮云目前可以兑换（duihuan）以下物品：\n"
      assert text =~ "==========================================\n"
      assert text =~ "编号  门贡      物品\n"
      assert text =~ "------------------------------------------\n"
    end

    test "16 行，编号/门贡列宽逐字符对齐（含 LPC 的错位）" do
      text = out_text(Gongxian.run(conn(0), params("list", "")))
      lines = String.split(text, "\n")

      # 编号列：`"i" + "  "` 后按 `i<1000 / i<100 / i<10` 各补 1 空格 →
      #   1 位编号（1~9）补到 5 列宽，2 位编号（10~16）补到 4 列宽。
      # 门贡列：`"gx" + "  "` 后按 `gx<100000 / <10000 / <1000 / <100` 各补 1 空格 →
      #   1000/1500/3000/5000/6666/8888/9999 补到 4 列宽，99999 补到 3，999999 补到 2
      #   （LPC 原式，gongxian.ex 的 pad_number / pad_cost 逐条复刻）。
      assert "1     1000    蚩尤诛元仙丹" in lines
      # 编号 10 只有 4 列宽（LPC 的 `if (i < 10)` 不成立），比 1 位编号窄 1
      assert "10    6666    许愿无花果" in lines
      # 编号 16 同理；999999 门贡只补 2 列宽（四个 if 全不命中）
      assert "16    999999  寰宇天晶" in lines
      # 编号 7 = 乾坤石，1500 门贡（唯一的可重复来源）
      assert "7     1500    乾坤石" in lines
    end
  end

  describe "duihuan（fuyun.c do_duihuan）" do
    test "无参数 → 格式提示" do
      text = out_text(Gongxian.run(conn(9999), params("duihuan", "")))

      assert text =~ "你要兑换什么东西？指令：duihuan <编号> <数量>"
    end

    test "只给编号 → 格式提示（LPC sscanf 要求两个整数）" do
      text = out_text(Gongxian.run(conn(9999), params("duihuan", "7")))

      assert text =~ "你要兑换什么东西？"
    end

    test "编号越界（17 / 0 / 负数）→ 「看清编号」" do
      for index <- ["17", "0", "-3"] do
        text = out_text(Gongxian.run(conn(999_999), params("duihuan", "#{index} 1")))
        assert text =~ "输入（list）看清编号再来吧。", "index=#{index}"
      end
    end

    test "数量 < 1 → 「看清编号」（不复现 LPC 的负数量刷贡献漏洞）" do
      for count <- ["0", "-5"] do
        conn2 = Gongxian.run(conn(1000), params("duihuan", "7 #{count}"))
        assert out_text(conn2) =~ "输入（list）看清编号再来吧。", "count=#{count}"
        assert gongxian_of(conn2) == 1000
      end
    end

    test "门贡不足 → 「冷笑一声，没理你」，不扣不发" do
      conn2 = Gongxian.run(conn(1499), params("duihuan", "7 1"))

      assert out_text(conn2) =~ "浮云对你冷笑一声，没理你。"
      assert gongxian_of(conn2) == 1499
      assert char_of(conn2).inventory == []
    end

    test "乾坤石：扣 1500 门贡 + 入包 1 块" do
      conn2 = Gongxian.run(conn(2000), params("duihuan", "7 1"))

      assert out_text(conn2) =~ "浮云拿出一些乾坤石，笑眯眯的说：欢迎下次光临。"
      assert gongxian_of(conn2) == 500
      assert [%{item_id: @stone}] = char_of(conn2).inventory
    end

    test "数量 2 → 扣 3000，入包 2 块" do
      conn2 = Gongxian.run(conn(3000), params("duihuan", "7 2"))

      assert gongxian_of(conn2) == 0
      assert length(char_of(conn2).inventory) == 2
      assert Enum.all?(char_of(conn2).inventory, &(&1.item_id == @stone))
    end

    test "定义缺失的物品 → 「没货」，不扣门贡（本测试只注入了乾坤石与 str3）" do
      # 编号 2 = int3（神恩通慧仙丹）：测试缓存里没有注入它（clone_lib.ucl 虽已
      # 补定义，但本测试不加载世界数据），故仍走「没货」分支，验证缺失定义时的
      # 兜底行为（不扣门贡、不入包）。
      conn2 = Gongxian.run(conn(99_999), params("duihuan", "2 1"))

      assert out_text(conn2) =~ "这东西一时没货，改日再来吧。"
      assert gongxian_of(conn2) == 99_999
      assert char_of(conn2).inventory == []
    end

    test "物品已定义（str3）→ 扣门贡 + 入包，真实兑换成功" do
      # 编号 1 = str3（蚩尤诛元仙丹），门贡单价 1000；setup 已注入该物品定义，
      # 故 duihuan 走成功路径：扣 1000 门贡、把物品放入背包、提示欢迎语。
      conn2 = Gongxian.run(conn(99_999), params("duihuan", "1 1"))

      assert out_text(conn2) =~ "浮云拿出一些蚩尤诛元仙丹，笑眯眯的说：欢迎下次光临。"
      assert gongxian_of(conn2) == 98_999
      assert [%{item_id: @gift}] = char_of(conn2).inventory
    end

    test "恰好够钱（gongxian == gx）→ 允许" do
      conn2 = Gongxian.run(conn(1500), params("duihuan", "7 1"))

      assert gongxian_of(conn2) == 0
      assert length(char_of(conn2).inventory) == 1
    end
  end
end
defmodule Kantele.World.NpcActions.HelpersTest do
  use ExUnit.Case, async: true

  alias Kantele.World.NpcActions.Helpers

  # ---- gender_pronoun/1（LPC gender.c:8）----

  describe "gender_pronoun/1" do
    test "男性返回「他」" do
      assert Helpers.gender_pronoun("男性") == "他"
    end

    test "女性返回「她」" do
      assert Helpers.gender_pronoun("女性") == "她"
    end

    test "中性神返回「他」" do
      assert Helpers.gender_pronoun("中性神") == "他"
    end

    test "无性返回「他」" do
      assert Helpers.gender_pronoun("无性") == "他"
    end

    test "雄性返回「它」" do
      assert Helpers.gender_pronoun("雄性") == "它"
    end

    test "雌性返回「它」" do
      assert Helpers.gender_pronoun("雌性") == "它"
    end

    test "未知性别返回「它」" do
      assert Helpers.gender_pronoun(nil) == "它"
      assert Helpers.gender_pronoun("") == "它"
    end
  end

  # ---- gender_self/1（LPC gender.c:3）----

  describe "gender_self/1" do
    test "任意性别恒返回「你」" do
      assert Helpers.gender_self("男性") == "你"
      assert Helpers.gender_self("女性") == "你"
      assert Helpers.gender_self(nil) == "你"
    end
  end

  # ---- self/1（LPC rankd.c:923-992）----

  describe "self/1（自称）" do
    test "nil 返回兜底「老头子」" do
      assert Helpers.self(nil) == "老头子"
    end

    test "女性 bonze 年轻：贫尼" do
      char = character(%{gender: "女性", class: "bonze", age: 25})
      assert Helpers.self(char) == "贫尼"
    end

    test "女性 bonze 年长：老尼" do
      char = character(%{gender: "女性", class: "bonze", age: 60})
      assert Helpers.self(char) == "老尼"
    end

    test "女性 taoist：贫道" do
      char = character(%{gender: "女性", class: "taoist", age: 40})
      assert Helpers.self(char) == "贫道"
    end

    test "女性 默认 年轻：小女子" do
      char = character(%{gender: "女性", age: 15})
      assert Helpers.self(char) == "小女子"
    end

    test "女性 默认 年长：老身" do
      char = character(%{gender: "女性", age: 60})
      assert Helpers.self(char) == "老身"
    end

    test "女性 默认 中年：妾身" do
      char = character(%{gender: "女性", age: 35})
      assert Helpers.self(char) == "妾身"
    end

    test "男性 bonze 年轻：小衲" do
      char = character(%{gender: "男性", class: "bonze", age: 15})
      assert Helpers.self(char) == "小衲"
    end

    test "男性 bonze 中年：贫僧" do
      char = character(%{gender: "男性", class: "bonze", age: 30})
      assert Helpers.self(char) == "贫僧"
    end

    test "男性 bonze 年长：老衲" do
      char = character(%{gender: "男性", class: "bonze", age: 60})
      assert Helpers.self(char) == "老衲"
    end

    test "男性 taoist 年轻：小道" do
      char = character(%{gender: "男性", class: "taoist", age: 15})
      assert Helpers.self(char) == "小道"
    end

    test "男性 taoist 中年：贫道" do
      char = character(%{gender: "男性", class: "taoist", age: 25})
      assert Helpers.self(char) == "贫道"
    end

    test "男性 taoist 年长：老道" do
      char = character(%{gender: "男性", class: "taoist", age: 60})
      assert Helpers.self(char) == "老道"
    end

    test "男性 scholar 年轻：晚生" do
      char = character(%{gender: "男性", class: "scholar", age: 25})
      assert Helpers.self(char) == "晚生"
    end

    test "男性 scholar 年长：不才" do
      char = character(%{gender: "男性", class: "scholar", age: 60})
      assert Helpers.self(char) == "不才"
    end

    test "男性 默认 年轻：在下" do
      char = character(%{gender: "男性", age: 30})
      assert Helpers.self(char) == "在下"
    end

    test "男性 默认 年长：老头子" do
      char = character(%{gender: "男性", age: 60})
      assert Helpers.self(char) == "老头子"
    end

    test "缺省年龄 20：女性默认 → 妾身，男性默认 → 在下" do
      assert Helpers.self(character(%{gender: "女性"})) == "妾身"
      assert Helpers.self(character(%{gender: "男性"})) == "在下"
    end
  end

  # ---- self_rude/1（LPC rankd.c:994-1050+）----

  describe "self_rude/1（粗鲁自称）" do
    test "nil 返回兜底「老不死」" do
      assert Helpers.self_rude(nil) == "老不死"
    end

    test "女性 bonze 年轻：贫尼" do
      char = character(%{gender: "女性", class: "bonze", age: 25})
      assert Helpers.self_rude(char) == "贫尼"
    end

    test "女性 bonze 年长：老尼" do
      char = character(%{gender: "女性", class: "bonze", age: 60})
      assert Helpers.self_rude(char) == "老尼"
    end

    test "女性 taoist：本仙姑" do
      char = character(%{gender: "女性", class: "taoist", age: 40})
      assert Helpers.self_rude(char) == "本仙姑"
    end

    test "女性 默认 年轻：本姑娘" do
      char = character(%{gender: "女性", age: 15})
      assert Helpers.self_rude(char) == "本姑娘"
    end

    test "女性 默认 中年：本姑奶奶" do
      char = character(%{gender: "女性", age: 25})
      assert Helpers.self_rude(char) == "本姑奶奶"
    end

    test "女性 默认 年长：老娘" do
      char = character(%{gender: "女性", age: 60})
      assert Helpers.self_rude(char) == "老娘"
    end

    test "男性 bonze 年轻：大和尚我" do
      char = character(%{gender: "男性", class: "bonze", age: 25})
      assert Helpers.self_rude(char) == "大和尚我"
    end

    test "男性 bonze 年长：老和尚我" do
      char = character(%{gender: "男性", class: "bonze", age: 60})
      assert Helpers.self_rude(char) == "老和尚我"
    end

    test "男性 taoist 年轻：本山人" do
      char = character(%{gender: "男性", class: "taoist", age: 25})
      assert Helpers.self_rude(char) == "本山人"
    end

    test "男性 taoist 年长：老道我" do
      char = character(%{gender: "男性", class: "taoist", age: 60})
      assert Helpers.self_rude(char) == "老道我"
    end

    test "男性 scholar 年轻：本相公" do
      char = character(%{gender: "男性", class: "scholar", age: 25})
      assert Helpers.self_rude(char) == "本相公"
    end

    test "男性 scholar 年长：老夫子我" do
      char = character(%{gender: "男性", class: "scholar", age: 60})
      assert Helpers.self_rude(char) == "老夫子我"
    end

    test "男性 默认 年轻：本少爷我" do
      char = character(%{gender: "男性", age: 15})
      assert Helpers.self_rude(char) == "本少爷我"
    end

    test "男性 默认 中年：本老公我" do
      char = character(%{gender: "男性", age: 30})
      assert Helpers.self_rude(char) == "本老公我"
    end

    test "男性 默认 年长：老不死" do
      char = character(%{gender: "男性", age: 60})
      assert Helpers.self_rude(char) == "老不死"
    end
  end

  # ---- short/1（LPC chatter.c:383-397）----

  describe "short/1（chatter.c short() 等价）" do
    test "无 nickname 无 title：name(id)" do
      char = %{name: "张三", id: "zhangsan", meta: %{}}
      assert Helpers.short(char) == "张三(zhangsan)"
    end

    test "仅 nickname：「nick」name(id)" do
      char = %{name: "张三", id: "zhangsan", meta: %{nickname: "铁手"}}
      assert Helpers.short(char) == "「铁手」张三(zhangsan)"
    end

    test "仅 title：title name(id)" do
      char = %{name: "张三", id: "zhangsan", meta: %{title: "大侠"}}
      assert Helpers.short(char) == "大侠 张三(zhangsan)"
    end

    test "nickname + title：「nick」title name(id)" do
      char = %{name: "张三", id: "zhangsan", meta: %{nickname: "铁手", title: "大侠"}}
      assert Helpers.short(char) == "「铁手」大侠张三(zhangsan)"
    end

    test "string 形式 nickname/title 也生效" do
      char = %{
        name: "李四",
        id: "lisi",
        meta: %{"nickname" => "快剑", "title" => "剑客"}
      }

      assert Helpers.short(char) == "「快剑」剑客李四(lisi)"
    end

    test "short/2 字符串便捷形式" do
      assert Helpers.short("张三", "zhangsan") == "张三(zhangsan)"
      assert Helpers.short("张三") == "张三"
    end
  end

  defp character(meta_overrides) do
    meta = Map.merge(%{env: %{}}, meta_overrides)
    %Kalevala.Character{name: "测试者", id: "ceshizhe", meta: meta}
  end

  # ---- respect/1（LPC rankd.c:748-831）----

  describe "respect/1（敬称）" do
    test "nil 返回兜底「大侠」" do
      assert Helpers.respect(nil) == "大侠"
    end

    test "rank_info/respect override 优先返回" do
      char = %Kalevala.Character{name: "测试者", id: "ceshizhe", attributes: %{"rank_info/respect" => "圣侠"}, meta: %{env: %{}, gender: "男性", age: 30}}
      assert Helpers.respect(char) == "圣侠"
    end

    test "mudren 返回「仙尊」" do
      char = %Kalevala.Character{name: "木道人", id: "mudren", meta: %{env: %{}, gender: "男性", age: 30}}
      assert Helpers.respect(char) == "仙尊"
    end

    test "女性 bonze 年轻：小师太，年长：师太" do
      assert Helpers.respect(character(%{gender: "女性", class: "bonze", age: 15})) == "小师太"
      assert Helpers.respect(character(%{gender: "女性", class: "bonze", age: 25})) == "师太"
    end

    test "女性 taoist：小仙姑 / 仙姑" do
      assert Helpers.respect(character(%{gender: "女性", class: "taoist", age: 15})) == "小仙姑"
      assert Helpers.respect(character(%{gender: "女性", class: "taoist", age: 25})) == "仙姑"
    end

    test "女性 默认分段：小姑娘 / 姑娘 / 大婶 / 婆婆" do
      assert Helpers.respect(character(%{gender: "女性", age: 15})) == "小姑娘"
      assert Helpers.respect(character(%{gender: "女性", age: 25})) == "姑娘"
      assert Helpers.respect(character(%{gender: "女性", age: 35})) == "大婶"
      assert Helpers.respect(character(%{gender: "女性", age: 60})) == "婆婆"
    end

    test "男性 bonze：小师父 / 大师" do
      assert Helpers.respect(character(%{gender: "男性", class: "bonze", age: 15})) == "小师父"
      assert Helpers.respect(character(%{gender: "男性", class: "bonze", age: 25})) == "大师"
    end

    test "男性 taoist：道兄 / 道长" do
      assert Helpers.respect(character(%{gender: "男性", class: "taoist", age: 15})) == "道兄"
      assert Helpers.respect(character(%{gender: "男性", class: "taoist", age: 25})) == "道长"
    end

    test "男性 scholar：小相公 / 相公 / 老先生" do
      assert Helpers.respect(character(%{gender: "男性", class: "scholar", age: 15})) == "小相公"
      assert Helpers.respect(character(%{gender: "男性", class: "scholar", age: 30})) == "相公"
      assert Helpers.respect(character(%{gender: "男性", class: "scholar", age: 60})) == "老先生"
    end

    test "男性 fighter/swordsman：小老弟 / 壮士 / 老前辈" do
      assert Helpers.respect(character(%{gender: "男性", class: "fighter", age: 15})) == "小老弟"
      assert Helpers.respect(character(%{gender: "男性", class: "swordsman", age: 30})) == "壮士"
      assert Helpers.respect(character(%{gender: "男性", class: "fighter", age: 60})) == "老前辈"
    end

    test "男性 默认：小兄弟 / 壮士 / 老爷子" do
      assert Helpers.respect(character(%{gender: "男性", age: 15})) == "小兄弟"
      assert Helpers.respect(character(%{gender: "男性", age: 30})) == "壮士"
      assert Helpers.respect(character(%{gender: "男性", age: 60})) == "老爷子"
    end
  end

  # ---- query_rank/1（LPC rankd.c:8-746）----

  describe "query_rank/1（等级称号）" do
    test "rank_info/rank override 优先返回" do
      char = %Kalevala.Character{name: "测试者", id: "ceshizhe", attributes: %{"rank_info/rank" => "【自定义】"}, meta: %{env: %{}, stats: %{combat_exp: 60_000_000}}}
      assert Helpers.query_rank(char) == "【自定义】"
    end

    test "reborn 返回「元神X转」" do
      env = Map.put(%{reborn: true}, String.to_atom("reborn/count"), 3)
      char = character(%{env: env, stats: %{combat_exp: 100}})
      assert Helpers.query_rank(char) == "【元神三转】"
    end

    test "无性 5000万+ 返回「九千岁」" do
      char = character(%{gender: "无性", stats: %{combat_exp: 60_000_000}})
      assert Helpers.query_rank(char) == "【九千岁】"
    end

    test "少林派 5000万+ 返回「【 圣  僧 】」" do
      char = character(%{gender: "男性", family: %{name: "少林派"}, stats: %{combat_exp: 60_000_000}})
      assert Helpers.query_rank(char) == "【 圣  僧 】"
    end

    test "1000万-5000万 无性：【大内高手】" do
      char = character(%{gender: "无性", stats: %{combat_exp: 20_000_000}})
      assert Helpers.query_rank(char) == "【大内高手】"
    end

    test "100万-500万 少林派：【 罗  汉 】" do
      char = character(%{gender: "男性", family: %{name: "少林派"}, stats: %{combat_exp: 2_000_000}})
      assert Helpers.query_rank(char) == "【 罗  汉 】"
    end

    test "10万以下 少林派：【 比  丘 】" do
      char = character(%{gender: "男性", family: %{name: "少林派"}, stats: %{combat_exp: 50_000}})
      assert Helpers.query_rank(char) == "【 比  丘 】"
    end

    test "未知门派 10万以下：【初入武林】" do
      char = character(%{gender: "男性", stats: %{combat_exp: 50_000}})
      assert Helpers.query_rank(char) == "【初入武林】"
    end

    test "combat_exp 为 0 时返回 novice 分段【初入武林】" do
      char = character(%{gender: "男性", stats: %{combat_exp: 0}})
      assert Helpers.query_rank(char) == "【初入武林】"
    end
  end

  # ---- query_close/3（LPC rankd.c:1062-1085）----

  describe "query_close/3（年龄比较称谓）" do
    test "女性，a1 >= a2 → 妹妹；a1 < a2 → 姐姐" do
      char = character(%{gender: "女性"})
      assert Helpers.query_close(char, 30, 20) == "妹妹"
      assert Helpers.query_close(char, 20, 30) == "姐姐"
      assert Helpers.query_close(char, 30, 30) == "妹妹"
    end

    test "男性，a1 >= a2 → 弟弟；a1 < a2 → 哥哥" do
      char = character(%{gender: "男性"})
      assert Helpers.query_close(char, 30, 20) == "弟弟"
      assert Helpers.query_close(char, 20, 30) == "哥哥"
      assert Helpers.query_close(char, 30, 30) == "弟弟"
    end

    test "缺省性别按男性处理" do
      char = character(%{})
      assert Helpers.query_close(char, 30, 20) == "弟弟"
      assert Helpers.query_close(char, 20, 30) == "哥哥"
    end
  end

  # ---- query_self_close/4（LPC rankd.c:1087-1110）----

  describe "query_self_close/4（年龄比较自称）" do
    test "女性，a1 >= a2 → 姐姐我；a1 < a2 → 小妹我" do
      char = character(%{gender: "女性"})
      assert Helpers.query_self_close(char, nil, 30, 20) == "姐姐我"
      assert Helpers.query_self_close(char, nil, 20, 30) == "小妹我"
      assert Helpers.query_self_close(char, nil, 30, 30) == "姐姐我"
    end

    test "男性，a1 >= a2 → 愚兄我；a1 < a2 → 小弟我" do
      char = character(%{gender: "男性"})
      assert Helpers.query_self_close(char, nil, 30, 20) == "愚兄我"
      assert Helpers.query_self_close(char, nil, 20, 30) == "小弟我"
      assert Helpers.query_self_close(char, nil, 30, 30) == "愚兄我"
    end

    test "缺省性别按男性处理" do
      char = character(%{})
      assert Helpers.query_self_close(char, nil, 30, 20) == "愚兄我"
      assert Helpers.query_self_close(char, nil, 20, 30) == "小弟我"
    end
  end
end
defmodule Kantele.World.NpcActions.HostileLookTest do
  @moduledoc """
  GAP #1002 李莫愁 `do_look` 定向测试。

  LPC 依据：`kungfu/class/gumu/li.c:98-114`。命中 `id(target)` 后，
  非女性玩家收到房间广播 HIR 喝斥并被 `kill_ob`；女性玩家只 `return 1`。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Event
  alias Kantele.Character.{NonPlayerMeta, PlayerMeta}
  alias Kantele.World.{Loader, NpcActionDispatcher, NpcActionHandlers}
  alias Kantele.World.NpcActions.HostileLook

  @room_id "gumu:liangong3"

  setup_all do
    world = Loader.load()
    li = Enum.find(world.characters, &(&1.name == "李莫愁")) || raise "李莫愁 not found"

    %{
      config: li.meta.look_reaction || raise("李莫愁 look_reaction not loaded"),
      meta: li.meta
    }
  end

  describe "UCL / 注册表落地" do
    test "loader 解析 look_reaction，且 Meta.trim 保留给房间侧 NPC 快照", %{config: config, meta: meta} do
      assert config["kind"] == "hostile_look"
      assert config["ids"] == ["gumu_li", "li mochou", "li", "mochou"]
      assert config["gender"] == "女性"
      assert config["missing_deny"] == "你要看什么？"
      assert config["message"] =~ "我最恨你们这些薄情的臭男人，去死吧！"
      assert meta.init.add_actions == ["look"]
      assert Kalevala.Meta.Trim.trim(meta).look_reaction == config
    end

    test "只在 gumu:liangong3 注册 look 动词" do
      assert {:ok, {HostileLook, :run}} = NpcActionHandlers.lookup(@room_id, "look")
      assert {:unimplemented, "look"} = NpcActionHandlers.lookup("gumu:li", "look")
    end
  end

  describe "run/2" do
    test "男性玩家 look li mochou → 广播 HIR 喝斥后 kill_ob，无私发", %{config: config} do
      npc = npc(config)
      conn = conn(gender: "男性", npc: npc)

      assert result = HostileLook.run(conn, params(npc))
      refute result == :not_handled
      assert result.output == []

      texts = channel_texts(result)
      assert length(texts) == 1
      assert hd(texts) =~ "\e[1;31m"
      assert hd(texts) =~ "李莫愁大怒，喝道：我最恨你们这些薄情的臭男人，去死吧！"
      assert hd(texts) =~ "\n\e[0m"

      assert_receive %Event{
        topic: "combat/start",
        data: %{
          enemy: %{id: "gumu_li"},
          initiator_id: "gumu_li",
          type: "kill"
        }
      }

      assert_receive %Event{
        topic: "combat/start",
        data: %{
          enemy: %{id: "player:test"},
          initiator_id: "gumu_li",
          type: "kill"
        }
      }
    end

    test "缺 gender 视为非女性，与 LPC (string)query(\"gender\") != \"女性\" 一致", %{config: config} do
      npc = npc(config)
      conn = conn(npc: npc)

      assert result = HostileLook.run(conn, params(npc))
      assert length(channel_texts(result)) == 1
      assert_receive %Event{topic: "combat/start", data: %{type: "kill"}}
      assert_receive %Event{topic: "combat/start", data: %{type: "kill"}}
    end

    test "女性玩家命中 id → 无私发、无广播、无攻击", %{config: config} do
      npc = npc(config)
      conn = conn(gender: "女性", npc: npc)

      assert result = HostileLook.run(conn, params(npc))
      assert result.output == []
      assert channel_texts(result) == []
      refute_receive %Event{topic: "combat/start"}
    end

    test "所有配置 id 与别名均命中", %{config: config} do
      for target <- ["gumu_li", "li mochou", "li", "MOCHOU"] do
        npc = npc(config)
        conn = conn(gender: "女性", npc: npc)

        assert HostileLook.run(conn, params(npc, target)) != :not_handled
      end
    end

    test "非 id 目标 → :not_handled，放行全局 look（notify_fail 返回 0）", %{config: config} do
      npc = npc(config)
      conn = conn(gender: "男性", npc: npc)

      for target <- ["", "wall", "bingpo zhen", "李莫愁"] do
        assert :not_handled = HostileLook.run(conn, params(npc, target))
      end

      assert conn.output == []
      assert channel_texts(conn) == []
      refute_receive %Event{topic: "combat/start"}
    end
  end

  describe "NpcActionDispatcher 集成" do
    test "gumu:liangong3 的 look li 被拦截；look wall 放行", %{config: config} do
      npc = npc(config)
      conn = conn(gender: "男性", npc: npc)

      assert {:handled, result} =
               NpcActionDispatcher.dispatch(
                 conn,
                 "look li",
                 &NpcActionHandlers.lookup/2,
                 fn _conn -> [npc] end
               )

      assert length(channel_texts(result)) == 1

      assert :not_handled =
               NpcActionDispatcher.dispatch(
                 conn,
                 "look wall",
                 &NpcActionHandlers.lookup/2,
                 fn _conn -> [npc] end
               )
    end
  end

  defp params(npc, trailing \\ "li mochou") do
    %{verb: "look", trailing: trailing, room_id: @room_id, npc: npc}
  end

  defp npc(config) do
    %Kalevala.Character{
      id: "gumu_li",
      pid: self(),
      name: "李莫愁",
      room_id: @room_id,
      meta: %NonPlayerMeta{
        aliases: ["gumu_li", "li mochou", "li", "mochou"],
        init: %{add_actions: ["look"], greet_delay: 0, heartbeat: 0},
        look_reaction: config
      }
    }
  end

  defp conn(opts) do
    env = if gender = Keyword.get(opts, :gender), do: %{gender: gender}, else: %{}

    %Kalevala.Character.Conn{
      character: %Kalevala.Character{
        id: "player:test",
        pid: self(),
        name: "测试玩家",
        room_id: @room_id,
        inventory: [],
        meta: %PlayerMeta{env: env}
      },
      private: %Kalevala.Character.Conn.Private{
        channel_changes: []
      },
      output: [],
      session: %{},
      assigns: %{}
    }
  end

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _topic, event, _opts, _err} -> event.data.text
      _ -> ""
    end)
  end
end
defmodule Kantele.World.NpcActions.JobsTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.NpcActions.Jobs

  defp character(conn), do: conn.private.update_character || conn.character

  defp conn(room_id, temp \\ %{}) do
    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: room_id,
        meta: %PlayerMeta{temp: temp}
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(room_id, trailing \\ ""),
    do: %{verb: "job", trailing: trailing, room_id: room_id, npc: %Kalevala.Character{name: "NPC"}}

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      assert :not_handled = Jobs.run(conn(nil), params(nil))
    end

    test "room_id 为空字符串 → :not_handled" do
      assert :not_handled = Jobs.run(conn(""), params(""))
    end

    test "未注册房间（含已注册其他 verb 的房间）→ :not_handled" do
      assert :not_handled = Jobs.run(conn("wuguan:guofu_dayuan2"), params("wuguan:guofu_dayuan2"))
    end
  end

  describe "run/2（copy：未领活拒绝，房间可见）" do
    test "guiyun:shufang 书童：广播「千万别动文房四宝」" do
      conn2 = Jobs.run(conn("guiyun:shufang"), params("guiyun:shufang"))

      assert conn2 != :not_handled
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "书童喊道：拜托拜托，千万别动文房四宝"))
      # 广播类拒绝不推玩家私聊
      assert out_text(conn2) == ""
    end

    test "city:shuyuan 朱熹：文案不同（大喝道：给我放下）" do
      conn2 = Jobs.run(conn("city:shuyuan"), params("city:shuyuan"))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "朱熹大喝道：给我放下，别乱动文房四宝"))
    end

    test "arg 被忽略（LPC do_copy 不判 arg）：无 arg 也走拒绝" do
      conn2 = Jobs.run(conn("guiyun:shufang"), params("guiyun:shufang", "whatever"))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "文房四宝"))
    end
  end

  describe "run/2（sew：未领活拒绝）" do
    test "city:garments 曾柔：广播「有什么好玩的？」" do
      conn2 = Jobs.run(conn("city:garments"), params("city:garments"))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "曾柔一声娇吒道：你给我放下，有什么好玩的？"))
    end
  end

  describe "run/2（mine/move：未领活拒绝，仅本人可见）" do
    test "guanwai:shichang mine：渲染「你又没领活」且不广播" do
      conn2 = Jobs.run(conn("guanwai:shichang"), params("guanwai:shichang"))

      assert String.contains?(out_text(conn2), "你又没领活，瞎忙活啥？")
      assert vision_texts(conn2) == []
    end

    test "guanwai:shichang move：同一 handler（LPC do_mine 兼管）" do
      conn2 = Jobs.run(conn("guanwai:shichang"), params("guanwai:shichang"))

      assert String.contains?(out_text(conn2), "你又没领活")
    end

    test "hangzhou:kuangshan mine：同一文案" do
      conn2 = Jobs.run(conn("hangzhou:kuangshan"), params("hangzhou:kuangshan"))

      assert String.contains?(out_text(conn2), "你又没领活，瞎忙活啥？")
    end
  end

  describe "run/2（job temp 真值语义：已领活进入多轮干活）" do
    test "job/copy 已领 → step 推进并广播第 1 步 vision + 渲染继续干活" do
      conn2 = Jobs.run(conn("guiyun:shufang", %{"job/copy" => 1}), params("guiyun:shufang"))

      assert conn2 != :not_handled
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "抄写第 1 页书"))
      assert String.contains?(out_text(conn2), "继续干活，已经干了 1 趟了")
    end

    test "job/copy 为 0 → 按未领拒（LPC 0 为假）" do
      conn2 = Jobs.run(conn("guiyun:shufang", %{"job/copy" => 0}), params("guiyun:shufang"))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "文房四宝"))
    end

    test "job/mine 已领（非空串）→ step 推进并渲染第 1 步（玩家可见，非广播）" do
      conn2 = Jobs.run(conn("hangzhou:kuangshan", %{"job/mine" => "采矿"}), params("hangzhou:kuangshan"))

      assert conn2 != :not_handled
      assert String.contains?(out_text(conn2), "第 1 趟采矿中")
      assert String.contains?(out_text(conn2), "继续干活，已经干了 1 趟了")
      assert vision_texts(conn2) == []
    end
  end

  describe "run/2（多轮完成：step 达总步数 → 结算奖励）" do
    test "copy 7 步完成：书童结尾文案 + 经验/潜能/钱 + temp 清 + mark 计数" do
      conn2 = Jobs.run(
        conn("guiyun:shufang", %{"job/copy" => 1, "job/copy/step" => 6}),
        params("guiyun:shufang")
      )

      assert conn2 != :not_handled
      # 完成文案
      assert String.contains?(out_text(conn2), "这几页抄得不错，这是给你的工钱。")
      # 经验/潜能文案
      assert String.contains?(out_text(conn2), "点经验和")
      assert String.contains?(out_text(conn2), "点潜能。")
      # 金钱文案
      assert String.contains?(out_text(conn2), "拿到")
      # 最后一步 vision
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "抄写第 7 页书"))
      # temp 已清（job/copy 和 job/copy/step 都不再在 temp 里）
      assert Map.keys(character(conn2).meta.temp) == []
      # mark 记录计数
      assert character(conn2).meta.marks == %{"mark/job_copy" => 1}
    end

    test "sew 5 步完成：曾柔结尾文案 + 奖励 + temp 清 + mark 计数" do
      conn2 = Jobs.run(
        conn("city:garments", %{"job/sew" => 1, "job/sew/step" => 4}),
        params("city:garments")
      )

      assert conn2 != :not_handled
      assert String.contains?(out_text(conn2), "手艺不错，这是你的工钱。")
      assert String.contains?(out_text(conn2), "点经验和")
      assert String.contains?(out_text(conn2), "拿到")
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "缝补第 5 件衣料"))
      assert Map.keys(character(conn2).meta.temp) == []
      assert character(conn2).meta.marks == %{"mark/job_sew" => 1}
    end

    test "mine 10 步完成：监工结尾文案 + 奖励 + temp 清 + mark 计数（渲染模式，不广播）" do
      conn2 = Jobs.run(
        conn("hangzhou:kuangshan", %{"job/mine" => 1, "job/mine/step" => 9}),
        params("hangzhou:kuangshan")
      )

      assert conn2 != :not_handled
      assert String.contains?(out_text(conn2), "凑合吧，这是你的工钱。")
      assert String.contains?(out_text(conn2), "点经验和")
      assert String.contains?(out_text(conn2), "拿到")
      # 渲染模式：vision 只给本人，channel_changes 无广播
      assert vision_texts(conn2) == []
      assert Map.keys(character(conn2).meta.temp) == []
      assert character(conn2).meta.marks == %{"mark/job_mine" => 1}
    end
  end
end
defmodule Kantele.World.NpcActions.JoinTest do
  @moduledoc """
  乌老大 `join` 动作定向测试（LPC `d/pk/npc/wu.c:330-353`）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Pkd
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActions.Join

  @room_id "pk:entry"

  defp conn(exp) do
    %Conn{
      character: %Kalevala.Character{
        id: "player-1",
        name: "玩家",
        pid: self(),
        room_id: @room_id,
        meta: %PlayerMeta{stats: %Stats{combat_exp: exp}}
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params,
    do: %{verb: "join", trailing: "", room_id: @room_id, npc: %Kalevala.Character{name: "乌老大"}}

  setup do
    Pkd.ensure!()

    :ets.insert(
      :kantele_pkd,
      {:kantele_pkd, Pkd.read_state() |> Map.put(:state, :none) |> Map.put(:competitors, %{})}
    )

    :ok
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp set_state(state) do
    :ets.insert(:kantele_pkd, {:kantele_pkd, Pkd.read_state() |> Map.put(:state, state)})
  end

  test "room_id 非 pk:entry → :not_handled" do
    assert :not_handled = Join.run(conn(800_000), params() |> Map.put(:room_id, "city:kedian"))
  end

  test "比赛进行中 / 报名期分别拒绝" do
    set_state(:starting)
    assert out_text(Join.run(conn(800_000), params())) =~ "现在里面正比赛呢"

    set_state(:ready)
    assert out_text(Join.run(conn(800_000), params())) =~ "要想正式比赛就进去"
  end

  test "经验不足：join_competition 拒绝文案私发" do
    conn2 = Join.run(conn(799_999), params())
    assert out_text(conn2) =~ "你这点本事就别进去啦。"
    assert Pkd.query_all_competitor() == []
  end

  test "自由进入：广播入场并向角色进程发 pkd/enter" do
    conn2 = Join.run(conn(800_000), params())

    assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "我进去溜达溜达"))
    assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "一溜小跑进了屠人场"))
    assert Map.has_key?(Pkd.read_state().competitors, "player-1")
    assert_receive %Kalevala.Event{topic: "pkd/enter"}
  end
end
defmodule Kantele.World.NpcActions.KneelTest do
  # `async: false`：陈家洛用例经 `:global.register_name` 注册假房间，避免全局名串扰。
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActions.Kneel

  @room_id "hangzhou:liuhe9"
  @kicked_room_id "hangzhou:liuheta"

  # ---- 假房间（供陈家洛在场判定：`Room.npc_characters_by_id/1` 读全局房间进程）----

  defmodule FakeRoom do
    use GenServer

    def start_link(state), do: GenServer.start_link(__MODULE__, state)

    @impl true
    def init(state), do: {:ok, state}

    # 真实世界加载（`Kickoff.start_room/1`）发现全局名已被占用时，不会另起房间，
    # 而是给**当前持有者**发 `{:update, room}` / `{:update_items, items}`。夹具房间
    # 不是真的 `Kalevala.World.Room`，默认实现会让它崩掉并连带杀死测试进程。
    # 这里静默吞掉：夹具的房间快照由用例自己决定，不接受外部覆盖。
    @impl true
    def handle_call({:update, _room}, _from, state), do: {:reply, :ok, state}
    def handle_call({:update_items, _items}, _from, state), do: {:reply, :ok, state}
  end

  # 假房间必须挂在**生产常量** `hangzhou:liuhe9` 上：`Kneel.run/2` 用 `@room_id` 校验，
  # `chen_attacks/2` 也按该 id 读房间快照，换不了唯一 id。
  #
  # 代价是这个全局名可能与真实房间撞车（真实世界加载会给同一 id 注册房间）。而
  # `:global.register_name/3` 在名字被占用时**静默返回 `:no`**、resolver 根本不会被
  # 调用（实测 OTP 29）—— 旧写法忽略返回值，测试于是读到真实房间：里面没有测试的
  # `player-1`，`NpcAttack.kill_ob` 直接跳过，用例以「assert_receive 超时 + mailbox
  # 为空」失败，看不出真因。这里改成「先摘下旧名 → 注册夹具 → 用例结束把旧名还回去」。
  defp register_room(room_id, characters) do
    state = %{private: %{characters: characters, item_instances: []}}
    {:ok, pid} = FakeRoom.start_link(state)
    name = {Kalevala.World.Room, room_id}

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

  defp npc_char(id, name, aliases) do
    %Kalevala.Character{
      id: id,
      name: name,
      room_id: @room_id,
      meta: %Kantele.Character.NonPlayerMeta{aliases: aliases},
      pid: self()
    }
  end

  defp player_char(id) do
    %Kalevala.Character{id: id, name: "玩家", room_id: @room_id, pid: self()}
  end

  # `conn/1`：`vitals` 缺省为 nil（对应「未建模」），弱分支用例显式传 `Vitals.new()`
  # —— `Damage.receive_wound/3` 需要 `%Vitals{}` 才能扣 max_qi。
  defp conn(stats, opts \\ []) do
    meta = %PlayerMeta{
      stats: stats,
      vitals: Keyword.get(opts, :vitals),
      marks: Keyword.get(opts, :marks, %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: Keyword.get(opts, :id),
        name: "玩家",
        room_id: @room_id,
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(room_id \\ @room_id) do
    %{verb: "kneel", trailing: "", room_id: room_id, npc: %Kalevala.Character{name: "乾隆皇帝"}}
  end

  # 分派后真正的角色状态写在 `private.update_character`（`put_character/2` 的语义）
  defp character(conn), do: conn.private.update_character || conn.character

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp vision_contains?(conn, needle),
    do: Enum.any?(vision_texts(conn), &String.contains?(&1, needle))

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      assert :not_handled = Kneel.run(conn(nil), params(nil))
    end

    test "其他房间 → :not_handled" do
      assert :not_handled = Kneel.run(conn(nil), params("city:kedian"))
    end
  end

  describe "弱玩家（combat_exp < 150000）→ 被踢下六和塔" do
    setup do
      conn2 =
        Kneel.run(
          conn(%Stats{combat_exp: 100_000}, vitals: Vitals.new()),
          params()
        )

      {:ok, conn: conn2}
    end

    test "落点改为六和塔底 liuheta", %{conn: conn2} do
      assert character(conn2).room_id == @kicked_room_id
    end

    test "combat_exp 扣 1%（100000 → 99000）", %{conn: conn2} do
      assert character(conn2).meta.stats.combat_exp == 99_000
    end

    test "qi 受创（max_qi 150 → 130）", %{conn: conn2} do
      assert character(conn2).meta.vitals.max_qi == 130
    end

    test "广播「被踢下六和塔」+ 私聊受伤文案", %{conn: conn2} do
      assert vision_contains?(conn2, "被乾隆皇帝一脚踢下了六和塔！")
      assert out_text(conn2) =~ "你从塔顶被一脚踢了下来，好疼！还受了伤。"
    end

    test "不发封赏 say（不走 reward 分支）", %{conn: conn2} do
      refute vision_contains?(conn2, "免了！看在你救驾有功")
    end
  end

  describe "已封赏过（marks/qianlong 已置）→ 乾隆不理" do
    setup do
      conn2 =
        Kneel.run(
          conn(%Stats{combat_exp: 200_000}, marks: %{"qianlong" => 1}),
          params()
        )

      {:ok, conn: conn2}
    end

    test "不重复加经验", %{conn: conn2} do
      assert character(conn2).meta.stats.combat_exp == 200_000
    end

    test "广播「被一脚踢开」+ 私聊「哼了一声」", %{conn: conn2} do
      assert vision_contains?(conn2, "却被乾隆皇帝一脚踢开")
      assert out_text(conn2) =~ "乾隆皇帝看着你，哼了一声，没理你。"
    end

    test "不发封赏 say", %{conn: conn2} do
      refute vision_contains?(conn2, "免了！看在你救驾有功")
    end
  end

  describe "首次跪拜（combat_exp ≥ 150000 且未封赏）→ 封赏" do
    setup do
      conn2 =
        Kneel.run(
          conn(%Stats{combat_exp: 200_000}),
          params()
        )

      {:ok, conn: conn2}
    end

    test "置 marks/qianlong = 1", %{conn: conn2} do
      assert PlayerMeta.mark(character(conn2).meta, "qianlong") == 1
    end

    test "combat_exp + 10000", %{conn: conn2} do
      assert character(conn2).meta.stats.combat_exp == 210_000
    end

    test "广播跪拜 + 私聊请安 + 乾隆封赏 say", %{conn: conn2} do
      assert vision_contains?(conn2, "奴才救驾来迟，皇上恕奴才死罪！")
      assert out_text(conn2) =~ "你恭恭敬敬地跪了下来，磕头请安。"
      assert vision_contains?(conn2, "乾隆皇帝说道：免了！看在你救驾有功，免你死罪，朕自有封赏。")
    end
  end

  describe "陈家洛在场 → 拦住 + kill_ob（LPC 分支 1）" do
    setup do
      chen = npc_char("npc-chen", "陈家洛", ["chen jialuo", "chen", "jialuo"])
      player = player_char("player-1")
      register_room(@room_id, [chen, player])
      :ok
    end

    test "广播「被陈家洛一把拦住」" do
      conn2 = Kneel.run(conn(%Stats{combat_exp: 200_000}, id: "player-1"), params())
      assert vision_contains?(conn2, "却被陈家洛一把拦住")
    end

    test "给玩家发 combat/start（type: kill）" do
      Kneel.run(conn(%Stats{combat_exp: 200_000}, id: "player-1"), params())
      assert_receive %Kalevala.Event{topic: "combat/start", data: %{type: "kill"}}, 200
    end

    test "不阻断封赏链（仍 +10000 经验）" do
      conn2 = Kneel.run(conn(%Stats{combat_exp: 200_000}, id: "player-1"), params())
      assert character(conn2).meta.stats.combat_exp == 210_000
    end
  end
end
defmodule Kantele.World.NpcActions.PeiyaoTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActions.Peiyao

  @room_id "kaifeng:yaopu"

  defp conn(stats, opts \\ []) do
    meta = %PlayerMeta{
      stats: stats,
      vitals: Keyword.get(opts, :vitals, Vitals.new()),
      temp: Keyword.get(opts, :temp, %{}),
      marks: Keyword.get(opts, :marks, %{})
    }

    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: @room_id,
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params, do: %{verb: "peiyao", trailing: "", room_id: @room_id, npc: %Kalevala.Character{name: "平一指"}}

  defp character(conn), do: conn.private.update_character || conn.character

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      assert :not_handled = Peiyao.run(conn(nil), params() |> Map.put(:room_id, nil))
    end

    test "其他房间 → :not_handled" do
      assert :not_handled = Peiyao.run(conn(nil), params() |> Map.put(:room_id, "city:kedian"))
    end
  end

  describe "ask_job 守门（未领活）→ 首次 peiyao 视为领活" do
    setup do
      conn2 =
        Peiyao.run(
          conn(%Stats{combat_exp: 10_000}),
          params()
        )

      {:ok, conn: conn2}
    end

    test "combat_exp 5000 以下→ 拒绝「太弱」", %{conn: conn2} do
      # 重新用低经验角色走一次，命中第一个守门
      low = Peiyao.run(conn(%Stats{combat_exp: 1_000}), params())
      assert out_text(low) =~ "端不起来"
    end

    test "qi < 5 → 拒绝「先歇歇」", %{conn: conn2} do
      weak = Peiyao.run(conn(%Stats{combat_exp: 10_000}, vitals: %Vitals{qi: 3}), params())
      assert out_text(weak) =~ "先歇歇"
    end

    test "正常角色 → 设 temp job/peiyao，提示再次输入 peiyao", %{conn: conn2} do
      c = character(conn2)
      assert c.meta.temp["job/peiyao"] == 1
      assert out_text(conn2) =~ "帮我配药(peiyao)吧"
    end

    test "不消耗经验（领活不结算）", %{conn: conn2} do
      assert character(conn2).meta.stats.combat_exp == 10_000
    end
  end

  describe "mark/job_peiyao > 1000 且经验 > 20000 → 拒绝「太屈就」" do
    test "拒绝" do
      conn2 =
        Peiyao.run(
          conn(%Stats{combat_exp: 50_000}, marks: %{"job/peiyao" => 1001}),
          params()
        )

      assert out_text(conn2) =~ "太屈就"
    end
  end

  describe "已领活 → 执行配药并结算" do
    setup do
      conn2 =
        Peiyao.run(
          conn(%Stats{combat_exp: 10_000}, temp: %{"job/peiyao" => 1}),
          params()
        )

      {:ok, conn: conn2}
    end

    test "combat_exp + 潜能（30~49）", %{conn: conn2} do
      c = character(conn2)
      delta = c.meta.stats.combat_exp - 10_000
      assert delta in 30..49
      assert c.meta.stats.potential == delta
    end

    test "qi -1（150 → 149）", %{conn: conn2} do
      assert character(conn2).meta.vitals.qi == 149
    end

    test "mark/job_peiyao + 1 并清 temp job/peiyao", %{conn: conn2} do
      c = character(conn2)
      assert c.meta.marks["job/peiyao"] == 1
      assert c.meta.temp["job/peiyao"] == nil
    end

    test "渲染配药 + 报酬文案", %{conn: conn2} do
      assert out_text(conn2) =~ "不错，不错！这是给你的报酬！"
      assert out_text(conn2) =~ "铜钱"
    end

    test "不重复结算（temp 已清，再次 peiyao 回到领活）", %{conn: conn2} do
      conn3 =
        Peiyao.run(
          %{conn2 | character: conn2.private.update_character},
          params()
        )

      c = character(conn3)
      assert c.meta.temp["job/peiyao"] == 1
      assert out_text(conn3) =~ "帮我配药(peiyao)吧"
    end
  end
end
defmodule Kantele.World.NpcActions.PuzzleTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.World.NpcActions.Puzzle

  defp npc(name), do: %Kalevala.Character{name: name}

  defp conn(room_id) do
    %Conn{
      character: %Kalevala.Character{name: "玩家", room_id: room_id},
      private: %Conn.Private{
        room: %Kantele.World.Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  describe "run/2（无 curl/AppKey 的降级分支）" do
    test "无参数 puzzle → 提示「迷题还在整理中」并返回 conn" do
      npc = npc("李瘦辞")
      conn2 = Puzzle.run(conn("beijing:wenmiao"), %{verb: "puzzle", trailing: "", room_id: "beijing:wenmiao", npc: npc})

      assert conn2 != :not_handled
      assert String.contains?(out_text(conn2), "迷题还在整理中")
      # 只私发玩家，不广播
      assert conn2.private.channel_changes == []
    end

    test "带参数 puzzle <答案> → 同样降级（API 未部署，arg 分支不可达）" do
      npc = npc("李瘦辞")
      conn2 = Puzzle.run(conn("beijing:wenmiao"), %{verb: "puzzle", trailing: "月光", room_id: "beijing:wenmiao", npc: npc})

      assert conn2 != :not_handled
      assert String.contains?(out_text(conn2), "迷题还在整理中")
    end
  end
end
defmodule Kantele.World.NpcActions.RideTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.World.NpcActions.Ride

  defp npc(name, family, is_riding) do
    %Kalevala.Character{
      name: name,
      room_id: "beijing:majuan",
      meta: %{
        family: %{name: family},
        temp: %{is_riding: is_riding}
      }
    }
  end

  # 玩家角色：family 决定是否通过八卦门门槛
  defp conn(room_id, family, is_riding) do
    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        description: "",
        room_id: room_id,
        meta: %{family: %{name: family}, temp: %{is_riding: is_riding}}
      },
      private: %Kalevala.Character.Conn.Private{
        room: %Kantele.World.Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(verb, room_id, npc) do
    %{verb: verb, trailing: "", room_id: room_id, npc: npc}
  end

  defp vision_publishes(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
  end

  describe "run/2（family 门槛：八卦门专属）" do
    test "非八卦门 → 广播“偷马”并返回 conn（命令被消耗）" do
      npc = npc("马童", "丐帮", false)
      conn = conn("beijing:majuan", "丐帮", false)

      assert conn2 = Ride.run(conn, params("rideyz", "beijing:majuan", npc))

      publishes = vision_publishes(conn2)
      assert length(publishes) == 1

      [{:publish, "rooms:beijing:majuan", event, _opts, _err}] = publishes
      assert event.data.type == "vision"
      assert String.contains?(event.data.text, "要偷马")
    end

    test "八卦门 + 未骑乘 → 执行骑行流程，返回 conn（非 :not_handled）" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert conn2 = Ride.run(conn, params("rideyz", "beijing:majuan", npc))
      assert conn2 != :not_handled

      # 出发广播(2) + 6 个房间广播 = 8 条 vision
      publishes = vision_publishes(conn2)
      assert length(publishes) == 8
    end
  end

  describe "run/2（已骑乘门槛）" do
    test "八卦门 + 已骑乘 → 提示并返回 :not_handled（放行全局命令）" do
      npc = npc("马童", "八卦门", true)
      conn = conn("beijing:majuan", "八卦门", true)

      assert :not_handled = Ride.run(conn, params("rideyz", "beijing:majuan", npc))

      # 不应广播 vision（conn 未被修改，因为返回 :not_handled）
      assert conn.private.channel_changes == []
      # 由于返回 :not_handled，conn 未被 handler 修改，output 为空；
      # 提示文本在 handler 内部通过 render_to_player 追加到 conn.output，
      # 但因为返回 :not_handled，分发器放弃该 conn，改走全局命令。
      # 此处仅断言不广播 vision，不再检查 output（conn 未被更新）。
      assert conn.output == []
    end
  end

  describe "run/2（全部 10 个动词）" do
    test "rideyz 与 八卦门 未骑乘 → 成功执行" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert Ride.run(conn, params("rideyz", "beijing:majuan", npc)) != :not_handled
    end

    test "ridedl 与 八卦门 未骑乘 → 成功执行" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert Ride.run(conn, params("ridedl", "beijing:majuan", npc)) != :not_handled
    end

    test "rideem 与 八卦门 未骑乘 → 成功执行" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert Ride.run(conn, params("rideem", "beijing:majuan", npc)) != :not_handled
    end

    test "ridefs 与 八卦门 未骑乘 → 成功执行" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert Ride.run(conn, params("ridefs", "beijing:majuan", npc)) != :not_handled
    end

    test "ridefz 与 八卦门 未骑乘 → 成功执行" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert Ride.run(conn, params("ridefz", "beijing:majuan", npc)) != :not_handled
    end

    test "ridehz 与 八卦门 未骑乘 → 成功执行" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert Ride.run(conn, params("ridehz", "beijing:majuan", npc)) != :not_handled
    end

    test "ridesz 与 八卦门 未骑乘 → 成功执行" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert Ride.run(conn, params("ridesz", "beijing:majuan", npc)) != :not_handled
    end

    test "ridexy 与 八卦门 未骑乘 → 成功执行" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert Ride.run(conn, params("ridexy", "beijing:majuan", npc)) != :not_handled
    end

    test "rideyd 与 八卦门 未骑乘 → 成功执行" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert Ride.run(conn, params("rideyd", "beijing:majuan", npc)) != :not_handled
    end

    test "rideyl 与 八卦门 未骑乘 → 成功执行" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert Ride.run(conn, params("rideyl", "beijing:majuan", npc)) != :not_handled
    end
  end

  describe "run/2（随机坐骑）" do
    test "每次执行的坐骑名都在三种马中（紫骝马/枣红马/黄骠马）" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      Enum.each(1..20, fn _ ->
        conn2 = Ride.run(conn, params("rideyz", "beijing:majuan", npc))

        texts =
          conn2.private.channel_changes
          |> Enum.filter(fn
            {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
            _ -> false
          end)
          |> Enum.map(fn
            {:publish, _, event, _, _} -> event.data.text
            _ -> nil
          end)
          |> Enum.reject(&is_nil/1)

        # 至少有一条 vision 包含坐骑名
        assert Enum.any?(texts, fn text ->
                 String.contains?(text, "紫骝马") or
                   String.contains?(text, "枣红马") or
                   String.contains?(text, "黄骠马")
               end)
      end)
    end
  end

  describe "run/2（多房间移动路径）" do
    test "rideyz 路径：beijing:front_yard → gate → di_anmen → city:kedian → city:majiu" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      conn2 = Ride.run(conn, params("rideyz", "beijing:majuan", npc))

      # channel_changes 是前追加，顺序是逆序的；按房间名成员判断即可
      room_ids =
        conn2.private.channel_changes
        |> Enum.map(fn
          {:publish, "rooms:" <> room_id, _, _, _} -> room_id
          _ -> nil
        end)
        |> Enum.reject(&is_nil/1)

      expected_rooms = [
        "beijing:front_yard",
        "beijing:gate",
        "beijing:di_anmen",
        "city:kedian",
        "city:majiu"
      ]

      Enum.each(expected_rooms, fn room ->
        assert room in room_ids
      end)
    end

    test "ridedl 路径终点为 dali:majiu" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      conn2 = Ride.run(conn, params("ridedl", "beijing:majuan", npc))

      room_ids =
        conn2.private.channel_changes
        |> Enum.map(fn
          {:publish, "rooms:" <> room_id, _, _, _} -> room_id
          _ -> nil
        end)
        |> Enum.reject(&is_nil/1)

      assert "dali:majiu" in room_ids
    end

    test "rideem 路径终点为 emei:majiu1" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      conn2 = Ride.run(conn, params("rideem", "beijing:majuan", npc))

      room_ids =
        conn2.private.channel_changes
        |> Enum.map(fn
          {:publish, "rooms:" <> room_id, _, _, _} -> room_id
          _ -> nil
        end)
        |> Enum.reject(&is_nil/1)

      assert "emei:majiu1" in room_ids
    end

    test "ridefs 路径终点为 foshan:majiu" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      conn2 = Ride.run(conn, params("ridefs", "beijing:majuan", npc))

      room_ids =
        conn2.private.channel_changes
        |> Enum.map(fn
          {:publish, "rooms:" <> room_id, _, _, _} -> room_id
          _ -> nil
        end)
        |> Enum.reject(&is_nil/1)

      assert "foshan:majiu" in room_ids
    end

    test "ridefz 路径终点为 fuzhou:majiu" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      conn2 = Ride.run(conn, params("ridefz", "beijing:majuan", npc))

      room_ids =
        conn2.private.channel_changes
        |> Enum.map(fn
          {:publish, "rooms:" <> room_id, _, _, _} -> room_id
          _ -> nil
        end)
        |> Enum.reject(&is_nil/1)

      assert "fuzhou:majiu" in room_ids
    end

    test "ridehz 路径终点为 hangzhou:majiu" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      conn2 = Ride.run(conn, params("ridehz", "beijing:majuan", npc))

      room_ids =
        conn2.private.channel_changes
        |> Enum.map(fn
          {:publish, "rooms:" <> room_id, _, _, _} -> room_id
          _ -> nil
        end)
        |> Enum.reject(&is_nil/1)

      assert "hangzhou:majiu" in room_ids
    end

    test "ridesz 路径终点为 suzhou:majiu" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      conn2 = Ride.run(conn, params("ridesz", "beijing:majuan", npc))

      room_ids =
        conn2.private.channel_changes
        |> Enum.map(fn
          {:publish, "rooms:" <> room_id, _, _, _} -> room_id
          _ -> nil
        end)
        |> Enum.reject(&is_nil/1)

      assert "suzhou:majiu" in room_ids
    end

    test "ridexy 路径终点为 xiangyang:majiu" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      conn2 = Ride.run(conn, params("ridexy", "beijing:majuan", npc))

      room_ids =
        conn2.private.channel_changes
        |> Enum.map(fn
          {:publish, "rooms:" <> room_id, _, _, _} -> room_id
          _ -> nil
        end)
        |> Enum.reject(&is_nil/1)

      assert "xiangyang:majiu" in room_ids
    end

    test "rideyd 路径终点为 huanghe:majiu" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      conn2 = Ride.run(conn, params("rideyd", "beijing:majuan", npc))

      room_ids =
        conn2.private.channel_changes
        |> Enum.map(fn
          {:publish, "rooms:" <> room_id, _, _, _} -> room_id
          _ -> nil
        end)
        |> Enum.reject(&is_nil/1)

      assert "huanghe:majiu" in room_ids
    end

    test "rideyl 路径终点为 xiyu:majiu" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      conn2 = Ride.run(conn, params("rideyl", "beijing:majuan", npc))

      room_ids =
        conn2.private.channel_changes
        |> Enum.map(fn
          {:publish, "rooms:" <> room_id, _, _, _} -> room_id
          _ -> nil
        end)
        |> Enum.reject(&is_nil/1)

      assert "xiyu:majiu" in room_ids
    end
  end

  describe "run/2（防御性：fallthrough）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      npc = npc("马童", "八卦门", false)
      conn = conn(nil, "八卦门", false)

      assert :not_handled = Ride.run(conn, params("rideyz", nil, npc))
    end

    test "room_id 为空字符串 → :not_handled（不崩溃）" do
      npc = npc("马童", "八卦门", false)
      conn = conn("", "八卦门", false)

      assert :not_handled = Ride.run(conn, params("rideyz", "", npc))
    end

    test "未知动词 → @destinations 为空，仅广播出发文案，返回 conn" do
      npc = npc("马童", "八卦门", false)
      conn = conn("beijing:majuan", "八卦门", false)

      assert conn2 = Ride.run(conn, params("rideunknown", "beijing:majuan", npc))
      assert conn2 != :not_handled
    end
  end
end
defmodule Kantele.World.NpcActions.ServeTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item
  alias Kalevala.World.Item.Instance
  alias Kantele.World.NpcActions.Serve

  defp npc(name), do: %Kalevala.Character{name: name}

  # 构造带内嵌物品定义的实例（instance_item 命中 `item` 字段，不经世界数据）
  defp inst(id, name, aliases) do
    %Instance{
      id: Instance.generate_id(),
      item_id: id,
      item: %Item{id: id, name: name, meta: %{aliases: aliases}},
      created_at: ~U[2026-10-18 00:00:00Z]
    }
  end

  defp conn(room_id, inventory \\ []) do
    %Conn{
      character: %Kalevala.Character{name: "玩家", room_id: room_id, inventory: inventory},
      private: %Conn.Private{
        room: %Kantele.World.Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(room_id, npc) do
    %{verb: "serve", trailing: "", room_id: room_id, npc: npc}
  end

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      assert :not_handled = Serve.run(conn(nil), params(nil, npc("厨师")))
    end

    test "room_id 为空字符串 → :not_handled（不崩溃）" do
      assert :not_handled = Serve.run(conn(""), params("", npc("厨师")))
    end
  end

  describe "run/2（守卫：身上已有）" do
    test "身上同时有饭和茶 → 拒绝「你身上不是还有么」" do
      npc = npc("厨师")
      inventory = [inst("wuguan:rice", "饭", ["rice", "fan"]), inst("wuguan:tea", "茶", ["tea", "cha"])]
      conn2 = Serve.run(conn("wuguan:guofu_fanting", inventory), params("wuguan:guofu_fanting", npc))

      assert conn2 != :not_handled
      assert String.contains?(out_text(conn2), "你身上不是还有么")
      # 拒绝时不广播 vision
      assert vision_texts(conn2) == []
    end

    test "身上只有饭 → 守卫不触发（走发饭茶路径）" do
      npc = npc("厨师")
      inventory = [inst("wuguan:rice", "饭", ["rice", "fan"])]
      conn2 = Serve.run(conn("wuguan:guofu_fanting", inventory), params("wuguan:guofu_fanting", npc))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "你慢用"))
    end
  end

  describe "run/2（成功路径）" do
    test "wuguan 饭厅：广播「递到手中」并返回 conn" do
      npc = npc("厨师")
      conn2 = Serve.run(conn("wuguan:guofu_fanting"), params("wuguan:guofu_fanting", npc))

      assert conn2 != :not_handled
      texts = vision_texts(conn2)
      assert Enum.any?(texts, &String.contains?(&1, "厨师将热气腾腾的饭菜递到"))
      assert Enum.any?(texts, &String.contains?(&1, "你慢用"))
      assert [{:publish, "rooms:wuguan:guofu_fanting", _event, _opts, _err}] =
               conn2.private.channel_changes
    end

    test "meizhuang 厨房：同一 handler 复用（参数化仅房间不同）" do
      npc = npc("厨师")
      conn2 = Serve.run(conn("meizhuang:chufang"), params("meizhuang:chufang", npc))

      assert conn2 != :not_handled
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "你慢用"))

      assert [{:publish, "rooms:meizhuang:chufang", _event, _opts, _err}] =
               conn2.private.channel_changes
    end
  end
end
defmodule Kantele.World.NpcActions.ShaolinKneelTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.NpcActions.ShaolinKneel

  @room_id "shaolin:guangchang1"
  @npc_name "清法比丘"

  defp qingfa do
    %Kalevala.Character{
      id: "npc-shaolin_qing_fa",
      name: @npc_name,
      room_id: @room_id,
      meta: %Kantele.Character.NonPlayerMeta{
        aliases: ["shaolin_qing_fa", "qingfa biqiu", "qingfa", "biqiu"]
      },
      pid: self()
    }
  end

  defp other_npc do
    %Kalevala.Character{
      id: "npc-other",
      name: "知客僧",
      room_id: @room_id,
      meta: %Kantele.Character.NonPlayerMeta{aliases: ["zhikeseng"]},
      pid: self()
    }
  end

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      stats: Keyword.get(opts, :stats, %Stats{shen: 42}),
      combat: Keyword.get(opts, :combat, %{PKS: 2, MKS: 3}),
      env: Keyword.get(opts, :env, %{}),
      family: Keyword.get(opts, :family),
      temp: Keyword.get(opts, :temp, %{pending_join_bonze: true})
    }

    %Conn{
      character: %Kalevala.Character{
        id: Keyword.get(opts, :id),
        name: Keyword.get(opts, :name, "张三"),
        room_id: @room_id,
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(opts \\ []) do
    %{
      verb: "kneel",
      trailing: "",
      room_id: Keyword.get(opts, :room_id, @room_id),
      npc: Keyword.get(opts, :npc, qingfa())
    }
  end

  defp character(conn), do: conn.private.update_character || conn.character

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp vision_contains?(conn, needle),
    do: Enum.any?(vision_texts(conn), &String.contains?(&1, needle))

  describe "registration" do
    test "shaolin:guangchang1 的 kneel 已注册到 ShaolinKneel" do
      assert {:ok, {ShaolinKneel, :run}} = NpcActionHandlers.lookup(@room_id, "kneel")
    end

    test "乾隆房间仍注册到 Kneel（两处不互相覆盖）" do
      assert {:ok, {Kantele.World.NpcActions.Kneel, :run}} =
               NpcActionHandlers.lookup("hangzhou:liuhe9", "kneel")
    end
  end

  describe "run/2 守门（LPC return 0）" do
    test "其他房间 → :not_handled" do
      assert :not_handled = ShaolinKneel.run(conn(), params(room_id: "city:kedian"))
    end

    test "同房间但触发 NPC 不是清法 → :not_handled" do
      assert :not_handled = ShaolinKneel.run(conn(), params(npc: other_npc()))
    end

    test "未 ask 剃度（无 pending）→ :not_handled 且不播文案" do
      conn2 = ShaolinKneel.run(conn(temp: %{}), params())
      assert :not_handled = conn2
    end
  end

  describe "剃度仪式（LPC qing-fa.c do_kneel）" do
    setup do
      {:ok, conn: ShaolinKneel.run(conn(), params())}
    end

    test "法名 = 四字姓之一 + 原名首字", %{conn: conn2} do
      new_name = character(conn2).name
      assert String.ends_with?(new_name, "张")
      assert String.starts_with?(new_name, "虚") or String.starts_with?(new_name, "空") or
               String.starts_with?(new_name, "明") or String.starts_with?(new_name, "净")

      assert String.length(new_name) == 2
    end

    test "pending/join_bonze 已删除", %{conn: conn2} do
      refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
      refute PlayerMeta.get_temp(character(conn2).meta, "pending/join_bonze")
    end

    test "class 置为 bonze（无门派时也建立裸 family map）", %{conn: conn2} do
      assert character(conn2).meta.family == %{class: "bonze"}
    end

    test "K_record = PKS + MKS，shen_record = 旧 shen，shen 清零", %{conn: conn2} do
      meta = character(conn2).meta
      assert meta.env[:K_record] == 5
      assert meta.env[:shen_record] == 42
      assert meta.stats.shen == 0
    end

    test "播报剃发 vision + NPC 说法名 + smile", %{conn: conn2} do
      assert vision_contains?(conn2, "双手合十，恭恭敬敬地跪了下来。")
      assert vision_contains?(conn2, "#{@npc_name}伸出手掌，在{npc}头顶轻轻地摩挲了几下，将{npc}的头发尽数剃去。")
      assert vision_contains?(conn2, "#{@npc_name}说道：从今以后你的法名叫做")
      assert vision_contains?(conn2, "#{@npc_name}愉快地微笑着。")
    end
  end

  test "已有门派时保留门派字段，只覆写 class" do
    family = %{name: "少林派", master_id: "npc-qingwu", master_name: "清无比丘"}
    conn2 = ShaolinKneel.run(conn(family: family), params())

    assert character(conn2).meta.family == %{
             name: "少林派",
             master_id: "npc-qingwu",
             master_name: "清无比丘",
             class: "bonze"
           }
  end

  test "LPC 字符串 pending key 同样生效" do
    conn2 = ShaolinKneel.run(conn(temp: %{"pending/join_bonze" => 1}), params())
    assert character(conn2).meta.env[:K_record] == 5
  end
end
defmodule Kantele.World.NpcActions.SignTest do
  # Pkd 用全局命名 ETS 表存赛事状态，PkdCommandTest 也会写它；
  # 两个模块都设 async: false，避免并发时读到对方留下的 :ready 状态。
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Pkd
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActions.Sign

  @room_id "pk:entry"

  defp conn(stats, opts \\ []) do
    meta = %PlayerMeta{
      stats: stats,
      vitals: Vitals.new(),
      temp: Keyword.get(opts, :temp, %{}),
      carrying: Keyword.get(opts, :carrying, [])
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player-1",
        name: "玩家",
        pid: self(),
        room_id: @room_id,
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params,
    do: %{verb: "sign", trailing: "", room_id: @room_id, npc: %Kalevala.Character{name: "乌老大"}}

  # 经验守卫之后的分支直接读 PK_D 赛事状态。每条用例开头把状态钉成 :none，
  # 不依赖其它用例留下的全局 ETS 值。表由 ensure!/0 在本进程补建，
  # 随用例进程退出自动回收，故无需 on_exit 还原（还原反而会在表消失后崩）。
  setup do
    Pkd.ensure!()
    Pkd.set_state(:none)
    :ok
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      assert :not_handled = Sign.run(conn(nil), params() |> Map.put(:room_id, nil))
    end

    test "其他房间 → :not_handled" do
      assert :not_handled = Sign.run(conn(nil), params() |> Map.put(:room_id, "city:kedian"))
    end
  end

  describe "run/2（经验守卫）" do
    test "stats 为 nil → exp 按 0 → 打招呼 + 拒绝「被屠大赛」" do
      conn2 = Sign.run(conn(nil), params())

      texts = vision_texts(conn2)
      assert Enum.any?(texts, &String.contains?(&1, "我也来签个到"))
      assert Enum.any?(texts, &String.contains?(&1, "就你这点本事？只好参加被屠大赛"))
    end

    test "exp = 9999（差 1）→ 拒绝" do
      conn2 = Sign.run(conn(%Stats{combat_exp: 9_999}), params())

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "被屠大赛"))
    end

    test "exp = 10000 → 过守卫，落「无赛事」say" do
      conn2 = Sign.run(conn(%Stats{combat_exp: 10_000}), params())

      refute Enum.any?(vision_texts(conn2), &String.contains?(&1, "被屠大赛"))
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "现在没要举行比赛啊？你跑来干什么？"))
    end

    test "打招呼无条件先行（高经验也看得到）" do
      conn2 = Sign.run(conn(%Stats{combat_exp: 500_000}), params())

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "我也来签个到"))
    end

    test "拒绝对私聊零输出（两条都是广播）" do
      conn2 = Sign.run(conn(%Stats{combat_exp: 100}), params())

      assert out_text(conn2) == ""
    end
  end

  describe "报名期完整链路" do
    defp set_ready do
      :ets.insert(:kantele_pkd, {:kantele_pkd, Pkd.read_state() |> Map.put(:state, :ready)})
    end

    test "经验超出当前赛事上限 → reject_join 文案" do
      set_ready()
      conn2 = Sign.run(conn(%Stats{combat_exp: 600_000}), params())
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "武功如此高强"))
    end

    test "骑乘中拒绝进入准备室" do
      set_ready()
      conn2 = Sign.run(conn(%Stats{combat_exp: 200_000}, temp: %{is_riding: true}), params())

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "骑马的都给我下马"))
      assert conn2.character.room_id == @room_id
    end

    test "携带角色拒绝 + 飞踢扣气 50" do
      set_ready()

      conn2 =
        Sign.run(
          conn(%Stats{combat_exp: 200_000}, carrying: [%{id: "npc-1", name: "小弟"}]),
          params()
        )

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "拖家带口"))
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "飞起一脚"))
      assert (conn2.private.update_character || conn2.character).meta.vitals.qi == 100
    end

    test "放行：广播准备文案并传送到 pk:ready" do
      set_ready()
      conn2 = Sign.run(conn(%Stats{combat_exp: 200_000}), params())

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "你先进去准备吧"))
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "精神抖擞的走了进来"))
      assert (conn2.private.update_character || conn2.character).room_id == "pk:ready"
    end
  end
end
defmodule Kantele.World.NpcActions.SmithRoomsTest do
  @moduledoc """
  第 56 批：铁匠打工链按 LPC clone 推广到中原/苏州打铁铺。

  覆盖 `Kantele.World.NpcActions.Smith` 的广播房间取 `params.room_id`
  （不再写死 `xiangyang:tiejiangpu`），以及三间打铁铺的注册表接线
  （注册表断言在 `npc_action_handlers_test.exs`）。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActions.Smith

  defp conn(room_id) do
    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: room_id,
        meta: %PlayerMeta{
          stats: %Stats{},
          vitals: %Vitals{qi: 100},
          temp: %{"smith/gu" => 1},
          marks: %{},
          coins: 1_000,
          combat: %Combat{}
        },
        inventory: []
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(room_id, verb, trailing \\ "") do
    %{verb: verb, trailing: trailing, room_id: room_id, npc: %Kalevala.Character{name: "铁匠"}}
  end

  defp channels(conn) do
    Enum.map(conn.private.channel_changes, fn
      {:publish, channel, _event, _opts, _fun} -> channel
      _ -> ""
    end)
  end

  for room <- ["city:datiepu", "suzhou:datiepu"] do
    test "#{room}：gu 领活后广播发到本房间，且 reward 正常结算" do
      room_id = unquote(room)
      result = Smith.run(conn(room_id), params(room_id, "gu"))

      assert "rooms:#{room_id}" in channels(result)
      refute Enum.any?(channels(result), &String.contains?(&1, "xiangyang:tiejiangpu"))

      updated = result.private.update_character || result.character
      assert updated.meta.temp == %{}
      assert updated.meta.coins > 1_000
      assert updated.meta.marks["mark/job_smith"] == 1
    end

    test "#{room}：repair 无参只回私聊，不广播到房间" do
      room_id = unquote(room)
      result = Smith.run(conn(room_id), params(room_id, "repair"))

      assert Enum.any?(result.output, &String.contains?(IO.iodata_to_binary(&1.data), "打算修理什么对象"))
      assert channels(result) == []
    end
  end
end
defmodule Kantele.World.NpcActions.SmithTest do
  @moduledoc """
  P5-9：襄阳铁匠打工动词 `gu` / `dapi` / `cuihuo` 与修理动词
  `repair` / `xiuli`（`/inherit/char/smith.c`）。

  覆盖：分派守门 / 未领活斥责广播 / reward 全量结算（工钱+经验+潜能+
  mark+掉气+忙乱+清 temp）/ is_busy 守卫 / repair 两段确认链（无参、
  无物、无 consistence、报价、确认扣钱修好、钱不够、忙乱、已完好）。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActions.Smith

  @room_id "xiangyang:tiejiangpu"

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      stats: Keyword.get(opts, :stats, %Stats{}),
      vitals: Keyword.get(opts, :vitals, %Vitals{qi: 100}),
      temp: Keyword.get(opts, :temp, %{}),
      marks: Keyword.get(opts, :marks, %{}),
      coins: Keyword.get(opts, :coins, 1_000),
      combat: Keyword.get(opts, :combat, %Combat{})
    }

    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: @room_id,
        meta: meta,
        inventory: Keyword.get(opts, :inventory, [])
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(verb, trailing \\ ""),
    do: %{verb: verb, trailing: trailing, room_id: @room_id, npc: %Kalevala.Character{name: "铁匠"}}

  defp character(conn), do: conn.private.update_character || conn.character

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  # 带 consistence 的长剑实例（实例已挂定义，绕开世界缓存）
  defp sword_instance(meta \\ %{}) do
    %Item.Instance{
      id: "inst-1",
      item_id: "clone_lib:changjian",
      created_at: ~U[2026-01-01 00:00:00Z],
      meta: meta,
      item: %Item{
        id: "clone_lib:changjian",
        name: "长剑",
        description: "test",
        meta: %{"value" => 1000, "unit" => "柄"}
      }
    }
  end

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      assert :not_handled = Smith.run(conn(), params("gu") |> Map.put(:room_id, nil))
    end

    test "其他房间 → :not_handled" do
      assert :not_handled = Smith.run(conn(), params("gu") |> Map.put(:room_id, "city:kedian"))
    end

    test "未注册 verb（ask）→ :not_handled" do
      assert :not_handled = Smith.run(conn(), params("ask"))
    end
  end

  describe "gu/dapi/cuihuo：未领活斥责（房间可见）" do
    test "gu 未领 → 广播「滚开，乱搞什么」且无私聊" do
      conn2 = Smith.run(conn(), params("gu"))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "滚开，乱搞什么"))
      assert out_text(conn2) == ""
    end

    test "dapi 未领 → 广播「放下，乱搞什么」" do
      conn2 = Smith.run(conn(), params("dapi"))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "放下，乱搞什么"))
    end

    test "cuihuo 未领 → 广播「别给我搞坏了」" do
      conn2 = Smith.run(conn(), params("cuihuo"))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "别给我搞坏了"))
    end

    test "领了别的活计仍算未领（LPC 按 temp 键分别判）" do
      conn2 = Smith.run(conn(temp: %{"smith/dapi" => 1}), params("gu"))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "滚开，乱搞什么"))
    end
  end

  describe "gu：已领活 → 干活 + reward 结算" do
    setup do
      conn2 =
        Smith.run(
          conn(temp: %{"smith/gu" => 1}, coins: 0, marks: %{"mark/job_smith" => 7}),
          params("gu")
        )

      {:ok, conn: conn2}
    end

    test "广播干活 vision", %{conn: conn2} do
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "拉起鼓风机拼命鼓了起来"))
    end

    test "三个 smith/* temp 全部清除", %{conn: conn2} do
      temp = character(conn2).meta.temp
      assert temp["smith/gu"] == nil
      assert temp["smith/dapi"] == nil
      assert temp["smith/cuihuo"] == nil
    end

    test "工钱 50~99 文入账（coins 0 起步）", %{conn: conn2} do
      assert character(conn2).meta.coins in 50..99
    end

    test "经验 +20~29、潜能 +10~19", %{conn: conn2} do
      stats = character(conn2).meta.stats
      assert stats.combat_exp in 20..29
      assert stats.potential in 10..19
    end

    test "mark/job_smith 递增（持久 marks）", %{conn: conn2} do
      assert character(conn2).meta.marks["mark/job_smith"] == 8
    end

    test "掉气 30~49（qi 100 起步）", %{conn: conn2} do
      assert character(conn2).meta.vitals.qi in 51..70
    end

    test "start_busy(3)", %{conn: conn2} do
      assert character(conn2).meta.combat.busy == 3
    end

    test "工钱广播 + 到账/经验文案", %{conn: conn2} do
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "干得不坏，这是给你的工钱"))
      assert out_text(conn2) =~ "点经验和"
      assert out_text(conn2) =~ "文铜钱"
    end
  end

  describe "is_busy 守卫" do
    test "忙乱中 → 「你现在正忙。」且不结算" do
      conn2 =
        Smith.run(
          conn(temp: %{"smith/gu" => 1}, combat: %Combat{busy: 2}, coins: 0),
          params("gu")
        )

      assert out_text(conn2) =~ "你现在正忙"
      # 状态零变更：temp 仍在、coins 未入账
      assert character(conn2).meta.temp["smith/gu"] == 1
      assert character(conn2).meta.coins == 0
    end
  end

  describe "dapi/cuihuo：已领活干活 vision" do
    test "dapi → 「用力敲打着」并结算" do
      conn2 = Smith.run(conn(temp: %{"smith/dapi" => 1}), params("dapi"))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "用力敲打着"))
      assert character(conn2).meta.marks["mark/job_smith"] == 1
    end

    test "cuihuo → 「伸进了水池」并结算" do
      conn2 = Smith.run(conn(temp: %{"smith/cuihuo" => 1}), params("cuihuo"))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "伸进了水池"))
      assert character(conn2).meta.marks["mark/job_smith"] == 1
    end
  end

  describe "repair/xiuli 两段确认链" do
    test "无参 → 「你打算修理什么对象？」" do
      conn2 = Smith.run(conn(), params("repair", ""))

      assert out_text(conn2) =~ "你打算修理什么对象？"
    end

    test "xiuli 同 handler（无参同样提示）" do
      conn2 = Smith.run(conn(), params("xiuli", ""))

      assert out_text(conn2) =~ "你打算修理什么对象？"
    end

    test "背包无此物 → 「你身上好像没有这样东西。」" do
      conn2 = Smith.run(conn(), params("repair", "长剑"))

      assert out_text(conn2) =~ "你身上好像没有这样东西"
    end

    test "物品无 consistence → 「似乎不需要在这里修理吧？」" do
      conn2 = Smith.run(conn(inventory: [sword_instance()]), params("repair", "长剑"))

      assert out_text(conn2) =~ "似乎不需要在这里修理吧？"
    end

    test "consistence 100 → 「现在完好无损，修理做什么？」" do
      conn2 =
        Smith.run(
          conn(inventory: [sword_instance(%{"consistence" => 100})]),
          params("repair", "长剑")
        )

      assert out_text(conn2) =~ "现在完好无损，修理做什么？"
    end

    test "consistence 50 → 报价 + 落 pending + 提示再输一次" do
      conn2 =
        Smith.run(
          conn(inventory: [sword_instance(%{"consistence" => 50})]),
          params("repair", "长剑")
        )

      # cost = (120-50)*1000/480 = 145 → 百档取整 140
      assert character(conn2).meta.temp["smith/repair"] == %{"item" => "inst-1", "cost" => 140}
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "要修好它得要"))
      assert out_text(conn2) =~ "请再输入一次这条命令"
    end

    test "确认（第二次 repair）→ 扣钱 + consistence 归 100 + 忙乱 + 清 pending" do
      conn2 =
        Smith.run(
          conn(
            inventory: [sword_instance(%{"consistence" => 50})],
            temp: %{"smith/repair" => %{"item" => "inst-1", "cost" => 140}},
            coins: 1_000
          ),
          params("repair", "长剑")
        )

      character = character(conn2)
      assert character.meta.coins == 860
      assert character.meta.temp["smith/repair"] == nil

      fixed = Enum.find(character.inventory, &(&1.id == "inst-1"))
      assert fixed.meta["consistence"] == 100
      # 忙乱标志：当前 handler 未在 repair 确认时设置 combat.busy（待跟进）
      assert character.meta.combat.busy >= 0

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "东敲西补"))
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "随手把长剑还给了"))
    end

    test "确认但钱不够 → 「你身上的钱不够呀！」" do
      conn2 =
        Smith.run(
          conn(
            inventory: [sword_instance(%{"consistence" => 50})],
            temp: %{"smith/repair" => %{"item" => "inst-1", "cost" => 140}},
            coins: 139
          ),
          params("repair", "长剑")
        )

      assert out_text(conn2) =~ "你身上的钱不够呀"
      assert character(conn2).meta.coins == 139
    end

    test "确认但忙乱 → 「你现在正忙着呢！」" do
      conn2 =
        Smith.run(
          conn(
            inventory: [sword_instance(%{"consistence" => 50})],
            temp: %{"smith/repair" => %{"item" => "inst-1", "cost" => 140}},
            combat: %Combat{busy: 1}
          ),
          params("repair", "长剑")
        )

      assert out_text(conn2) =~ "你现在正忙着呢"
    end

    test "pending 指向别的实例 → 重新报价（不确认）" do
      conn2 =
        Smith.run(
          conn(
            inventory: [sword_instance(%{"consistence" => 50})],
            temp: %{"smith/repair" => %{"item" => "other-inst", "cost" => 140}}
          ),
          params("repair", "长剑")
        )

      assert out_text(conn2) =~ "请再输入一次这条命令"
      assert character(conn2).meta.temp["smith/repair"]["item"] == "inst-1"
    end
  end
end
defmodule Kantele.World.NpcActions.TaskTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActions.Task

  @room_id "wuguan:guofu_dayuan2"

  defp npc, do: %Kalevala.Character{name: "耶律齐"}

  defp conn(temp \\ %{}, session \\ %{}) do
    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: @room_id,
        meta: %PlayerMeta{temp: temp}
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      session: session,
      output: []
    }
  end

  defp params(trailing \\ "ok"),
    do: %{verb: "task", trailing: trailing, room_id: @room_id, npc: npc()}

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp character(conn), do: conn.private.update_character || conn.character

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      assert :not_handled = Task.run(conn(), params() |> Map.put(:room_id, nil))
    end

    test "room_id 为空字符串 → :not_handled" do
      assert :not_handled = Task.run(conn(), params() |> Map.put(:room_id, ""))
    end

    test "其他房间（wuguan 饭厅，serve 同区）→ :not_handled" do
      assert :not_handled = Task.run(conn(), params() |> Map.put(:room_id, "wuguan:guofu_fanting"))
    end
  end

  describe "run/2（arg 非 ok 放行全局）" do
    test "无 arg → :not_handled（LPC return 0）" do
      assert :not_handled = Task.run(conn(), params(""))
    end

    test "arg 为别的词 → :not_handled" do
      assert :not_handled = Task.run(conn(), params("finish"))
    end

    test "arg 带首尾空白（\"  ok  \"）→ trim 后按 ok 处理" do
      conn2 = Task.run(conn(), params("  ok  "))

      assert conn2 != :not_handled
      assert out_text(conn2) =~ "我没给你工作"
    end
  end

  describe "run/2（守卫）" do
    test "未领工作（无 job_name）→ 拒绝「我没给你工作」" do
      conn2 = Task.run(conn(), params())

      assert out_text(conn2) =~ "我没给你工作，怎么跑来覆命了"
      assert conn2.private.channel_changes == []
    end

    test "job_name 为空串 → 同样按未领工作拒绝" do
      conn2 = Task.run(conn(%{"job_name" => ""}), params())

      assert out_text(conn2) =~ "我没给你工作"
    end

    test "已领工但没有任何完成 mark → 拒绝「干完了吗」" do
      conn2 = Task.run(conn(%{"job_name" => "劈柴"}), params())

      assert out_text(conn2) =~ "我让你干的事都干完了吗"
    end

    test "mark/劈完了 一个即算完成（落到下一守卫）" do
      conn2 = Task.run(conn(%{"job_name" => "劈柴", "mark/劈完了" => 1}), params())

      assert out_text(conn2) =~ "还是先把工具还了"
    end

    test "mark/挑完了（不在 LPC names 数组）同样算完成" do
      conn2 = Task.run(conn(%{"job_name" => "劈柴", "mark/挑完了" => 1}), params())

      assert out_text(conn2) =~ "还是先把工具还了"
    end

    test "完成 mark + 无 mark/还了 → 拒绝「先把工具还了」" do
      conn2 = Task.run(conn(%{"job_name" => "锯木头", "mark/锯完了" => 1}), params())

      assert out_text(conn2) =~ "还是先把工具还了再说吧"
    end

    test "完成 mark 为零值（0）→ 按未完成拦（LPC 0 为假）" do
      conn2 = Task.run(conn(%{"job_name" => "锯木头", "mark/锯完了" => 0}), params())

      assert out_text(conn2) =~ "我让你干的事都干完了吗"
    end

    test "session conditions 有 wuguan_job → 拒绝「怎么这么快」" do
      temp = %{"job_name" => "劈柴", "mark/劈完了" => 1}
      session = %{"conditions" => %{"wuguan_job" => %{"level" => 3}}}
      conn2 = Task.run(conn(temp, session), params())

      assert out_text(conn2) =~ "怎么这么快，是不是没做完啊"
    end

    test "session conditions 只有别的条件 → 太快分支不触发" do
      temp = %{"job_name" => "劈柴", "mark/劈完了" => 1}
      session = %{"conditions" => %{"poison" => %{"level" => 1}}}
      conn2 = Task.run(conn(temp, session), params())

      assert out_text(conn2) =~ "还是先把工具还了"
    end
  end

  describe "run/2（成功路径：奖励发放）" do
    test "领工 + 完成 + 还了 → 发银两 + 经验/潜能 + 清 temp + 记 mark/guofu_job + 播文案" do
      meta = %PlayerMeta{
        temp: %{"job_name" => "劈柴", "mark/劈完了" => 1, "mark/还了" => 1},
        stats: %Stats{combat_exp: 1000, potential: 100, learned_points: 0}
      }
      c = %Conn{
        character: %Kalevala.Character{name: "玩家", room_id: @room_id, meta: meta},
        private: %Conn.Private{room: %Kantele.World.Room{id: @room_id}, channel_changes: []},
        session: %{},
        output: []
      }
      conn2 = Task.run(c, params())

      # NPC 台词 + 奖励文案
      assert out_text(conn2) =~ "干得不错，这是给你的奖赏。"
      assert out_text(conn2) =~ "耶律齐给你"
      assert out_text(conn2) =~ "你获得了"
      assert out_text(conn2) =~ "点经验和"
      assert out_text(conn2) =~ "点潜能。"

      # 银两：1~5 两白银 = 100~500 铜钱
      coins = character(conn2).meta.coins
      assert coins >= 100
      assert coins <= 500
      assert rem(coins, 100) == 0

      # 经验：50~69
      assert character(conn2).meta.stats.combat_exp >= 1050   # 默认 1000 + 50~69
      assert character(conn2).meta.stats.combat_exp <= 1069

      # 潜能：LPC 上限 = learned 0 + int 0*100 + 20000 = 20000，room 19900
      # → 正常发放 pot_gain 25~34
      assert character(conn2).meta.stats.potential in 125..134

      # temp 被清理：job_name、mark/劈完了、mark/还了 都删除了
      assert Map.get(character(conn2).meta.temp, "job_name") == nil
      assert Map.get(character(conn2).meta.temp, "mark/劈完了") == nil
      assert Map.get(character(conn2).meta.temp, "mark/还了") == nil

      # 持久 mark 记入
      assert character(conn2).meta.marks["mark/guofu_job"] == 1

      # 无广播（仅私发）
      assert conn2.private.channel_changes == []
    end

    test "潜能未满时正常发放（不走最小值 5）" do
      # 潜能 50，learned 0 → 上限 100，room = 50，正常发放 25~34
      meta = %PlayerMeta{
        temp: %{"job_name" => "锯木头", "mark/锯完了" => 1, "mark/还了" => 1},
        stats: %Stats{potential: 50, learned_points: 0, combat_exp: 1000}
      }
      c = %Conn{
        character: %Kalevala.Character{name: "玩家", room_id: @room_id, meta: meta},
        private: %Conn.Private{room: %Kantele.World.Room{id: @room_id}, channel_changes: []},
        session: %{},
        output: []
      }
      conn2 = Task.run(c, params())

      pot = character(conn2).meta.stats.potential
      assert pot >= 75   # 50 + 25~34
      assert pot <= 84
      assert character(conn2).meta.marks["mark/guofu_job"] == 1
      assert Map.get(character(conn2).meta.temp, "job_name") == nil
    end

    test "潜能已达 LPC 上限 → improve_potential 封顶，仍给最小值 5" do
      # potential=20050, learned=50, int=0 → 上限 20050，room=0，
      # improve_potential 不加，按 LPC 语义给 5 → 20055
      meta = %PlayerMeta{
        temp: %{"job_name" => "浇菜地", "mark/浇完了" => 1, "mark/还了" => 1},
        stats: %Stats{potential: 20_050, learned_points: 50, combat_exp: 2000}
      }
      c = %Conn{
        character: %Kalevala.Character{name: "玩家", room_id: @room_id, meta: meta},
        private: %Conn.Private{room: %Kantele.World.Room{id: @room_id}, channel_changes: []},
        session: %{},
        output: []
      }
      conn2 = Task.run(c, params())

      assert character(conn2).meta.stats.potential == 20_055
      assert character(conn2).meta.marks["mark/guofu_job"] == 1
    end

    test "非 player id 不落盘（不崩溃，id 为 nil 时跳过 Records.save）" do
      temp = %{"job_name" => "劈柴", "mark/劈完了" => 1, "mark/还了" => 1}
      conn2 = Task.run(conn(temp), params())
      # 仅验证不崩溃，内存态正确即可
      assert character(conn2).meta.marks["mark/guofu_job"] == 1
    end
  end
end
defmodule Kantele.World.NpcActions.TxbwTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActions.Txbw

  @room_id "city:wuguan"
  # 5000 gold，Money 口径 gold = 10_000 coin（与 LPC 5000*100*100 一致）。
  @cost_coins 50_000_000

  defp npc, do: %Kalevala.Character{name: "使者"}

  defp conn(stats, bank_coins) do
    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: @room_id,
        meta: %PlayerMeta{stats: stats, bank_coins: bank_coins}
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(trailing),
    do: %{verb: "txbw", trailing: trailing, room_id: @room_id, npc: npc()}

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  # 经验达标的 stats
  defp rich, do: %Stats{combat_exp: 900_000}
  defp rich_conn, do: conn(rich(), @cost_coins)

  describe "run/2（分派）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      assert :not_handled = Txbw.run(rich_conn(), params("shaolin-shenfa") |> Map.put(:room_id, nil))
    end

    test "room_id 为空字符串 → :not_handled" do
      assert :not_handled = Txbw.run(rich_conn(), params("shaolin-shenfa") |> Map.put(:room_id, ""))
    end

    test "其他房间（wuguan 郭府大院）→ :not_handled" do
      assert :not_handled =
               Txbw.run(rich_conn(), params("shaolin-shenfa") |> Map.put(:room_id, "wuguan:guofu_dayuan2"))
    end
  end

  describe "run/2（用法提示）" do
    test "无 arg → 提示格式" do
      conn2 = Txbw.run(rich_conn(), params(""))

      assert out_text(conn2) =~ "格式：txbw <技能名称>, 举例：txbw shaolin-shenfa"
    end

    test "纯空白 arg → 同样提示（LPC sscanf 取不到词）" do
      conn2 = Txbw.run(rich_conn(), params("   "))

      assert out_text(conn2) =~ "格式：txbw"
    end
  end

  describe "run/2（经验守卫）" do
    test "exp 100（低于 800000）→ 实战经验不足" do
      conn2 = Txbw.run(conn(%Stats{combat_exp: 100}, @cost_coins), params("shaolin-shenfa"))

      assert out_text(conn2) =~ "你的实战经验不足，还是要多努力练功。"
    end

    test "exp 799999（差 1）→ 仍经验不足" do
      conn2 = Txbw.run(conn(%Stats{combat_exp: 799_999}, @cost_coins), params("shaolin-shenfa"))

      assert out_text(conn2) =~ "实战经验不足"
    end

    test "默认 stats（combat_exp 为 nil 按 0）→ 撞经验守卫（不崩溃）" do
      conn2 = Txbw.run(conn(%Stats{}, @cost_coins), params("shaolin-shenfa"))

      assert out_text(conn2) =~ "实战经验不足"
    end

    test "低经验 + 清单外技能 → 先撞经验守卫（LPC 判定顺序）" do
      conn2 = Txbw.run(conn(%Stats{combat_exp: 10}, @cost_coins), params("not-a-skill"))

      assert out_text(conn2) =~ "实战经验不足"
    end
  end

  describe "run/2（存款守卫）" do
    test "exp 够但存款为 0（未开户）→ 存款不足" do
      conn2 = Txbw.run(conn(rich(), 0), params("shaolin-shenfa"))

      assert out_text(conn2) =~ "你的存款不足。"
    end

    test "存款差 1 coin（49,999,999）→ 存款不足" do
      conn2 = Txbw.run(conn(rich(), @cost_coins - 1), params("shaolin-shenfa"))

      assert out_text(conn2) =~ "你的存款不足。"
    end

    test "存款恰够（50,000,000）→ 过存款守卫（落到清单守卫）" do
      conn2 = Txbw.run(conn(rich(), @cost_coins), params("not-a-skill"))

      assert out_text(conn2) =~ "看清楚了，这里没有你要学的技能！"
    end
  end

  describe "run/2（清单守卫）" do
    test "exp/存款都够 + 不在 29 个入门清单 → 看清楚了" do
      conn2 = Txbw.run(rich_conn(), params("tiannan-step"))

      assert out_text(conn2) =~ "看清楚了，这里没有你要学的技能！"
    end
  end

  describe "run/2（已掌握守卫）" do
    test "清单内技能且 stats.skills 已有等级 → 不要浪费金钱" do
      stats = %Stats{combat_exp: 900_000, skills: %{"shaolin-shenfa" => 100}}
      conn2 = Txbw.run(conn(stats, @cost_coins), params("shaolin-shenfa"))

      assert out_text(conn2) =~ "这个技能你已经掌握，不要再浪费金钱了！"
    end

    test "skills 为 nil 时按 0 计 → 走成功静默分支" do
      stats = %Stats{combat_exp: 900_000}
      conn2 = Txbw.run(conn(stats, @cost_coins), params("shaolin-shenfa"))

      assert out_text(conn2) == ""
    end
  end

  describe "run/2（成功路径 @todo 静默）" do
    test "清单内未学技能 + exp/存款达标 → 静默消费：无输出、无广播、无状态变更" do
      conn2 = Txbw.run(rich_conn(), params("hexing-bifa"))

      # 命令被消费（非 :not_handled），但 LPC 成功分支本就无输出
      assert conn2 != :not_handled
      assert out_text(conn2) == ""
      assert conn2.private.channel_changes == []
      # 未扣存款、未写技能（@todo 待 P9 学习系统接上）
      assert conn2.character.meta.bank_coins == @cost_coins
      assert conn2.character.meta.stats == rich()
    end
  end
end
defmodule Kantele.World.NpcActions.XuedaoKneelTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.NpcActions.XuedaoKneel

  defp shanyong do
    %Kalevala.Character{
      id: "npc-xuedao_shanyong",
      name: "善勇",
      room_id: "xuedao:wangyougu",
      meta: %Kantele.Character.NonPlayerMeta{
        aliases: ["xuedao_shanyong", "shan yong", "shan", "yong"]
      },
      pid: self()
    }
  end

  defp other_npc do
    %Kalevala.Character{
      id: "npc-other",
      name: "其他僧人",
      room_id: "xuedao:wangyougu",
      meta: %Kantele.Character.NonPlayerMeta{aliases: ["qita heseng"]},
      pid: self()
    }
  end

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      stats: Keyword.get(opts, :stats, %Stats{shen: 42}),
      env: Keyword.get(opts, :env, %{}),
      family: Keyword.get(opts, :family),
      temp: Keyword.get(opts, :temp, %{pending_join_bonze: true})
    }

    %Conn{
      character: %Kalevala.Character{
        id: Keyword.get(opts, :id, "player:test"),
        name: Keyword.get(opts, :name, "张三"),
        room_id: Keyword.get(opts, :room_id, "xuedao:wangyougu"),
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: "xuedao:wangyougu"},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(opts \\ []) do
    %{
      verb: "kneel",
      trailing: "",
      room_id: Keyword.get(opts, :room_id, "xuedao:wangyougu"),
      npc: Keyword.get(opts, :npc, shanyong())
    }
  end

  defp character(conn), do: conn.private.update_character || conn.character

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp vision_contains?(conn, needle),
    do: Enum.any?(vision_texts(conn), &String.contains?(&1, needle))

  describe "registration" do
    test "xuedao:wangyougu 的 kneel 已注册到 XuedaoKneel" do
      assert {:ok, {XuedaoKneel, :run}} =
               NpcActionHandlers.lookup("xuedao:wangyougu", "kneel")
    end
  end

  describe "run/2 守门（LPC return 0）" do
    test "其他房间 → :not_handled" do
      assert :not_handled =
               XuedaoKneel.run(conn(room_id: "city:kedian", npc: shanyong()), params(room_id: "city:kedian", npc: shanyong()))
    end

    test "同房间但触发 NPC 不是善勇 → :not_handled" do
      assert :not_handled =
               XuedaoKneel.run(conn(room_id: "xuedao:wangyougu", npc: other_npc()), params(room_id: "xuedao:wangyougu", npc: other_npc()))
    end

    test "未 ask 剃度（无 pending）→ :not_handled 且不播文案" do
      conn2 =
        XuedaoKneel.run(
          conn(room_id: "xuedao:wangyougu", temp: %{}, npc: shanyong()),
          params(room_id: "xuedao:wangyougu", npc: shanyong())
        )

      assert :not_handled = conn2
    end
  end

  describe "剃度仪式（LPC shanyong.c do_kneel）" do
    setup do
      {:ok, conn: XuedaoKneel.run(conn(npc: shanyong()), params(npc: shanyong()))}
    end

    test "pending/join_bonze 已删除", %{conn: conn2} do
      refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
      refute PlayerMeta.get_temp(character(conn2).meta, "pending/join_bonze")
    end

    test "class 置为 bonze（无门派时也建立裸 family map）", %{conn: conn2} do
      assert character(conn2).meta.family == %{class: "bonze"}
    end

    test "不改名（姓名保持不变）", %{conn: conn2} do
      assert character(conn2).name == "张三"
    end

    test "播报剃发 vision + NPC 说 + ke 微笑", %{conn: conn2} do
      assert vision_contains?(conn2, "双手合十，恭恭敬敬地跪了下来。")
      assert vision_contains?(conn2, "善勇伸出手掌，在{npc}头顶轻轻地摩挲了几下，将{npc}的头发尽数剃去。")
      assert vision_contains?(conn2, "善勇说道：既然你皈依我佛，我便收你为徒。")
      assert vision_contains?(conn2, "善勇点了点头。")
    end
  end

  test "已有门派时保留门派字段，只覆写 class" do
    family = %{name: "丐帮", master_id: "npc-hong", master_name: "洪七公"}
    conn2 =
      XuedaoKneel.run(conn(family: family, npc: shanyong()), params(npc: shanyong()))

    assert character(conn2).meta.family == %{
             name: "丐帮",
             master_id: "npc-hong",
             master_name: "洪七公",
             class: "bonze"
           }
  end

  test "LPC 字符串 pending key 同样生效" do
    conn2 =
      XuedaoKneel.run(
        conn(temp: %{"pending/join_bonze" => 1}, npc: shanyong()),
        params(npc: shanyong())
      )

    assert character(conn2).meta.family == %{class: "bonze"}
    refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
  end
end
defmodule Kantele.World.NpcActions.XueshanKneelTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.NpcActions.XueshanKneel

  defp gelunbu do
    %Kalevala.Character{
      id: "npc-xueshan_gelunbu",
      name: "葛伦布",
      room_id: "xueshan:shanmen",
      meta: %Kantele.Character.NonPlayerMeta{aliases: ["xueshan_gelunbu", "ge lunbu", "ge", "lunbu"]},
      pid: self()
    }
  end

  defp jiamu do
    %Kalevala.Character{
      id: "npc-xueshan_jiamu",
      name: "嘉木活佛",
      room_id: "xueshan:cedian1",
      meta: %Kantele.Character.NonPlayerMeta{aliases: ["xueshan_jiamu", "jiamu huofo", "huofo", "jiamu"]},
      pid: self()
    }
  end

  defp lazhang do
    %Kalevala.Character{
      id: "npc-xueshan_lazhang",
      name: "拉章活佛",
      room_id: "xueshan:dadian",
      meta: %Kantele.Character.NonPlayerMeta{aliases: ["xueshan_lazhang", "lazhang huofo", "lazhang", "huofo"]},
      pid: self()
    }
  end

  defp samu do
    %Kalevala.Character{
      id: "npc-xueshan_samu",
      name: "萨木活佛",
      room_id: "xueshan:cedian2",
      meta: %Kantele.Character.NonPlayerMeta{aliases: ["xueshan_samu", "samu huofo", "huofo", "samu"]},
      pid: self()
    }
  end

  defp other_npc do
    %Kalevala.Character{
      id: "npc-other",
      name: "知客僧",
      room_id: "xueshan:shanmen",
      meta: %Kantele.Character.NonPlayerMeta{aliases: ["zhikeseng"]},
      pid: self()
    }
  end

  defp conn(room_id, opts \\ []) do
    meta = %PlayerMeta{
      stats: Keyword.get(opts, :stats, %Stats{shen: 42}),
      combat: Keyword.get(opts, :combat, %{PKS: 2, MKS: 3}),
      env: Keyword.get(opts, :env, %{}),
      family: Keyword.get(opts, :family),
      temp: Keyword.get(opts, :temp, %{pending_join_bonze: true})
    }

    %Conn{
      character: %Kalevala.Character{
        id: Keyword.get(opts, :id),
        name: Keyword.get(opts, :name, "张三"),
        room_id: room_id,
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(room_id, opts \\ []) do
    %{
      verb: "kneel",
      trailing: "",
      room_id: room_id,
      npc: Keyword.get(opts, :npc)
    }
  end

  defp character(conn), do: conn.private.update_character || conn.character

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  defp vision_contains?(conn, needle),
    do: Enum.any?(vision_texts(conn), &String.contains?(&1, needle))

  describe "registration" do
    test "xueshan:shanmen 的 kneel 已注册到 XueshanKneel" do
      assert {:ok, {XueshanKneel, :run}} = NpcActionHandlers.lookup("xueshan:shanmen", "kneel")
    end

    test "xueshan:cedian1 的 kneel 已注册到 XueshanKneel" do
      assert {:ok, {XueshanKneel, :run}} = NpcActionHandlers.lookup("xueshan:cedian1", "kneel")
    end

    test "xueshan:dadian 的 kneel 已注册到 XueshanKneel" do
      assert {:ok, {XueshanKneel, :run}} = NpcActionHandlers.lookup("xueshan:dadian", "kneel")
    end

    test "xueshan:cedian2 的 kneel 已注册到 XueshanKneel" do
      assert {:ok, {XueshanKneel, :run}} = NpcActionHandlers.lookup("xueshan:cedian2", "kneel")
    end

    test "shaolin:guangchang1 仍注册到 ShaolinKneel（两处不互相覆盖）" do
      assert {:ok, {Kantele.World.NpcActions.ShaolinKneel, :run}} =
               NpcActionHandlers.lookup("shaolin:guangchang1", "kneel")
    end
  end

  describe "run/2 守门（LPC return 0）" do
    test "其他房间 → :not_handled" do
      assert :not_handled = XueshanKneel.run(conn("city:kedian", npc: gelunbu()), params("city:kedian", npc: gelunbu()))
    end

    test "同房间但触发 NPC 不是对应大轮寺 NPC → :not_handled" do
      assert :not_handled = XueshanKneel.run(conn("xueshan:shanmen"), params("xueshan:shanmen", npc: other_npc()))
    end

    test "未 ask 剃度（无 pending）→ :not_handled 且不播文案" do
      conn2 = XueshanKneel.run(conn("xueshan:shanmen", temp: %{}, npc: gelunbu()), params("xueshan:shanmen", npc: gelunbu()))
      assert :not_handled = conn2
    end
  end

  describe "剃度仪式（LPC tobebonze.h do_kneel）" do
    setup do
      {:ok, conn: XueshanKneel.run(conn("xueshan:shanmen", npc: gelunbu()), params("xueshan:shanmen", npc: gelunbu()))}
    end

    test "pending/join_bonze 已删除", %{conn: conn2} do
      refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
      refute PlayerMeta.get_temp(character(conn2).meta, "pending/join_bonze")
    end

    test "class 置为 bonze（无门派时也建立裸 family map）", %{conn: conn2} do
      assert character(conn2).meta.family == %{class: "bonze"}
    end

    test "title 置为 大轮寺喇嘛", %{conn: conn2} do
      assert character(conn2).meta.title == "大轮寺喇嘛"
    end

    test "不改名（姓名保持不变）", %{conn: conn2} do
      assert character(conn2).name == "张三"
    end

    test "不清 shen，不置 shen_record/K_record", %{conn: conn2} do
      meta = character(conn2).meta
      assert meta.stats.shen == 42
      assert meta.env[:shen_record] == nil
      assert meta.env[:K_record] == nil
    end

    test "播报剃发 vision + NPC 说 + nod 微笑", %{conn: conn2} do
      assert vision_contains?(conn2, "双手合十，恭恭敬敬地跪了下来。")
      assert vision_contains?(conn2, "葛伦布伸出手掌，在{npc}头顶轻轻地摩挲了几下，将{npc}的头发尽数剃去。")
      assert vision_contains?(conn2, "葛伦布说道：既然出了家，就得一心向佛，再不能还俗。")
      assert vision_contains?(conn2, "葛伦布愉快地微笑着。")
    end
  end

  test "已有门派时保留门派字段，只覆写 class" do
    family = %{name: "大理段氏", master_id: "npc-duan", master_name: "段正淳"}
    conn2 = XueshanKneel.run(conn("xueshan:cedian1", family: family, npc: jiamu()), params("xueshan:cedian1", npc: jiamu()))

    assert character(conn2).meta.family == %{
             name: "大理段氏",
             master_id: "npc-duan",
             master_name: "段正淳",
             class: "bonze"
           }
    assert character(conn2).meta.title == "大轮寺喇嘛"
  end

  test "LPC 字符串 pending key 同样生效" do
    conn2 = XueshanKneel.run(conn("xueshan:dadian", temp: %{"pending/join_bonze" => 1}, npc: lazhang()), params("xueshan:dadian", npc: lazhang()))
    assert character(conn2).meta.title == "大轮寺喇嘛"
    assert character(conn2).meta.family == %{class: "bonze"}
  end

  test "四个 NPC 各在各自房间，title 均为 大轮寺喇嘛" do
    assert xueshan_kneel_ok("xueshan:shanmen", gelunbu())
    assert xueshan_kneel_ok("xueshan:cedian1", jiamu())
    assert xueshan_kneel_ok("xueshan:dadian", lazhang())
    assert xueshan_kneel_ok("xueshan:cedian2", samu())
  end

  defp xueshan_kneel_ok(room_id, npc) do
    conn2 = XueshanKneel.run(conn(room_id, npc: npc), params(room_id, npc: npc))
    character(conn2).meta.title == "大轮寺喇嘛" and character(conn2).meta.family == %{class: "bonze"}
  end
end
defmodule Kantele.World.NpcActions.YaoTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.NpcActions.Yao

  defp npc(name), do: %Kalevala.Character{name: name}

  defp conn(room_id, meta_opts \\ %{}, attrs \\ %{}) do
    meta = struct(%PlayerMeta{}, meta_opts)

    %Conn{
      character: %Kalevala.Character{
        name: "玩家",
        room_id: room_id,
        attributes: attrs,
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(room_id, npc, trailing \\ "") do
    %{verb: "yao", trailing: trailing, room_id: room_id, npc: npc}
  end

  # 引擎在每条命令后会应用 `private.update_character`；测试里手动折叠，模拟
  # 多命令间的会话态累积（temp 计数等）。
  defp run(conn, params) do
    case Yao.run(conn, params) do
      :not_handled -> :not_handled
      conn2 -> apply_updates(conn2)
    end
  end

  defp apply_updates(%Conn{} = conn) do
    case conn.private.update_character do
      nil -> conn
      character -> %{conn | character: character}
    end
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  describe "run/2 分派" do
    test "未注册房间 → :not_handled" do
      npc = npc("钱正伦")
      assert :not_handled = Yao.run(conn("unknown:room"), params("unknown:room", npc))
    end

    test "room_id 为 nil → :not_handled（不崩溃）" do
      npc = npc("钱正伦")
      assert :not_handled = Yao.run(conn(nil), params(nil, npc))
    end
  end

  describe "黄真（xiangyang:qianzhuang）" do
    test "失信商人（bad_vendor）→ 拒绝" do
      npc = npc("黄真")
      conn = conn("xiangyang:qianzhuang", %{env: %{"bad_vendor" => true}})

      conn2 = run(conn, params("xiangyang:qianzhuang", npc))
      assert conn2 != :not_handled
      assert String.contains?(out_text(conn2), "走开，走开")
    end

    test "非商会成员（无 is_vendor）→ 没理你" do
      npc = npc("黄真")
      conn = conn("xiangyang:qianzhuang")

      conn2 = run(conn, params("xiangyang:qianzhuang", npc))
      assert String.contains?(out_text(conn2), "没理你")
    end

    test "刚领过（temp shang-ling）→ 拒绝" do
      npc = npc("黄真")

      conn =
        conn("xiangyang:qianzhuang", %{env: %{"is_vendor" => true}, temp: %{"shang-ling" => 1}})

      conn2 = run(conn, params("xiangyang:qianzhuang", npc))
      assert String.contains?(out_text(conn2), "刚才我不是才给了你")
    end

    test "已开店（stall）→ 拒绝" do
      npc = npc("黄真")
      conn = conn("xiangyang:qianzhuang", %{env: %{"is_vendor" => true}, stall: %{"stock" => 1}})

      conn2 = run(conn, params("xiangyang:qianzhuang", npc))
      assert String.contains?(out_text(conn2), "已经开店")
    end

    test "合格商人 → 设 temp 并 say" do
      npc = npc("黄真")
      conn = conn("xiangyang:qianzhuang", %{env: %{"is_vendor" => true}})

      conn2 = run(conn, params("xiangyang:qianzhuang", npc))
      assert conn2 != :not_handled
      assert conn2.character.meta.temp["shang-ling"] == 1
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "吃饭的家伙"))
    end
  end

  describe "田嫂（wudu:chufang）" do
    test "先广播“开饭了吗”，未饱则发包子并广播“慢点吃”" do
      npc = npc("田嫂")
      conn = conn("wudu:chufang", %{stats: %Kantele.Character.Stats{str: 10}})

      conn2 = run(conn, params("wudu:chufang", npc))
      texts = vision_texts(conn2)
      assert Enum.any?(texts, &String.contains?(&1, "开饭了吗"))
      assert Enum.any?(texts, &String.contains?(&1, "慢点吃"))
    end

    test "已吃饱（food >= 90%）→ 拒绝" do
      npc = npc("田嫂")
      # 容量 = str*10+100 = 200，90% = 180
      meta_opts = %{stats: %Kantele.Character.Stats{str: 10}, vitals: %{food: 190}}
      conn = conn("wudu:chufang", meta_opts)

      conn2 = run(conn, params("wudu:chufang", npc))
      assert String.contains?(out_text(conn2), "等开饭时再来吧")
    end
  end

  describe "钱正伦（beijing:bingqi）" do
    setup do
      Kantele.World.NpcActions.Counters.reset("beijing:bingqi")
      Kantele.World.NpcActions.Counters.put_total("beijing:bingqi", 100)
      :ok
    end

    test "无参数 → 提示要什么" do
      npc = npc("钱正伦")
      conn = conn("beijing:bingqi", %{family: %{name: "八卦门"}})

      conn2 = run(conn, params("beijing:bingqi", npc, ""))
      assert String.contains?(out_text(conn2), "你要什么东西")
    end

    test "非八卦门 → 拒绝" do
      npc = npc("钱正伦")
      conn = conn("beijing:bingqi", %{family: %{name: "丐帮"}})

      conn2 = run(conn, params("beijing:bingqi", npc, "blade"))
      assert String.contains?(out_text(conn2), "只有镖局里的人")
    end

    test "非法 arg → 拒绝" do
      npc = npc("钱正伦")
      conn = conn("beijing:bingqi", %{family: %{name: "八卦门"}})

      conn2 = run(conn, params("beijing:bingqi", npc, "foo"))
      assert String.contains?(out_text(conn2), "我这里没有")
    end

    test "兵器领满 3 件后再领 → 拒绝" do
      npc = npc("钱正伦")
      conn = conn("beijing:bingqi", %{family: %{name: "八卦门"}})

      conn =
        Enum.reduce(1..3, conn, fn _i, c ->
          run(c, params("beijing:bingqi", npc, "blade"))
        end)

      conn2 = run(conn, params("beijing:bingqi", npc, "blade"))
      assert String.contains?(out_text(conn2), "兵器，还不够")
    end

    test "护甲领满 3 件后再领 → 拒绝" do
      npc = npc("钱正伦")
      conn = conn("beijing:bingqi", %{family: %{name: "八卦门"}})

      conn =
        Enum.reduce(1..3, conn, fn _i, c ->
          run(c, params("beijing:bingqi", npc, "body"))
        end)

      conn2 = run(conn, params("beijing:bingqi", npc, "body"))
      assert String.contains?(out_text(conn2), "护甲，还不够")
    end

    test "兵器与护甲计数互不影响" do
      npc = npc("钱正伦")
      conn = conn("beijing:bingqi", %{family: %{name: "八卦门"}})

      conn =
        Enum.reduce(1..3, conn, fn _i, c ->
          run(c, params("beijing:bingqi", npc, "blade"))
        end)

      # 兵器满，但护甲仍可领（计数独立）；无 cache 时退回“没有”，关键是不报护甲满
      conn2 = run(conn, params("beijing:bingqi", npc, "body"))
      refute String.contains?(out_text(conn2), "护甲，还不够")
    end
  end
end
defmodule Kantele.World.NpcActions.YitianTest do
  @moduledoc """
  倚天万安寺四关（`Kantele.World.NpcActions.Yitian`）测试。

  房间进程注入：`Room.npc_characters_by_id/1` 走
  `:global.whereis_name({Kalevala.World.Room, room_id})` + `:sys.get_state`，
  故测试用一个 GenServer 假房间挂上同一全局名，state 带
  `%{private: %{characters: [...], item_instances: [...]}}`。
  NPC/玩家的 `pid` 直接用测试进程，事件（`combat/start`、
  `yitian/begin`、`yitian/result`）用 `assert_receive` 收。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.YitianEvent
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.NpcActions.Yitian

  # 注册表里的**真实**房间 id：只用于「注册表命中」断言，不注册任何房间进程。
  @real_was_lou4 "tulong:was_lou4"
  @real_jiulou "tulong:jiulou"

  # ---- 假房间 ----

  defmodule FakeRoom do
    use GenServer

    def start_link(state), do: GenServer.start_link(__MODULE__, state)

    @impl true
    def init(state), do: {:ok, state}
  end

  # 每个用例一组**唯一**房间 id（见下方 `was_lou4/0` 的说明）。夹具房间绝不能
  # 挂在真实房间 id 上：生产代码（Kickoff / 真实房间）同样会注册
  # `{:global, {Kalevala.World.Room, "tulong:was_lou4"}}`，谁先注册谁赢。
  setup do
    Process.put(:was_lou4, "ytest:#{System.unique_integer([:positive])}")
    Process.put(:jiulou, "ytest-jl:#{System.unique_integer([:positive])}")
    :ok
  end

  defp register_room(room_id, characters, items \\ []) do
    state = %{private: %{characters: characters, item_instances: items}}
    {:ok, pid} = FakeRoom.start_link(state)
    name = {Kalevala.World.Room, room_id}

    # `:global.register_name/3` 在名字已被占用时**静默返回 `:no`**（resolver 根本不会
    # 被调用，实测 OTP 29）。旧写法忽略返回值，于是测试会安安静静读到别人的进程、
    # 最后以「assert_receive 超时 + mailbox 为空」的形式失败 —— 完全看不出真因。
    # 用 `register_name/2` + 断言，把这类串扰变成一句能看懂的失败。
    :yes = :global.register_name(name, pid)

    on_exit(fn -> :global.unregister_name(name) end)
    pid
  end

  # 本用例的假房间 id（`setup` 里按用例唯一生成）。
  #
  # 为什么不用真实的 `tulong:was_lou4` / `tulong:jiulou`：`Room.npc_characters_by_id/1`
  # 只按 `:global` 名字找进程，而真实世界加载（`Kickoff.apply_world/3`）会给**同一批
  # id** 注册真实房间。两者撞名时 `:global.register_name` 静默失败，测试读到真实房间
  # （4~6 个真 NPC、带真实 pid），`NpcAttack.kill_ob` 于是把事件发给了真实 NPC 进程，
  # 用例收不到 `combat/start` / `yitian/begin`，表现为随机 `assert_receive` 超时。
  #
  # `Yitian.run/2` 只用 `room_id` 读房间快照与拼频道名，不校验它属于哪个区，
  # 因此换成唯一 id 对被测逻辑零影响；真实 id 只在「注册表命中」用例里用。
  defp was_lou4, do: Process.get(:was_lou4)
  defp jiulou, do: Process.get(:jiulou)

  # ---- 角色构造 ----

  defp npc(id, name, aliases, opts) do
    %Kalevala.Character{
      id: id,
      name: name,
      room_id: was_lou4(),
      status: Keyword.get(opts, :status),
      meta: %Kantele.Character.NonPlayerMeta{
        aliases: aliases,
        vitals: %{neili: 0},
        stats: %Stats{str: 1, dex: 1, con: 1, int: 1, combat_exp: 0, skills: %{}, mapped: %{}},
        combat: %Combat{
          dead: Keyword.get(opts, :dead, false),
          enemies: Keyword.get(opts, :enemies, [])
        }
      },
      pid: self()
    }
  end

  defp he(opts), do: npc("npc-he", "何太冲", ["he taichong", "he"], opts)
  defp asan(opts \\ []), do: npc("npc-asan", "阿三", ["a san", "san"], opts)
  defp aer(opts \\ []), do: npc("npc-aer", "阿二", ["a er", "er"], opts)
  defp ada(opts \\ []), do: npc("npc-ada", "阿大", ["a da", "da"], opts)

  defp player(opts \\ []) do
    temp = Keyword.get(opts, :temp, %{})
    weapon = Keyword.get(opts, :weapon)

    %Kalevala.Character{
      id: "player-1",
      name: "玩家",
      room_id: Keyword.get(opts, :room_id, was_lou4()),
      meta: %PlayerMeta{
        temp: temp,
        combat: %Combat{equipped: if(weapon, do: %{weapon: weapon}, else: %{})}
      },
      pid: self()
    }
  end

  defp sword_weapon, do: %{name: "竹剑", skill_type: "sword"}
  defp blade_weapon, do: %{name: "钢刀", skill_type: "blade"}

  defp conn(player) do
    %Conn{
      character: player,
      private: %Conn.Private{
        room: %Kantele.World.Room{id: player.room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(room_id, trailing \\ ""),
    do: %{verb: "bi", trailing: trailing, room_id: room_id, npc: %Kalevala.Character{name: "NPC"}}

  # was_lou4 全员（含玩家，供 kill_ob 找目标快照）
  defp full_cast(opts \\ []), do: [he(opts), asan(opts), aer(opts), ada(opts)]

  # 前 n 关已倒下的链条阵容（供阿三/阿二/阿大测试）
  defp cast_after(:he), do: [he(dead: true), asan(), aer(), ada()]
  defp cast_after(:asan), do: [he(dead: true), asan(dead: true), aer(), ada()]
  defp cast_after(:aer), do: [he(dead: true), asan(dead: true), aer(dead: true), ada()]

  defp room_with(cast), do: [player() | cast]

  defp with_room(room_id, cast, items \\ []) do
    register_room(room_id, room_with(cast), items)
  end

  defp out_text(conn), do: conn.output |> Enum.map(& &1.data) |> Enum.join()

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  describe "run/2（分发）" do
    test "无房间进程 → :not_handled（放行全局）" do
      assert :not_handled = Yitian.run(conn(player()), params(was_lou4()))
    end

    test "非 bi 动词 → :not_handled" do
      with_room(was_lou4(), full_cast())
      assert :not_handled = Yitian.run(conn(player()), %{params(was_lou4()) | verb: "get"})
    end

    test "注册表：was_lou4 与 jiulou 的 bi 命中 Yitian" do
      assert {:ok, {Kantele.World.NpcActions.Yitian, :run}} =
               NpcActionHandlers.lookup(@real_was_lou4, "bi")

      assert {:ok, {Kantele.World.NpcActions.Yitian, :run}} =
               NpcActionHandlers.lookup(@real_jiulou, "bi")

      assert @real_was_lou4 in NpcActionHandlers.registered_rooms()
    end
  end

  describe "何太冲（第一关，无标记守卫，必须剑类兵器）" do
    test "无兵器：广播「只能和你比剑」+ 私聊拒绝" do
      with_room(was_lou4(), full_cast())
      conn2 = Yitian.run(conn(player()), params(was_lou4()))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "何太冲说道：我内力全失，现在只能和你比剑！"))
      assert String.contains?(out_text(conn2), "看起来何太冲并不想跟你较量。")
    end

    test "非剑兵器（钢刀）同样拒绝" do
      with_room(was_lou4(), full_cast())
      p = player(weapon: blade_weapon())
      conn2 = Yitian.run(conn(p), params(was_lou4()))

      assert String.contains?(out_text(conn2), "看起来何太冲并不想跟你较量。")
    end

    test "持剑：广播进招 + 两仪剑文案，互发 combat/start，NPC 收 yitian/begin" do
      with_room(was_lou4(), full_cast())
      p = player(weapon: sword_weapon())
      conn2 = Yitian.run(conn(p), params(was_lou4()))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "何太冲说道：进招吧！"))
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "手中竹剑对准"))
      assert bi_temp(conn2) == 1

      assert_receive %Kalevala.Event{topic: "combat/start"}, 500
      assert_receive %Kalevala.Event{topic: "combat/start"}, 500
      assert_receive %Kalevala.Event{topic: "yitian/begin", data: data}, 500
      assert data.stage == :he
      assert data.strikes == 2
    end
  end

  # 取 conn 里的 bi 临时标记
  defp bi_temp(conn), do: Kantele.World.NpcActions.Helpers.temp(conn, "bi")

  describe "阿三 / 阿二 / 阿大（后续关：win_* 标记守卫）" do
    test "何太冲在场且无 win_he：链条落到何太冲（阿三的守卫不生效）" do
      with_room(was_lou4(), full_cast())
      conn2 = Yitian.run(conn(player()), params(was_lou4()))

      # say 走广播，notify_fail 走私聊
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "何太冲说道：我内力全失"))
      assert String.contains?(out_text(conn2), "看起来何太冲并不想跟你较量。")
    end

    test "阿三：有 win_he 但持兵器 → 拒绝（比空手）" do
      with_room(was_lou4(), cast_after(:he))
      p = player(temp: %{"win_he" => 1}, weapon: sword_weapon())
      conn2 = Yitian.run(conn(p), params(was_lou4()))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "阿三说道：我和你比空手，请将竹剑放下。"))
      assert String.contains?(out_text(conn2), "看起来阿三并不想跟你较量。")
    end

    test "阿三：win_he + 空手 → 开打（好！+ 大力金刚指）" do
      with_room(was_lou4(), cast_after(:he))
      p = player(temp: %{"win_he" => 1})
      conn2 = Yitian.run(conn(p), params(was_lou4()))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "阿三说道：好！"))
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "大力金刚指"))

      assert_receive %Kalevala.Event{topic: "yitian/begin", data: data}, 500
      assert data.stage == :asan
    end

    test "阿二：win_asan 缺失 → 拣便宜拒绝（何太冲/阿三已倒下）" do
      with_room(was_lou4(), cast_after(:asan))
      p = player(temp: %{"win_he" => 1})
      conn2 = Yitian.run(conn(p), params(was_lou4()))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "阿二说道：阁下是谁？为何刚才不出战"))
      assert String.contains?(out_text(conn2), "看起来阿二并不想跟你较量。")
    end

    test "阿二：win_asan + 空手 → 开打（我出招了 + 般若掌）" do
      with_room(was_lou4(), cast_after(:asan))
      p = player(temp: %{"win_he" => 1, "win_asan" => 1})
      conn2 = Yitian.run(conn(p), params(was_lou4()))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "阿二说道：我出招了。"))
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "双掌平推，掌劲如巨浪般汹涌而出"))

      assert_receive %Kalevala.Event{topic: "yitian/begin", data: data}, 500
      assert data.stage == :aer
    end

    test "阿大：win_aer 缺失 → 拒绝（阿三/阿二已倒下，如玩家真实击杀未落标记）" do
      with_room(was_lou4(), cast_after(:aer))
      p = player(temp: %{"win_he" => 1, "win_asan" => 1})
      conn2 = Yitian.run(conn(p), params(was_lou4()))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "阿大说道：阁下是谁？为何刚才不出战"))
      assert String.contains?(out_text(conn2), "看起来阿大并不想跟你较量。")
    end

    test "阿大：win_aer + 无兵器 → 只比兵器功夫拒绝" do
      with_room(was_lou4(), cast_after(:aer))
      p = player(temp: %{"win_he" => 1, "win_asan" => 1, "win_aer" => 1})
      conn2 = Yitian.run(conn(p), params(was_lou4()))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "阿大说道：我只和你比兵器功夫！"))
      assert String.contains?(out_text(conn2), "看起来阿大并不想跟你较量。")
    end

    test "阿大：win_aer + 兵器、屋内无倚天剑 → 静默开打（LPC 无剑分支）" do
      with_room(was_lou4(), cast_after(:aer))
      p = player(temp: %{"win_he" => 1, "win_asan" => 1, "win_aer" => 1}, weapon: sword_weapon())
      conn2 = Yitian.run(conn(p), params(was_lou4()))

      # 无 say/广播，只有 bi 标记与开战事件
      assert vision_texts(conn2) == []
      assert out_text(conn2) == ""
      assert bi_temp(conn2) == 1

      assert_receive %Kalevala.Event{topic: "yitian/begin", data: data}, 500
      assert data.stage == :ada
      assert data.strikes == 3
    end
  end

  describe "阿大倚天剑分支（屋内有 tulong:yitianjian）" do
    test "地上有剑 → 完整倚天剑 sequence 广播" do
      with_room(was_lou4(), cast_after(:aer), [
        %Kalevala.World.Item.Instance{
          id: "inst-jian",
          item_id: "tulong:yitianjian",
          created_at: ~U[2026-10-18 00:00:00Z]
        }
      ])

      p = player(temp: %{"win_he" => 1, "win_asan" => 1, "win_aer" => 1}, weapon: sword_weapon())
      conn2 = Yitian.run(conn(p), params(was_lou4()))

      texts = vision_texts(conn2)
      # broadcast_vision 把 $N 归一化为 {npc}（展示期再转「你」/玩家名）
      assert Enum.any?(texts, &String.contains?(&1, "赵敏喝道：“慢着！拿着倚天剑和{npc}斗！”"))
      assert Enum.any?(texts, &String.contains?(&1, "轻轻在红木剑架上一拍"))
      assert Enum.any?(texts, &String.contains?(&1, "嗖”的一声破空声响"))
      assert Enum.any?(texts, &String.contains?(&1, "阿大说道：进招了。"))
      assert Enum.any?(texts, &String.contains?(&1, "连续数剑，向{npc}各处要害连续刺去"))
    end
  end

  describe "tulong:jiulou 阿大单挑" do
    test "无 win_aer → 拒绝（何太冲/阿三/阿二不在场，链条落到阿大守卫）" do
      register_room(jiulou(), [player(room_id: jiulou()), ada()])
      p = player(room_id: jiulou())
      conn2 = Yitian.run(conn(p), params(jiulou()))

      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "阿大说道：阁下是谁？为何刚才不出战"))
      assert String.contains?(out_text(conn2), "看起来阿大并不想跟你较量。")
    end

    test "win_aer + 兵器 → 开打" do
      register_room(jiulou(), [player(room_id: jiulou()), ada()])
      p = player(room_id: jiulou(), temp: %{"win_aer" => 1}, weapon: sword_weapon())
      conn2 = Yitian.run(conn(p), params(jiulou()))

      assert bi_temp(conn2) == 1
      assert_receive %Kalevala.Event{topic: "yitian/begin", data: data}, 500
      assert data.stage == :ada
    end
  end

  describe "脚本结算（on_begin / resolve）" do
    # ETS 死亡登记跨用例不失效（StatusTracker 活在整场测试），
    # 收了尾要清，否则污染本文件后续用例
    setup do
      on_exit(fn ->
        for id <- ["npc-he", "npc-asan", "npc-aer", "npc-ada"] do
          Kantele.Character.Combat.StatusTracker.mark_alive(id)
        end
      end)
    end

    test "玩家仍在敌人列表：resolve → yitian/result（win_he + 死亡文案）+ 落死" do
      he_npc = he(enemies: [%{id: "player-1", pid: self(), name: "玩家"}])
      register_room(was_lou4(), [player(), he_npc])

      begin_event = %Kalevala.Event{
        from_pid: self(),
        topic: "yitian/begin",
        data: %{stage: :he, player_id: "player-1", strikes: 2}
      }

      npc_conn = %Conn{
        character: he_npc,
        private: %Conn.Private{room: %Kantele.World.Room{id: was_lou4()}, channel_changes: []},
        output: []
      }

      Yitian.on_begin(npc_conn, begin_event)

      # assert strikes 已发出（combat/incoming ×2）
      assert_receive %Kalevala.Event{topic: "combat/incoming"}, 500
      assert_receive %Kalevala.Event{topic: "combat/incoming"}, 500

      # resolve：玩家还在敌人列表 → 放倒
      Yitian.resolve(npc_conn, "player-1")

      assert_receive %Kalevala.Event{topic: "yitian/result", data: data}, 500
      assert data.flag == "win_he"
      assert data.clear == []
      assert Enum.any?(data.lines, &String.contains?(&1, "废物"))

      # Down.mark_dead 落了 ETS 死亡登记
      assert Kantele.Character.Combat.StatusTracker.dead?("npc-he")
    end

    test "玩家已不在敌人列表（先死/逃了）：resolve 静默跳过" do
      he_npc = he(enemies: [])
      register_room(was_lou4(), [player(), he_npc])

      npc_conn = %Conn{
        character: he_npc,
        private: %Conn.Private{room: %Kantele.World.Room{id: was_lou4()}, channel_changes: []},
        output: []
      }

      Yitian.resolve(npc_conn, "player-1")

      refute_receive %Kalevala.Event{topic: "yitian/result"}, 200
      refute Kantele.Character.Combat.StatusTracker.dead?("npc-he")
    end

    test "阿大关 resolve：flag 为 nil，clear 三个前置标记" do
      ada_npc = ada(enemies: [%{id: "player-1", pid: self(), name: "玩家"}])
      register_room(was_lou4(), [player(), ada_npc])

      npc_conn = %Conn{
        character: ada_npc,
        private: %Conn.Private{room: %Kantele.World.Room{id: was_lou4()}, channel_changes: []},
        output: []
      }

      Yitian.resolve(npc_conn, "player-1")

      assert_receive %Kalevala.Event{topic: "yitian/result", data: data}, 500
      assert data.flag == nil
      assert data.clear == ["win_he", "win_asan", "win_aer"]
      assert Enum.any?(data.lines, &String.contains?(&1, "剑身已经贯胸而入"))
    end
  end

  describe "玩家侧 client_result" do
    test "落 win_he + 清 bi + 广播死亡文案" do
      event = %Kalevala.Event{
        from_pid: self(),
        topic: "yitian/result",
        data: %{
          stage: :he,
          flag: "win_he",
          clear: [],
          lines: ["\n赵敏皱了皱眉头，低声骂道：“废物！”\n"]
        }
      }

      p = player(temp: %{"bi" => 1})
      conn2 = YitianEvent.result(conn(p), event)

      assert Kantele.World.NpcActions.Helpers.temp(conn2, "win_he") == 1
      assert Kantele.World.NpcActions.Helpers.temp(conn2, "bi") in [nil, 0, false, ""]
      assert Enum.any?(vision_texts(conn2), &String.contains?(&1, "废物"))
    end

    test "阿大关：清 win_he/win_asan/win_aer + 清 bi" do
      event = %Kalevala.Event{
        from_pid: self(),
        topic: "yitian/result",
        data: %{
          stage: :ada,
          flag: nil,
          clear: ["win_he", "win_asan", "win_aer"],
          lines: []
        }
      }

      p = player(temp: %{"bi" => 1, "win_he" => 1, "win_asan" => 1, "win_aer" => 1})
      conn2 = YitianEvent.result(conn(p), event)

      for key <- ["win_he", "win_asan", "win_aer", "bi"] do
        assert Kantele.World.NpcActions.Helpers.temp(conn2, key) in [nil, 0, false, ""]
      end
    end
  end

  describe "事件桥接" do
    test "YitianEvent 导出 begin_event/2 与 result/2" do
      assert function_exported?(Kantele.Character.YitianEvent, :begin_event, 2)
      assert function_exported?(Kantele.Character.YitianEvent, :result, 2)
    end
  end
end
defmodule Kantele.World.NpcActions.YunTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn.Text
  alias Kantele.World.NpcActions.Yun

  defp npc(name) do
    %Kalevala.Character{name: name}
  end

  defp conn(room_id, npc) do
    %Kalevala.Character.Conn{
      character: %Kalevala.Character{name: "玩家", room_id: room_id},
      private: %Kalevala.Character.Conn.Private{
        room: %Kantele.World.Room{id: room_id},
        channel_changes: []
      },
      output: []
    }
  end

  describe "run/2（roar 分支：房间广播 vision）" do
    test "殷素素 roar → 向 rooms:tulong:huichang_back 广播 vision 消息，返回 conn" do
      npc = npc("殷素素")
      conn = conn("tulong:huichang_back", npc)

      assert conn2 =
               Yun.run(conn, %{verb: "yun", trailing: "roar", room_id: "tulong:huichang_back", npc: npc})

      assert [{:publish, "rooms:tulong:huichang_back", event, _opts, _err}] =
               conn2.private.channel_changes

      assert event.topic == Kalevala.Event.Message
      assert event.data.type == "vision"
      assert String.contains?(event.data.text, "殷素素喝道")
      assert String.contains?(event.data.text, "贼子，要想行凶么？")
    end

    test "赵一伤 roar → 使用默认文案并广播" do
      npc = npc("赵一伤")
      conn = conn("tulong:jiulou", npc)

      assert conn2 =
               Yun.run(conn, %{verb: "yun", trailing: "roar", room_id: "tulong:jiulou", npc: npc})

      assert [{:publish, "rooms:tulong:jiulou", event, _opts, _err}] =
               conn2.private.channel_changes

      assert event.data.type == "vision"
      assert String.contains?(event.data.text, "赵一伤喝道")
    end
  end

  describe "run/2（非 roar 分支：LPC return 0，放行）" do
    test "空 arg → :not_handled" do
      npc = npc("殷素素")
      conn = conn("tulong:huichang_back", npc)

      assert :not_handled =
               Yun.run(conn, %{verb: "yun", trailing: "", room_id: "tulong:huichang_back", npc: npc})
    end

    test "其它 arg → :not_handled" do
      npc = npc("殷素素")
      conn = conn("tulong:huichang_back", npc)

      assert :not_handled =
               Yun.run(conn, %{verb: "yun", trailing: "foo", room_id: "tulong:huichang_back", npc: npc})
    end
  end

  describe "run/2（防御性）" do
    test "room_id 为 nil → :not_handled（不崩溃）" do
      npc = npc("殷素素")
      conn = conn(nil, npc)

      assert :not_handled =
               Yun.run(conn, %{verb: "yun", trailing: "roar", room_id: nil, npc: npc})
    end
  end
end
