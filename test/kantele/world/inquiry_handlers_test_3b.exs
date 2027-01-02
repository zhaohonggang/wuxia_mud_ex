defmodule Kantele.World.InquiryHandlers.WuxiuwenToolsTest do
  @moduledoc """
  P5 打工闭环：武修文发工具问询（kind = "wuxiuwen_tools"），镜像 LPC
  `/d/wuguan/npc/wuxiuwen.c` `give_tools()`。
  
  覆盖：asker 守门 / 已发过 / 已还过 / 没领工 / 按活计发工具（落 mark/工具 +
  进背包 + 回话）；另含 InquiryHandlers 注册断言。工具定义落在 wuguan.ucl 的
  items 命名空间（全 id `wuguan:items.<key>`），测试用 Items.put 兜底确保可解析。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.WuxiuwenTools
  alias Kantele.World.Items

  # job_name → 工具全 id（与 WuxiuwenTools.@tool_for_job 保持一致）
  @job_tool %{
    "打扫马房" => "wuguan:items.saozhou",
    "锄草" => "wuguan:items.chutou",
    "浇菜地" => "wuguan:items.piao",
    "锯木头" => "wuguan:items.juzi",
    "劈柴" => "wuguan:items.chaidao"
  }

  setup do
    Ecto.Adapters.SQL.Sandbox.checkout(ExVenture.Repo)

    # 兜底：若测试环境未加载 wuguan.ucl 工具，则临时塞入；只清理自己加的。
    added =
      Enum.filter(Map.values(@job_tool), fn id ->
        case Items.get(id) do
          {:ok, _} ->
            false

          _ ->
            Items.put(id, %Item{
              id: id,
              name: id,
              verbs: [],
              callback_module: Kantele.World.Item,
              meta: %{}
            })
        end
      end)

    on_exit(fn ->
      for id <- added, do: Items.delete(id)
    end)

    :ok
  end

  defp conn(opts \\ []) do
    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals: Keyword.get(opts, :vitals, %Vitals{}),
      stats: %Stats{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "玩家",
        room_id: "wuguan:guofu_dayuan2",
        inventory: [],
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp data(overrides \\ %{}) do
    Map.merge(
      %{
        kind: "wuxiuwen_tools",
        config: %{},
        npc_name: "武修文",
        npc_room_id: "wuguan:wuxiuwen",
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

  defp temp_get(conn, key), do: PlayerMeta.get_temp(character(conn).meta, key)

  defp inventory_ids(conn), do: Enum.map(character(conn).inventory, & &1.item_id)

  describe "run/3 守门" do
    test "kind 已注册（InquiryHandlers.lookup）" do
      assert Kantele.World.InquiryHandlers.lookup("wuxiuwen_tools") == WuxiuwenTools
    end

    test "asker 不匹配 → 静默（无输出）" do
      conn2 = WuxiuwenTools.run(conn(), %{}, data(%{asker_id: "player:other"}))
      assert out_text(conn2) == ""
    end

    test "已发过工具（mark/工具）→ 「我已经给你了」" do
      conn2 = WuxiuwenTools.run(conn(temp: %{"mark/工具" => 1}), %{}, data())
      assert out_text(conn2) =~ "我不是已经给你了吗，怎么那么罗嗦？"
    end

    test "已还过工具（mark/还了）→ 「先去覆命」" do
      conn2 = WuxiuwenTools.run(conn(temp: %{"mark/还了" => 1}), %{}, data())
      assert out_text(conn2) =~ "你还是先到耶律师兄那覆命了再说吧。"
    end

    test "没领工（job_name 不在五种内）→ 「你又没领工作」" do
      conn2 = WuxiuwenTools.run(conn(temp: %{"job_name" => "别的活计"}), %{}, data())
      assert out_text(conn2) =~ "你又没有领工作，跑来要什么工具？"
    end
  end

  describe "按活计发工具" do
    test "五种活计各发对应工具：落 mark/工具 + 进背包 + 回话" do
      for {job, tool_id} <- @job_tool do
        conn2 = WuxiuwenTools.run(conn(temp: %{"job_name" => job}), %{}, data())

        assert temp_get(conn2, "mark/工具") == 1, "活计 #{job} 未置 mark/工具"
        assert tool_id in inventory_ids(conn2), "活计 #{job} 未发工具 #{tool_id}"

        text = out_text(conn2)
        assert text =~ "武修文交给你一把工具。" and text =~ "东西交给你了，可要小心保管，别弄丢了。"
      end
    end

    test "data 缺 asker_id → 不改 conn（不崩）" do
      conn2 = WuxiuwenTools.run(conn(), %{}, %{kind: "wuxiuwen_tools"})
      assert out_text(conn2) == ""
    end
  end
end

defmodule Kantele.World.InquiryHandlers.XuedaoMidaoTest do
  @moduledoc """
  血刀派 #792：血刀老祖 ask_midao（密道/秘道）定向测试。
  LPC 依据：`kungfu/class/xuedao/laozu.c:681-695`。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.{InquiryHandlers, Loader}

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp conn(overrides \\ []) do
    family = Keyword.get(overrides, :family, %{name: "血刀门"})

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
        room_id: "xuedao:laozu",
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
    test "密道/秘道两键均指向 xuedao_midao", %{world: world} do
      laozu = Enum.find(world.characters, &(&1.name == "血刀老祖"))

      for key <- ["密道", "秘道"] do
        inquiry = laozu.meta.inquiries[key]
        assert inquiry["kind"] == "xuedao_midao"
      end
    end

    test "xuedao_midao kind 已注册" do
      assert InquiryHandlers.lookup("xuedao_midao") ==
               Kantele.World.InquiryHandlers.XuedaoMidao
    end
  end

  describe "run/3 门控与文案" do
    test "非血刀门弟子 → 你他奶奶的，嘀嘀咕咕到底要说什么？，不吐露密道" do
      conn2 = Kantele.World.InquiryHandlers.XuedaoMidao.run(conn(family: %{}), %{}, %{})

      assert out_text(conn2) =~ "你他奶奶的，嘀嘀咕咕到底要说什么？"
      refute out_text(conn2) =~ "enter mash"
      refute out_text(conn2) =~ "血海无边"
      refute out_text(conn2) =~ "中原扬州"
    end

    test "血刀门弟子 → 密语原文 + 返回文案" do
      conn2 = Kantele.World.InquiryHandlers.XuedaoMidao.run(conn(), %{}, %{})

      text = out_text(conn2)

      # LPC command("whisper ...") 密语逐字：入我门来、血刀先辈、enter mash、中原扬州、铁匠、血海无边。
      assert text =~ "你既然已经入我门来"
      assert text =~ "血刀先辈们留下的密道"
      assert text =~ "enter mash"
      assert text =~ "中原扬州"
      assert text =~ "伏在中原的铁匠"
      assert text =~ "血海无边"
      # LPC return 文案。
      assert text =~ "此秘密不可泄露于他人，否则天诛地灭！"
    end

    test "密语私密：不广播房间频道" do
      conn2 = Kantele.World.InquiryHandlers.XuedaoMidao.run(conn(), %{}, %{})
      assert conn2.private.channel_changes == []
    end

    test "非 map data → 返回 conn 不变" do
      c = conn()
      assert c == Kantele.World.InquiryHandlers.XuedaoMidao.run(c, %{}, "not a map")
    end
  end
