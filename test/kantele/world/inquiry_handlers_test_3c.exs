defmodule Kantele.World.InquiryHandlers.XueshanLunTest do
  @moduledoc """
  大轮寺 #797：金轮法王 ask_lun（日月金轮）定向测试。
  LPC 依据：`kungfu/class/xueshan/fawang.c:774-834`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item, as: ItemDef
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.{InquiryHandlers, Items, Loader}
  alias Kantele.World.InquiryHandlers.XueshanLun

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    Items.put("clone_lib:jinlun", %ItemDef{
      id: "clone_lib:jinlun",
      name: "日月金轮",
      verbs: ["get", "drop", "wield", "unwield"],
      meta: %{aliases: ["riyue jinlun"]}
    })

    :ok
  end

  defp conn(overrides \\ []) do
    family = Keyword.get(overrides, :family, %{name: "大轮寺", master_id: "npc:fawang"})

    meta = %PlayerMeta{
      stats: Keyword.get(overrides, :stats, %Stats{shen: -60000}),
      vitals: %Vitals{qi: 100, max_qi: 100},
      env: %{},
      family: family,
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "xueshan:dadian",
        inventory: Keyword.get(overrides, :inventory, []),
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp cfg(overrides \\ %{}) do
    %{"kind" => "xueshan_lun", "item" => "clone_lib:jinlun"}
    |> Map.merge(overrides)
  end

  defp data(overrides) do
    %{
      kind: "xueshan_lun",
      config: cfg(),
      npc_id: "npc:fawang",
      npc_name: "金轮法王",
      npc_room_id: "xueshan:dadian",
      asker_id: "player:test",
      asker_name: "测试玩家",
      owner: %{kind: :npc, name: "金轮法王", family: nil}
    }
    |> Map.merge(Map.new(overrides))
  end

  defp run(c, overrides \\ []), do: XueshanLun.run(c, cfg(), data(overrides))

  defp out_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} when is_binary(data) -> data
      %Conn.EventText{text: %Conn.Text{data: iodata}} -> IO.iodata_to_binary(iodata)
      _ -> ""
    end)
    |> Enum.join()
  end

  defp vision_text(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _opts, _error_fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  describe "UCL 数据落地" do
    test "日月金轮键指向 xueshan_lun 且携带 item", %{world: world} do
      fawang = Enum.find(world.characters, &(&1.name == "金轮法王"))
      inquiry = fawang.meta.inquiries["日月金轮"]

      assert inquiry["kind"] == "xueshan_lun"
      assert inquiry["item"] == "clone_lib:jinlun"
    end

    test "xueshan_lun kind 已注册" do
      assert InquiryHandlers.lookup("xueshan_lun") ==
               Kantele.World.InquiryHandlers.XueshanLun
    end
  end

  describe "is_good 前门（shen > 500）" do
    test "大轮寺弟子 is_good → 同门大怒 message_vision，无文字" do
      conn2 = run(conn(stats: %Stats{shen: 600}))

      assert out_text(conn2) == ""
      assert vision_text(conn2) =~ "金轮法王大怒，对测试玩家道"
      assert vision_text(conn2) =~ "反而学起假仁假义来了，给我滚吧！"
    end

    test "非大轮寺 is_good → 外人大怒 message_vision" do
      conn2 = run(conn(stats: %Stats{shen: 600}, family: %{name: "少林派"}))

      assert out_text(conn2) == ""
      assert vision_text(conn2) =~ "居然敢贪图我的随身利器，活得不耐烦了？"
    end
  end

  describe "顺序门控" do
    test "非大轮寺 → 日月金轮是我的随身兵器…" do
      conn2 = run(conn(family: %{name: "少林派"}))
      assert out_text(conn2) =~ "日月金轮是我的随身兵器，你打听它干什么？"
    end

    test "大轮寺非嫡传 → 只有我的弟子才配…" do
      conn2 = run(conn(family: %{name: "大轮寺"}))
      assert out_text(conn2) =~ "只有我的弟子才配使用金轮，你还是自己下去练练吧。"
    end

    test "嫡传但 shen > -50000 → 哼！你既然如此侠义…" do
      conn2 = run(conn(stats: %Stats{shen: -49999}))
      assert out_text(conn2) =~ "哼！你既然如此侠义，还是别用金轮的好。"
    end

    test "shen 恰为 -50000 不拦（LPC 是 > 不是 >=）" do
      conn2 = run(conn(stats: %Stats{shen: -50000}))
      refute out_text(conn2) =~ "哼！你既然如此侠义"
      assert out_text(conn2) == ""
    end
  end

  describe "持有者遍历（owner）" do
    test "owner=:asker（自己拿着）→ 怎么？日月金轮不就是你拿着在用吗？" do
      conn2 = run(conn(), owner: %{kind: :asker, name: "测试玩家", family: nil})
      assert out_text(conn2) =~ "怎么？日月金轮不就是你拿着在用吗？"
    end

    test "owner=:object（不在法王手中）→ 你来晚了一步…" do
      conn2 = run(conn(), owner: %{kind: :object, name: "日月金轮", family: nil})
      assert out_text(conn2) =~ "你来晚了一步，日月金轮现在不在我手中。"
    end

    test "owner=:character 同门 → 金轮现在暂时是你同门师兄{name}在用…" do
      conn2 = run(conn(), owner: %{kind: :character, name: "达尔巴", family: "大轮寺"})

      assert out_text(conn2) =~ "金轮现在暂时是你同门师兄达尔巴在用，你要用就去找他吧。"
    end

    test "owner=:character 外人 → 我的日月金轮现在落在{name}手中，去把他做了…" do
      conn2 = run(conn(), owner: %{kind: :character, name: "郭靖", family: "丐帮"})

      assert out_text(conn2) =~ "我的日月金轮现在落在郭靖手中，你去把他做了，把金轮抢回来！"
    end

    test "owner=nil（法王手中）→ give + 微笑 vision" do
      conn2 = run(conn(), owner: nil)
      assert vision_text(conn2) =~ "金轮法王微微笑道：念在你平时刻苦努力"
      assert Enum.any?(character(conn2).inventory, &(&1.item_id == "clone_lib:jinlun"))
    end
  end

  test "非提问者的回执 → conn 不变" do
    c = conn()
    assert c == XueshanLun.run(c, cfg(), data(asker_id: "player:other"))
  end

  test "非 map data → 返回 conn 不变" do
    c = conn()
    assert c == XueshanLun.run(c, cfg(), "not a map")
  end

  defp character(conn), do: conn.private.update_character || conn.character
end

defmodule Kantele.World.InquiryHandlers.XueshanMidaoTest do
  @moduledoc """
  大轮寺 #796：金轮法王 ask_midao（密道/秘道）定向测试。
  LPC 依据：`kungfu/class/xueshan/fawang.c:757-772`。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.{InquiryHandlers, Loader}

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp conn(overrides \\ []) do
    family = Keyword.get(overrides, :family, %{name: "大轮寺"})

    meta = %PlayerMeta{
      stats: %Stats{},
      vitals: %Vitals{qi: 100, max_qi: 100},
      env: %{},
      family: family,
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "xueshan:dadian",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp out_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} when is_binary(data) -> data
      %Conn.EventText{text: %Conn.Text{data: iodata}} -> IO.iodata_to_binary(iodata)
      _ -> ""
    end)
    |> Enum.join()
  end

  describe "UCL 数据落地" do
    test "密道/秘道两键均指向 xueshan_midao", %{world: world} do
      fawang = Enum.find(world.characters, &(&1.name == "金轮法王"))

      for key <- ["密道", "秘道"] do
        inquiry = fawang.meta.inquiries[key]
        assert inquiry["kind"] == "xueshan_midao"
      end
    end

    test "xueshan_midao kind 已注册" do
      assert InquiryHandlers.lookup("xueshan_midao") ==
               Kantele.World.InquiryHandlers.XueshanMidao
    end
  end

  describe "run/3 门控与文案" do
    test "非大轮寺弟子 → 你找死么？，不吐露密道" do
      conn2 = Kantele.World.InquiryHandlers.XueshanMidao.run(conn(family: %{}), %{}, %{})

      assert out_text(conn2) =~ "你找死么？"
      refute out_text(conn2) =~ "turn lunpan"
      refute out_text(conn2) =~ "金轮九转"
    end

    test "大轮寺弟子 → 密语原文 + 返回文案" do
      conn2 = Kantele.World.InquiryHandlers.XueshanMidao.run(conn(), %{}, %{})

      text = out_text(conn2)

      # LPC command("whisper ...") 密语逐字：禅室 turn lunpan、密道去扬州、唐楠/金轮九转。
      assert text =~ "你既然投入我大轮寺"
      assert text =~ "直接去禅"
      assert text =~ "turn lunpan"
      assert text =~ "中原扬州"
      assert text =~ "唐楠"
      assert text =~ "金轮九转"
      # LPC return 文案。
      assert text =~ "此秘密不可泄露于他人，否则我饶不了你！"
    end

    test "密语私密：不广播房间频道" do
      conn2 = Kantele.World.InquiryHandlers.XueshanMidao.run(conn(), %{}, %{})
      assert conn2.private.channel_changes == []
    end

    test "非 map data → 返回 conn 不变" do
      c = conn()
      assert c == Kantele.World.InquiryHandlers.XueshanMidao.run(c, %{}, "not a map")
    end
  end