end

defmodule Kantele.World.InquiryHandlers.XuedaoTonsureTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.InquiryHandlers.XuedaoTonsure

  @tonsure_config %{kind: "xuedao_tonsure", config: %{}}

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
        room_id: Keyword.get(opts, :room_id, "xuedao:wangyougu"),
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

  describe "run/3 守门" do
    test "kind 已注册（InquiryHandlers.lookup）" do
      assert InquiryHandlers.lookup("xuedao_tonsure") == XuedaoTonsure
    end

    test "已是出家人（class=bonze）→ 阿弥陀佛！你我同是出家人…，不置 pending" do
      conn2 =
        XuedaoTonsure.run(
          conn(family: %{class: "bonze"}),
          @tonsure_config.config,
          @tonsure_config
        )

      assert out_text(conn2) =~ "阿弥陀佛！你我同是出家人，何故跟贫僧开这等玩笑？"
      refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
    end

    test "女性 → 施主若真心向佛…可惜本寺不收女徒，不置 pending" do
      conn2 =
        XuedaoTonsure.run(
          conn(env: %{gender: "女性"}),
          @tonsure_config.config,
          @tonsure_config
        )

      assert out_text(conn2) =~ "施主若真心向佛，真是可喜可贺，可惜本寺不收女徒。"
      refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
    end

    test "无性 → 公公别开玩笑了，还是赶快回宫去伺候皇上吧，不置 pending" do
      conn2 =
        XuedaoTonsure.run(
          conn(env: %{gender: "无性"}),
          @tonsure_config.config,
          @tonsure_config
        )

      assert out_text(conn2) =~ "公公别开玩笑了，还是赶快回宫去伺候皇上吧。"
      refute PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze)
    end

    test "男性非出家人 → 置 pending_join_bonze，提示 kneel 受戒" do
      conn2 = XuedaoTonsure.run(conn(), @tonsure_config.config, @tonsure_config)

      assert out_text(conn2) =~ "阿弥陀佛！善哉！善哉！施主若真心皈依我佛，请跪下(kneel)受戒。"
      assert PlayerMeta.get_temp(character(conn2).meta, :pending_join_bonze) == true
    end
  end

  test "非 map data → 返回 conn 不变" do
    assert conn() == XuedaoTonsure.run(conn(), %{}, "not a map")
  end
end

defmodule Kantele.World.InquiryHandlers.XuedaoTreasureTest do
  @moduledoc """
  血刀派 #793：血刀老祖 ask_dao/ask_book（血刀/血刀经）定向测试。
  LPC 依据：`kungfu/class/xuedao/laozu.c:697-823`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item, as: ItemDef
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.{InquiryHandlers, Items, Loader}
  alias Kantele.World.InquiryHandlers.XuedaoTreasure

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  setup do
    Items.put("clone_lib:xuedao", %ItemDef{
      id: "clone_lib:xuedao",
      name: "血刀",
      verbs: ["get", "drop", "wield", "unwield"]
    })

    Items.put("clone_lib:xuedao_jing", %ItemDef{
      id: "clone_lib:xuedao_jing",
      name: "血刀经",
      verbs: ["get", "drop"]
    })

    :ok
  end

  defp conn(overrides \\ []) do
    family = Keyword.get(overrides, :family, %{name: "血刀门", master_id: "npc:laozu"})

    stats = Keyword.get(overrides, :stats, %Stats{shen: -60000, combat_exp: 400_000})

    # 允许通过 :skills 单独覆盖技能表（如 xuedao-dafa 等级门控测试）
    stats =
      if skills = Keyword.get(overrides, :skills) do
        %{stats | skills: skills}
      else
        stats
      end

    meta = %PlayerMeta{
      stats: stats,
      vitals: %Vitals{qi: 100, max_qi: 100},
      env: %{},
      family: family,
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "xuedao:laozu",
        inventory: Keyword.get(overrides, :inventory, []),
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp dao_cfg(overrides \\ %{}) do
    %{"kind" => "xuedao_dao", "item" => "clone_lib:xuedao"}
    |> Map.merge(overrides)
  end

  defp book_cfg(overrides \\ %{}) do
    %{"kind" => "xuedao_book", "item" => "clone_lib:xuedao_jing"}
    |> Map.merge(overrides)
  end

  defp dao_data(overrides) do
    %{
      kind: "xuedao_dao",
      config: dao_cfg(),
      npc_id: "npc:laozu",
      npc_name: "血刀老祖",
      npc_room_id: "xuedao:laozu",
      asker_id: "player:test",
      asker_name: "测试玩家",
      owner: %{kind: :npc, name: "血刀老祖", family: nil}
    }
    |> Map.merge(Map.new(overrides))
  end

  defp book_data(overrides) do
    %{
      kind: "xuedao_book",
      config: book_cfg(),
      npc_id: "npc:laozu",
      npc_name: "血刀老祖",
      npc_room_id: "xuedao:laozu",
      asker_id: "player:test",
      asker_name: "测试玩家",
      owner: %{kind: :npc, name: "血刀老祖", family: nil}
    }
    |> Map.merge(Map.new(overrides))
  end

  defp run_dao(c, overrides \\ []), do: XuedaoTreasure.run(c, dao_cfg(), dao_data(overrides))
  defp run_book(c, overrides \\ []), do: XuedaoTreasure.run(c, book_cfg(), book_data(overrides))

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
    test "血刀键指向 xuedao_dao 且携带 item", %{world: world} do
      laozu = Enum.find(world.characters, &(&1.name == "血刀老祖"))
      inquiry = laozu.meta.inquiries["血刀"]

      assert inquiry["kind"] == "xuedao_dao"
      assert inquiry["item"] == "clone_lib:xuedao"
    end

    test "血刀经键指向 xuedao_book 且携带 item", %{world: world} do
      laozu = Enum.find(world.characters, &(&1.name == "血刀老祖"))
      inquiry = laozu.meta.inquiries["血刀经"]

      assert inquiry["kind"] == "xuedao_book"
      assert inquiry["item"] == "clone_lib:xuedao_jing"
    end

    test "xuedao_dao kind 已注册" do
      assert InquiryHandlers.lookup("xuedao_dao") == Kantele.World.InquiryHandlers.XuedaoTreasure
    end

    test "xuedao_book kind 已注册" do
      assert InquiryHandlers.lookup("xuedao_book") == Kantele.World.InquiryHandlers.XuedaoTreasure
    end
  end

  describe "ask_dao：is_good 前门（shen > 500，message_vision 房间广播）" do
    test "血刀门弟子 is_good → 同门大怒，无私有文字，不发血刀" do
      conn2 = run_dao(conn(stats: %Stats{shen: 600, combat_exp: 400_000}))

      assert out_text(conn2) == ""
      assert vision_text(conn2) =~ "血刀老祖大怒，对测试玩家道"
      assert vision_text(conn2) =~ "反而学起假仁假义来了，居然还有脸问我要本门之宝"
      refute out_text(conn2) =~ "拿去"
      refute Enum.any?(character(conn2).inventory, &(&1.item_id == "clone_lib:xuedao"))
    end

    test "非血刀门 is_good → 外人大怒，无私有文字" do
      conn2 = run_dao(conn(stats: %Stats{shen: 600}, family: %{name: "少林派"}))

      assert out_text(conn2) == ""
      assert vision_text(conn2) =~ "血刀老祖大怒，对测试玩家喝道"
      assert vision_text(conn2) =~ "居然敢贪图本门至宝"
    end
  end

  describe "ask_dao：顺序门控" do
    test "非血刀门 → 血刀是我血刀门至宝，你打听它干什么？" do
      conn2 = run_dao(conn(family: %{name: "少林派"}))
      assert out_text(conn2) =~ "血刀是我血刀门至宝，你打听它干什么？"
    end

    test "血刀门非嫡传 → 只有我的弟子才能用血刀，你还是自己下去练练吧。" do
      conn2 = run_dao(conn(family: %{name: "血刀门"}))
      assert out_text(conn2) =~ "只有我的弟子才能用血刀，你还是自己下去练练吧。"
    end

    test "嫡传但 shen > -50000 → 你邪气不重，使用不了血刀。" do
      conn2 = run_dao(conn(stats: %Stats{shen: -49999, combat_exp: 400_000}))
      assert out_text(conn2) =~ "你邪气不重，使用不了血刀。"
    end

    test "shen 恰为 -50000 不拦（LPC 是 > 不是 >=）" do
      conn2 = run_dao(conn(stats: %Stats{shen: -50000, combat_exp: 400_000}))
      refute out_text(conn2) =~ "你邪气不重"
      assert out_text(conn2) == ""
    end
  end

  describe "ask_book：顺序门控" do
    test "非血刀门 → 哪里来的野种，竟敢打我血刀门的主意？" do
      conn2 = run_book(conn(family: %{name: "少林派"}))
      assert out_text(conn2) =~ "哪里来的野种，竟敢打我血刀门的主意？"
    end

    test "血刀门非嫡传 → 你又不是老夫的弟子，跟老夫啰嗦些什么？" do
      conn2 = run_book(conn(family: %{name: "血刀门"}))
      assert out_text(conn2) =~ "你又不是老夫的弟子，跟老夫啰嗦些什么？"
    end

    test "嫡传但 shen > -50000 → 你倒是学起假仁假义来了…" do
      conn2 = run_book(conn(stats: %Stats{shen: -49999, combat_exp: 400_000}))
      assert out_text(conn2) =~ "你倒是学起假仁假义来了，让老夫如何能相信你？"
    end

    test "combat_exp < 300000 → 你现在经验太浅，这本血刀经你还看不懂。" do
      conn2 = run_book(conn(stats: %Stats{shen: -60000, combat_exp: 200_000}))
      assert out_text(conn2) =~ "你现在经验太浅，这本血刀经你还看不懂。"
    end

    test "combat_exp 恰为 300000 不拦" do
      conn2 = run_book(conn(stats: %Stats{shen: -60000, combat_exp: 300_000}))
      refute out_text(conn2) =~ "经验太浅"
      assert out_text(conn2) == ""
    end

    test "xuedao-dafa > 179 → 火候已经很深了，血刀经对你起不了什么作用。" do
      conn2 =
        run_book(
          conn(
            stats: %Stats{shen: -60000, combat_exp: 400_000},
            skills: %{"xuedao-dafa" => 180}
          )
        )

      assert out_text(conn2) =~ "你的血刀大法火候已经很深了，血刀经对你起不了什么作用。"
    end

    test "xuedao-dafa 恰为 179 不拦（LPC 是 > 不是 >=）" do
      conn2 =
        run_book(
          conn(
            stats: %Stats{shen: -60000, combat_exp: 400_000},
            skills: %{"xuedao-dafa" => 179}
          )
        )

      refute out_text(conn2) =~ "火候已经很深"
      assert out_text(conn2) == ""
    end
  end

  describe "持有者遍历（owner）" do
    test "ask_dao owner=:asker → 他奶奶的，本门的血刀现在不是你拿着在用吗？" do
      conn2 = run_dao(conn(), owner: %{kind: :asker, name: "测试玩家", family: nil})
      assert out_text(conn2) =~ "他奶奶的，本门的血刀现在不是你拿着在用吗？"
    end

    test "ask_book owner=:asker → 我血刀门的宝经不就是你拿着在看吗？" do
      conn2 = run_book(conn(), owner: %{kind: :asker, name: "测试玩家", family: nil})
      assert out_text(conn2) =~ "我血刀门的宝经不就是你拿着在看吗？"
    end

    test "owner=:object → 你来晚了一步，血刀现在不在我手中。" do
      conn2 = run_dao(conn(), owner: %{kind: :object, name: "血刀", family: nil})
      assert out_text(conn2) =~ "你来晚了一步，血刀现在不在我手中。"
    end

    test "ask_book owner=:object → …嗯…血刀经现在不在我手里。" do
      conn2 = run_book(conn(), owner: %{kind: :object, name: "血刀经", family: nil})
      assert out_text(conn2) =~ "…嗯…血刀经现在不在我手里。"
    end

    test "owner=:character 同门 → 血刀现在暂时是你同门师兄{name}在用，你要用就去找他吧。" do
      conn2 = run_dao(conn(), owner: %{kind: :character, name: "某师兄", family: "血刀门"})
      assert out_text(conn2) =~ "血刀现在暂时是你同门师兄某师兄在用，你要用就去找他吧。"
    end

    test "owner=:character 同门（血刀经）→ 血刀经现在暂时被你同门的{name}取去看了，你要看就去找他吧。" do
      conn2 = run_book(conn(), owner: %{kind: :character, name: "某师兄", family: "血刀门"})
      assert out_text(conn2) =~ "血刀经现在暂时被你同门的某师兄取去看了，你要看就去找他吧。"
    end

    test "owner=:character 外人 → 本门的血刀现在落在{name}手中，你去把他做了，把血刀抢回来！" do
      conn2 = run_dao(conn(), owner: %{kind: :character, name: "郭靖", family: "丐帮"})
      assert out_text(conn2) =~ "本门的血刀现在落在郭靖手中，你去把他做了，把血刀抢回来！"
    end

    test "owner=:character 外人（血刀经）→ 我血刀门的宝经现在落在了{name}手中，你去把它夺回来吧！" do
      conn2 = run_book(conn(), owner: %{kind: :character, name: "郭靖", family: "丐帮"})
      assert out_text(conn2) =~ "我血刀门的宝经现在落在了郭靖手中，你去把它夺回来吧！"
    end

    test "ask_dao owner=nil（老祖手中）→ give + 哈哈 vision" do
      conn2 = run_dao(conn(), owner: nil)
      assert vision_text(conn2) =~ "血刀老祖哈哈一笑，道：好，乖徒儿，这柄血刀你就拿去"
      assert Enum.any?(character(conn2).inventory, &(&1.item_id == "clone_lib:xuedao"))
    end

    test "ask_book owner=nil（老祖手中）→ give + 点头 vision" do
      conn2 = run_book(conn(), owner: nil)
      assert vision_text(conn2) =~ "血刀老祖点头道：这本血刀经你就拿去看吧，可要仔细阅读。"
      assert Enum.any?(character(conn2).inventory, &(&1.item_id == "clone_lib:xuedao_jing"))
    end
  end

  test "非提问者的回执 → conn 不变（ask_dao）" do
    c = conn()
    assert c == XuedaoTreasure.run(c, dao_cfg(), dao_data(asker_id: "player:other"))
  end

  test "非提问者的回执 → conn 不变（ask_book）" do
    c = conn()
    assert c == XuedaoTreasure.run(c, book_cfg(), book_data(asker_id: "player:other"))
  end

  test "非 map data → 返回 conn 不变" do
    c = conn()
    assert c == XuedaoTreasure.run(c, dao_cfg(), "not a map")
    assert c == XuedaoTreasure.run(c, book_cfg(), "not a map")
  end

  defp character(conn), do: conn.private.update_character || conn.character
end