end

defmodule Kantele.World.InquiryHandlers.XueshanTonsureTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.InquiryHandlers.XueshanTonsure

  @tonsure_config %{kind: "xueshan_tonsure", config: %{}}

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      stats: Keyword.get(opts, :stats, %Stats{shen: 0}),
      vitals: Keyword.get(opts, :vitals, %Vitals{qi: 100, max_qi: 100}),
      env: Keyword.get(opts, :env, %{gender: "男性"}),
      family: Keyword.get(opts, :family, %{}),
      temp: Keyword.get(opts, :temp, %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: Keyword.get(opts, :id, "player:test"),
        name: Keyword.get(opts, :name, "张三"),
        room_id: Keyword.get(opts, :room_id, "xueshan:shanmen"),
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
      %Kalevala.Character.Conn.Text{data: data} when is_binary(data) ->
        data

      %Kalevala.Character.Conn.EventText{text: %Kalevala.Character.Conn.Text{data: iodata}} ->
        IO.iodata_to_binary(iodata)

      _ ->
        ""
    end)
    |> Enum.join()
  end

  describe "run/3 守门" do
    test "kind 已注册（InquiryHandlers.lookup）" do
      assert InquiryHandlers.lookup("xueshan_tonsure") == XueshanTonsure
    end

    test "已是出家人（class=bonze）→ 拒绝，不置 pending" do
      conn2 =
        XueshanTonsure.run(
          conn(family: %{class: "bonze"}),
          @tonsure_config.config,
          @tonsure_config
        )

      assert out_text(conn2) =~ "你已经是出家人了，还跟我罗嗦些什么？"
      refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
    end

    test "非男性（女性）→ 拒绝，不置 pending" do
      conn2 =
        XueshanTonsure.run(
          conn(env: %{gender: "女性"}),
          @tonsure_config.config,
          @tonsure_config
        )

      assert out_text(conn2) =~ "我们大轮寺历来只收男徒，你还是走吧。"
      refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
    end

    test "非男性（无性）→ 拒绝，不置 pending" do
      conn2 =
        XueshanTonsure.run(
          conn(env: %{gender: "无性"}),
          @tonsure_config.config,
          @tonsure_config
        )

      assert out_text(conn2) =~ "我们大轮寺历来只收男徒，你还是走吧。"
      refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
    end

    test "男性非出家人 → 置 pending_join_bonze，提示 kneel 受戒" do
      conn2 = XueshanTonsure.run(conn(), @tonsure_config.config, @tonsure_config)

      assert out_text(conn2) =~ "甚好，甚好！你若真心皈依我佛，请跪下(kneel)受戒。"
      assert PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze) == true
    end
  end

  test "非 map data → 返回 conn 不变" do
    assert conn() == XueshanTonsure.run(conn(), %{}, "not a map")
  end
end

defmodule Kantele.World.InquiryHandlers.YelvqiJobTest do
  @moduledoc """
  P5-1d：耶律齐领活计问询（kind = "yelvqi_job"），镜像 LPC
  `/d/wuguan/npc/yelvqi.c` `ask_job()`。
  
  覆盖：asker 守门 / 已领活 / 经验过高 / 已外出 / random 派活写 job_name temp +
  wuguan_job 计时 condition；另含 `Kantele.WuguanJob` condition daemon 单元。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.WuguanJob
  alias Kantele.World.InquiryHandlers.YelvqiJob

  @job_names ~w(打扫马房 锯木头 劈柴 浇菜地 锄草)

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      marks: Keyword.get(opts, :marks, %{}),
      temp: Keyword.get(opts, :temp, %{}),
      vitals: Keyword.get(opts, :vitals, %Vitals{}),
      stats: %Stats{combat_exp: Keyword.get(opts, :combat_exp, 0)}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "玩家",
        room_id: "wuguan:guofu_dayuan2",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp data(overrides \\ %{}) do
    Map.merge(
      %{
        kind: "yelvqi_job",
        config: %{},
        npc_name: "耶律齐",
        npc_room_id: "wuguan:guofu_dayuan2",
        asker_id: "player:test"
      },
      overrides
    )
  end

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp character(conn), do: conn.private.update_character || conn.character

  defp session_conditions(conn) do
    (conn.session || %{})["conditions"] || %{}
  end

  describe "run/3 守门" do
    test "kind 已注册（InquiryHandlers.lookup）" do
      assert Kantele.World.InquiryHandlers.lookup("yelvqi_job") == YelvqiJob
    end

    test "asker 不匹配 → 静默（无输出）" do
      conn2 = YelvqiJob.run(conn(), %{}, data(%{asker_id: "player:other"}))
      assert out_text(conn2) == ""
    end

    test "已领活（job_name temp）→ 「还不快去做」" do
      conn2 = YelvqiJob.run(conn(temp: %{"job_name" => "打扫马房"}), %{}, data())
      assert out_text(conn2) =~ "你不是已经领了工作吗？还不快去做。"
    end

    test "combat_exp >= 40000 → 「闯荡江湖」" do
      conn2 = YelvqiJob.run(conn(combat_exp: 40_000), %{}, data())
      assert out_text(conn2) =~ "你功夫已经足够闯荡江湖，这里没有什么适合你的工作了。"
    end

    test "combat_exp < 40000 → 进入派活（不触发拒绝）" do
      conn2 = YelvqiJob.run(conn(combat_exp: 39_999), %{}, data())
      refute out_text(conn2) =~ "这里没有什么适合你的工作了"
      assert assigned_one_job?(character(conn2).meta.temp)
    end

    test "mark/guofu_out → 「怎么又回来了」" do
      conn2 = YelvqiJob.run(conn(temp: %{"mark/guofu_out" => 1}), %{}, data())
      assert out_text(conn2) =~ "你不是已经外出闯荡了吗，怎么又回来了？"
    end
  end

  describe "random 派活（assign_job）" do
    test "写 job_name temp（五种之一）+ 文案含该活计" do
      conn2 = YelvqiJob.run(conn(), %{}, data())
      temp = character(conn2).meta.temp
      text = out_text(conn2)

      assert assigned_one_job?(temp)
      target = temp["job_name"]
      assert target in @job_names
      assert text =~ "你先到物品房领工具，然后去后院「#{target}」吧。"
    end

    test "施加 wuguan_job 计时 condition（duration 4..6，落 session.conditions）" do
      conn2 = YelvqiJob.run(conn(), %{}, data())
      conds = session_conditions(conn2)

      assert Map.has_key?(conds, "wuguan_job")
      %{"duration" => d} = conds["wuguan_job"]
      assert d >= 4 and d <= 6
    end

    test "data 缺 asker_id → 不改 conn（不崩）" do
      conn2 = YelvqiJob.run(conn(), %{}, %{kind: "yelvqi_job"})
      assert out_text(conn2) == ""
    end
  end

  describe "Kantele.WuguanJob condition daemon" do
    test "daemon/1 解析 wuguan_job" do
      assert WuguanJob.daemon("wuguan_job") == {:ok, WuguanJob}
      assert WuguanJob.daemon("other") == :error
    end

    test "update_condition 每跳减一，< 1 到期" do
      assert WuguanJob.update_condition(%{"duration" => 1}) == {:expire}
      assert WuguanJob.update_condition(%{"duration" => 4}) == {:continue, %{"duration" => 3}}
      assert WuguanJob.update_condition(%{"duration" => 0}) == {:expire}
    end

    test "do_effect 为纯计时 no-op" do
      state = %{conditions: %{"wuguan_job" => %{"duration" => 5}}}
      assert WuguanJob.do_effect(state, "wuguan_job", nil) == {:ok, state}
    end
  end

  # LPC 真值语义：0/false/nil/"" 均为假。
  defp assigned_one_job?(temp) do
    case Map.get(temp, "job_name") do
      nil -> false
      false -> false
      0 -> false
      "" -> false
      name when is_binary(name) -> name in @job_names
      _ -> false
    end
  end
end
