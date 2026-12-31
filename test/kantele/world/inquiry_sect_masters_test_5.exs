defmodule Kantele.World.InquirySectMastersTest5 do
  @moduledoc """
  P5-4at：门派师父 `ask_skillN` 绝招问询的数据回填 + 门控联验。

  覆盖 5 个 NPC（LPC `kungfu/class/**` 的 ask_skill 闭包）：
    - heimuya/ren     任我行   5 门（日月神教）
    - kaifeng/wuchen  无尘道长 3 门（红花会）
    - xuedao/baoxiang 宝象     1 门（血刀门）
    - xuedao/shengdi  胜谛     1 门（血刀门）
    - guanwai/pingsi  平四     4 条纯文本问询 + 3 条传送服务（出关/办事/出去 → teleport_service）

  断言分两层：① UCL 数据经 Loader 归一后的门控字段（含 min_levels 的
  `_`→`-` 键归一）；② 用**加载出来的真实配置**喂 `SectMaster.inquiry_grant/3`，
  验证同门派玩家过门 / 差贡献、杀气、内力时各走哪条拒绝文案。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Stats
  alias Kantele.Character.Combat
  alias Kantele.SectMaster
  alias Kantele.World.InquiryHandlers.BornFamilyReply
  alias Kantele.World.Loader
  alias Kantele.World.Zone
  alias Kantele.World.NpcInit

  setup_all do
    %{world: Kantele.World.Loader.load()}
  end

  # ---- NPC 定位（角色 id 是加载时生成的哈希，按 名字 + 房间 找） ----

  defp npc(world, name, room_id) do
    Enum.find(world.characters, fn c -> c.name == name and c.room_id == room_id end)
  end

  defp inquiry(npc, key), do: npc.meta.inquiries[key]

  # 同门派弟子（门派名按 NPC 传入；技能/贡献/杀气/内力按用例覆盖）
  # family / max_neili 不是 %Stats{} 字段：inquiry_grant 的宿主由调用方
  # （npc_script_event.stats_with_family/1）补进 map，这里如实镜像。
  defp disciple(overrides \\ %{}) do
    %Stats{skills: %{}, gongxian: 0, shen: 0, performs: MapSet.new()}
    |> Map.put(:family, nil)
    |> Map.put(:max_neili, 0)
    |> Map.merge(overrides)
  end

  # 镜像 npc_shop_event.teach_family/1 与 handler 的 npc_stats：inquiry_grant 的
  # 同门校验读 npc.family，生产路径由 `%{family: teach.family}` 注入（NPC struct 无顶层
  # :family）。测试喂真实加载的 npc 时须同构，否则 same_family? 恒真、family 门不触发。
  defp npc_stats(npc), do: %{family: (npc.meta.teach || %{}).family}

  describe "星宿派 UCL 数据回填（Task #811）" do
    defp xx(world, name) do
      npc = Enum.find(world.characters, &(&1.name == name))
      assert npc, "#{name} 应随世界加载"
      npc
    end

    @xingxiu_names ["阿紫", "出尘子", "丁春秋", "星宿弟子", "狮吼子", "天狼子", "摘星子"]

    test "七名星宿 NPC 全部带 teach 与 apprentice 数据", %{world: world} do
      for name <- @xingxiu_names do
        npc = xx(world, name)
        assert npc.meta.teach.family == "星宿派", "#{name} teach.family"
        assert map_size(npc.meta.teach.teach_skills) > 0, "#{name} teach_skills"
        assert npc.meta.apprentice.family == "星宿派", "#{name} apprentice.family"
      end
    end

    test "no_teach 逐技能 map 与 LPC 原文一致", %{world: world} do
      assert inquiry(xx(world, "阿紫"), "木鼎") == "仓库里面一大堆，你自己去找吧！"

      for {name, text} <- [
            {"阿紫", "化功大法让老仙教你吧，我可不愿被他罚。"},
            {"狮吼子", "化功大法要老仙亲自传授。"},
            {"天狼子", "化功大法要老仙亲自传授。"},
            {"摘星子", "化功大法要老仙亲自传授。"}
          ] do
        npc = xx(world, name)
        assert npc.meta.teach.no_teach_deny["huagong-dafa"] == text
        refute Map.has_key?(npc.meta.teach.teach_skills, "huagong-dafa")
      end

      assert is_nil(xx(world, "丁春秋").meta.teach.no_teach_deny["huagong-dafa"])
    end

    @xingxiu_grants [
      {"摘星子", "如蛆附骨", "tianshan-zhang/fugu", -2200, 80, %{"tianshan-zhang" => 60}, 80, nil},
      {"摘星子", "冰雪纷飞", "tianshan-zhang/xue", -22000, 80, %{"tianshan-zhang" => 60}, 80, nil},
      {"摘星子", "满天花雨", "feixing-shu/hua", -5500, 400, %{"feixing-shu" => 100, "force" => 120}, nil,
       nil},
      {"摘星子", "锁魂势", "chanhun-suo/suo", -6500, 400, %{"chanhun-suo" => 70, "force" => 120}, nil,
       nil},
      {"摘星子", "三阴毒爪", "sanyin-wugongzhao/zhua", -7000, 500,
       %{"sanyin-wugongzhao" => 100, "force" => 100}, nil, nil},
      {"摘星子", "腐尸毒", "chousui-zhang/shi", -10000, 500,
       %{"chousui-zhang" => 140, "force" => 120, "poison" => 150, "throwing" => 120}, nil, 1200},
      {"丁春秋", "夺魂势", "chanhun-suo/duo", -10000, 80, %{"chanhun-suo" => 100, "force" => 130}, 80,
       nil},
      {"丁春秋", "炼心弹", "chousui-zhang/dan", -22000, 950,
       %{"chousui-zhang" => 140, "force" => 140, "poison" => 140, "throwing" => 140}, nil, 1800},
      {"丁春秋", "碧焰滔天", "chousui-zhang/tao", -38000, 1200,
       %{"chousui-zhang" => 220, "poison" => 250, "huagong-dafa" => 220}, nil, 3000}
    ]

    test "九条 sect_master_grant 的门控字段与 masterd.c 一致", %{world: world} do
      for {name, key, perform_id, shen, gong, levels, min_force, neili} <- @xingxiu_grants do
        cfg = inquiry(xx(world, name), key)
        assert cfg["kind"] == "sect_master_grant", "#{name}/#{key}"
        assert cfg["gate_order"] == "lpc_masterd", "#{name}/#{key}"
        assert cfg["perform_id"] == perform_id, "#{name}/#{key}"
        assert cfg["max_shen"] == shen, "#{name}/#{key}"
        assert cfg["min_gongxian"] == gong, "#{name}/#{key}"
        assert cfg["cost_gongxian"] == gong, "#{name}/#{key}"
        assert cfg["min_levels"] == levels, "#{name}/#{key}"
        assert cfg["min_force"] == min_force, "#{name}/#{key}"
        assert cfg["min_max_neili"] == neili, "#{name}/#{key}"
        assert is_list(cfg["level_order"]) and length(cfg["level_order"]) > 0, "#{name}/#{key}"
      end
    end

    test "如蛆附骨：sk1 等级门先于 masterd force 字段门", %{world: world} do
      zhaixing = xx(world, "摘星子")
      cfg = inquiry(zhaixing, "如蛆附骨")

      base = %{
        family: "星宿派",
        shen: -3000,
        gongxian: 80,
        skills: %{"tianshan-zhang" => 60, "force" => 79}
      }

      assert {:error, "你目前的内功火候不足，下去练练再来吧。"} =
               SectMaster.inquiry_grant(disciple(base), zhaixing, cfg)

      assert {:error, "你对天山杖法的了解还不够，尚且无法领悟此招。\n"} =
               SectMaster.inquiry_grant(
                 disciple(%{base | skills: %{"tianshan-zhang" => 59, "force" => 120}}),
                 zhaixing,
                 cfg
               )

      assert {:ok, "tianshan-zhang/fugu", 80} =
               SectMaster.inquiry_grant(
                 disciple(%{base | skills: %{"tianshan-zhang" => 60, "force" => 80}}),
                 zhaixing,
                 cfg
               )
    end

    test "腐尸毒：四项技能之后才判 max_neili 1200", %{world: world} do
      zhaixing = xx(world, "摘星子")
      cfg = inquiry(zhaixing, "腐尸毒")

      base = %{
        family: "星宿派",
        shen: -20_000,
        gongxian: 500,
        max_neili: 1200,
        skills: %{
          "chousui-zhang" => 140,
          "force" => 120,
          "poison" => 150,
          "throwing" => 120
        }
      }

      assert {:error, "你现在的内力修为不足，修炼高点再来吧。"} =
               SectMaster.inquiry_grant(disciple(%{base | max_neili: 1199}), zhaixing, cfg)

      assert {:ok, "chousui-zhang/shi", 500} =
               SectMaster.inquiry_grant(disciple(base), zhaixing, cfg)
    end

    test "夺魂势保留 sk2 force 130 与独立 force 80 两道门", %{world: world} do
      ding = xx(world, "丁春秋")
      cfg = inquiry(ding, "夺魂势")

      base = %{
        family: "星宿派",
        shen: -20_000,
        gongxian: 80,
        skills: %{"chanhun-suo" => 100, "force" => 100}
      }

      assert {:error, "你对基本内功的了解还不够，尚且无法领悟此招。\n"} =
               SectMaster.inquiry_grant(disciple(base), ding, cfg)

      assert {:ok, "chanhun-suo/duo", 80} =
               SectMaster.inquiry_grant(
                 disciple(%{base | skills: %{"chanhun-suo" => 100, "force" => 130}}),
                 ding,
                 cfg
               )
    end

    test "物品问询、计数库存与 QUEST_D/香料随机量落位", %{world: world} do
      ding = xx(world, "丁春秋")
      zhaixing = xx(world, "摘星子")

      assert inquiry(ding, "毒经")["kind"] == "give_item"
      assert inquiry(ding, "毒经")["item"] == "clone_lib:dujing_2"
      assert inquiry(ding, "星宿毒经")["count"] == "book_count"
      assert inquiry(ding, "碧磷针")["item"] == "xiyu:bilinzhen"
      assert inquiry(ding, "碧磷针")["min_skill_levels"] == %{"poison" => 50}
      assert inquiry(ding, "逍遥三笑散")["min_skill_levels"] == %{"poison" => 100}
      assert inquiry(ding, "香料")["min_skill_levels"] == %{"poison" => 40}
      assert inquiry(ding, "柔丝索")["master_id"] == "true"
      assert inquiry(ding, "柔丝索")["max_shen"] == -30000
      assert inquiry(ding, "神木王鼎") =~ "休想打它的注意"

      assert inquiry(zhaixing, "炼心弹")["item"] == "xiyu:lianxindan"
      assert inquiry(zhaixing, "秘籍")["item"] == "clone_lib:throw_book"
      assert inquiry(zhaixing, "天山器法")["count"] == "book_count"
      # LPC ding.c:82 random(10)+10；loader 用 random_base/random_sides 抽同一区间。
      assert ding.meta.inquiry_state["xiangliao_count"] in 10..19
      assert zhaixing.meta.inquiry_state["dan_count"] == 1

      for key <- ["历练", "历炼", "锻炼"] do
        cfg = inquiry(ding, key)
        assert cfg["kind"] == "quest_lilian"
        assert cfg["family"] == "星宿派"
        assert cfg["npc_shen_type"] == -1
        assert cfg["min_combat_exp"] == 50_000
        assert cfg["min_score"] == 100
      end
    end

    test "收徒门控：摘星子 shen<=0、丁春秋负神与技能链", %{world: world} do
      zhaixing = xx(world, "摘星子").meta.apprentice
      assert zhaixing.no_min_shen == true
      assert zhaixing.max_shen == 0
      assert zhaixing.max_shen_deny =~ "老仙最讨厌你们这些正道中人"

      ding = xx(world, "丁春秋").meta.apprentice
      assert ding.no_min_shen == true
      assert ding.max_shen == -12000
      assert ding.min_exp == 300_000
      assert ding.min_skills == %{"chousui-zhang" => 120, "poison" => 120}
      assert ding.min_skills_deny["poison"] == "你毒技都没学明白，还有脸来见我？"

      for name <- ["阿紫", "出尘子", "星宿弟子", "狮吼子", "天狼子"] do
        assert xx(world, name).meta.apprentice.deny_all == true, name
      end
    end
  end

  describe "玄冥谷 UCL 数据回填（Task #817）" do
    @describetag :xuanming
    defp xm(world, name) do
      npc = Enum.find(world.characters, &(&1.name == name))
      assert npc, "#{name} 应随世界加载"
      npc
    end

    @xuanming_names ["百损道人", "鹤笔翁", "鹿杖客", "乌旺阿普"]

    test "四名玄冥 NPC 全部带 teach 与 apprentice 数据", %{world: world} do
      for name <- @xuanming_names do
        npc = xm(world, name)
        assert npc.meta.teach.family == "玄冥谷", "#{name} teach.family"
        assert map_size(npc.meta.teach.teach_skills) > 0, "#{name} teach_skills"
        assert npc.meta.apprentice.family == "玄冥谷", "#{name} apprentice.family"
      end
    end

    test "no_teach 逐技能 map 与 LPC 原文一致且从 teach_skills 剔除", %{world: world} do
      he = xm(world, "鹤笔翁")

      assert he.meta.teach.no_teach_deny["xuanming-shengong"] ==
               "玄冥神功要我师父百损道人亲自传授。"

      assert he.meta.teach.no_teach_deny["xuanming-zhang"] ==
               "玄冥神掌要我师父亲自传授，你还是去找他老人家吧！"

      assert he.meta.teach.no_teach_deny["dulong-shenzhua"] ==
               "这个你还是找我师兄鹿杖客吧，他比我厉害多了！"

      lu = xm(world, "鹿杖客")

      assert lu.meta.teach.no_teach_deny["xuanming-shengong"] ==
               "玄冥神功要我师父百损道人亲自传授。"

      assert lu.meta.teach.no_teach_deny["xuanming-zhang"] ==
               "玄冥神掌要我师父亲自传授，你还是去找他老人家吧！"

      for npc <- [he, lu] do
        for skill <- ["xuanming-shengong", "xuanming-zhang"] do
          refute Map.has_key?(npc.meta.teach.teach_skills, skill)
        end
      end

      refute Map.has_key?(he.meta.teach.teach_skills, "dulong-shenzhua")
      assert Map.has_key?(xm(world, "百损道人").meta.teach.teach_skills, "xuanming-zhang")
    end

    @xuanming_grants [
      {"百损道人", "蛟龙抱", "dulong-shenzhua/bao", -38000, 420, %{"dulong-shenzhua" => 100}, nil, 150,
       nil},
      {"百损道人", "真龙聚", "dulong-shenzhua/ju", -43000, 580, %{"dulong-shenzhua" => 130}, 180, nil,
       nil},
      {"百损道人", "惊涛骇浪", "xuanming-zhang/lang", -68000, 1200,
       %{"xuanming-zhang" => 180, "xuanming-shengong" => 180}, nil, nil, 3000},
      {"百损道人", "玄冥双行", "xuanming-zhang/xing", -108_000, 1500,
       %{"xuanming-zhang" => 220, "xuanming-shengong" => 220}, nil, nil, 4000},
      {"鹤笔翁", "掌打飞花", "feihua-zhang/fei", -2000, 100, %{"feihua-zhang" => 40}, nil, nil, nil},
      {"鹤笔翁", "卷字决", "piaofeng-quan/juan", -500, 80, %{"piaofeng-quan" => 30}, nil, nil, nil},
      {"鹤笔翁", "残月刺", "jingyue-bifa/ci", -2400, 200, %{"jingyue-bifa" => 30}, nil, nil, nil},
      {"鹤笔翁", "内点乾坤", "hexing-bifa/dian", -8000, 320, %{"hexing-bifa" => 100}, nil, nil, nil},
      {"鹤笔翁", "如影相随", "xuanming-zhang/ying", -32000, 380, %{"xuanming-zhang" => 100}, nil, 180,
       nil},
      {"鹿杖客", "缤纷雪舞", "ningxue-zhang/xue", -20000, 220, %{"ningxue-zhang" => 50}, nil, nil, nil},
      {"鹿杖客", "通天彻地", "lutou-zhang/tong", -23000, 380, %{"lutou-zhang" => 100}, 140, nil, nil},
      {"鹿杖客", "只手遮天", "xuanming-zhang/zhe", -50000, 880,
       %{"xuanming-zhang" => 150, "xuanming-shengong" => 150}, nil, nil, 2000}
    ]

    test "十二条 sect_master_grant 的门控字段与 masterd.c 一致", %{world: world} do
      for {name, key, perform_id, shen, gong, levels, force, dodge, neili} <- @xuanming_grants do
        cfg = inquiry(xm(world, name), key)
        assert cfg["kind"] == "sect_master_grant", "#{name}/#{key}"
        assert cfg["gate_order"] == "lpc_masterd", "#{name}/#{key}"
        assert cfg["perform_id"] == perform_id, "#{name}/#{key}"
        assert cfg["max_shen"] == shen, "#{name}/#{key}"
        assert cfg["min_gongxian"] == gong, "#{name}/#{key}"
        assert cfg["cost_gongxian"] == gong, "#{name}/#{key}"
        assert cfg["min_levels"] == levels, "#{name}/#{key}"
        assert cfg["min_force"] == force, "#{name}/#{key}"
        assert cfg["min_dodge"] == dodge, "#{name}/#{key}"
        assert cfg["min_max_neili"] == neili, "#{name}/#{key}"
        assert is_list(cfg["level_order"]) and length(cfg["level_order"]) > 0, "#{name}/#{key}"
      end
    end

    test "蛟龙抱：主技能门之后才判独立 dodge 150", %{world: world} do
      bai = xm(world, "百损道人")
      cfg = inquiry(bai, "蛟龙抱")

      base = %{
        family: "玄冥谷",
        shen: -40_000,
        gongxian: 420,
        skills: %{"dulong-shenzhua" => 100, "dodge" => 149}
      }

      assert {:error, "你目前的轻功火候不足，下去练练再来吧。"} = SectMaster.inquiry_grant(disciple(base), bai, cfg)

      assert {:ok, "dulong-shenzhua/bao", 420} =
               SectMaster.inquiry_grant(
                 disciple(%{base | skills: %{"dulong-shenzhua" => 100, "dodge" => 150}}),
                 bai,
                 cfg
               )
    end

    test "真龙聚与惊涛骇浪：force/neili 独立门按 LPC 阈值", %{world: world} do
      bai = xm(world, "百损道人")
      ju = inquiry(bai, "真龙聚")

      low_force =
        disciple(%{
          family: "玄冥谷",
          shen: -50_000,
          gongxian: 580,
          skills: %{"dulong-shenzhua" => 130, "force" => 179}
        })

      assert {:error, "你目前的内功火候不足，下去练练再来吧。"} = SectMaster.inquiry_grant(low_force, bai, ju)

      assert {:ok, "dulong-shenzhua/ju", 580} =
               SectMaster.inquiry_grant(
                 disciple(%{low_force | skills: %{"dulong-shenzhua" => 130, "force" => 180}}),
                 bai,
                 ju
               )

      lang = inquiry(bai, "惊涛骇浪")

      base = %{
        family: "玄冥谷",
        shen: -70_000,
        gongxian: 1200,
        max_neili: 3000,
        skills: %{"xuanming-zhang" => 180, "xuanming-shengong" => 180}
      }

      assert {:error, "你现在的内力修为不足，修炼高点再来吧。"} =
               SectMaster.inquiry_grant(disciple(%{base | max_neili: 2999}), bai, lang)

      assert {:ok, "xuanming-zhang/lang", 1200} =
               SectMaster.inquiry_grant(disciple(base), bai, lang)
    end

    test "鹤形笔/鹿头杖 give_item 与 QUEST_D、owner traversal GAP 标记", %{world: world} do
      he = xm(world, "鹤笔翁")
      bi = inquiry(he, "鹤形笔")
      assert bi["kind"] == "give_item"
      assert bi["item"] == "clone_lib:hexingbi"
      assert bi["min_skill_levels"] == %{"hexing_bifa" => 100}
      assert bi["max_shen"] == -10000
      refute Map.has_key?(bi, "master_id")
      assert bi["owner_check"] in [true, "true"]
      assert bi["owner_item_label"] == "那支鹤形笔"
      assert bi["owner_sect_deny"] =~ "现在是我派的{name}在用"

      zhang = inquiry(xm(world, "鹿杖客"), "鹿头杖")
      assert zhang["item"] == "clone_lib:lutouzhang"
      assert zhang["min_skill_levels"] == %{"lutou_zhang" => 100}
      assert zhang["max_shen"] == -20000
      assert zhang["master_id"] == "true"
      assert zhang["owner_check"] in [true, "true"]
      assert zhang["owner_item_label"] == "那根鹿头杖"
      assert zhang["owner_outsider_deny"] =~ "现在落在了{name}手中"

      for key <- ["历练", "历炼", "锻炼"] do
        quest = inquiry(xm(world, "百损道人"), key)
        assert quest["kind"] == "quest_lilian", "#{key} 应走 QUEST_D->accept_ask"
        assert quest["family"] == "玄冥谷"
        assert quest["npc_shen_type"] == -1
        assert String.contains?(quest["bad_msg"], "大侠之辈可不要手软")
        assert String.contains?(quest["out_family_deny"], "好自为之")
      end

      assert xm(world, "百损道人").meta.inquiries["鹿杖客"] == "他是我大徒弟。"
    end

    test "#819 coagents：玄冥三 NPC 呼叫百损道人，startroom 逐字对齐 LPC", %{world: world} do
      expected = %{
        "鹤笔翁" => "xxxxxxxxxxxx",
        "鹿杖客" => "xuanminggu:xuanmingfeng",
        "乌旺阿普" => "xxxxxxxxxxxxxxxxxxxxxxxx"
      }

      for {name, startroom} <- expected do
        npc = xm(world, name)

        assert npc.meta.coagents == [%{"id" => "baisun daoren", "startroom" => startroom}],
               "#{name} coagents 应与 LPC 一致"
      end
    end

    test "收徒门控：百损/鹿杖客 skills 先于 exp，鹤笔翁负神门，乌旺阿普拒收", %{world: world} do
      bai = xm(world, "百损道人").meta.apprentice
      assert bai.gate_order == "lpc_xuanming"
      assert bai.no_min_shen == true
      assert bai.max_shen == -35000
      assert bai.max_shen_deny == "哼，我百损道人从不和正道中人交往。"
      assert bai.min_skills == %{"minggu-xinfa" => 160, "strike" => 160}
      assert bai.min_skills_deny["minggu-xinfa"] =~ "冥谷心法火候不足"
      assert bai.min_exp == 500_000

      lu = xm(world, "鹿杖客").meta.apprentice
      assert lu.gate_order == "lpc_xuanming"
      assert lu.max_shen == -20000
      assert lu.min_skills == %{"minggu-xinfa" => 120, "strike" => 120}
      assert lu.min_exp == 0

      he = xm(world, "鹤笔翁").meta.apprentice
      assert he.no_min_shen == true
      assert he.max_shen == 0
      assert he.max_shen_deny =~ "正道人士交往"

      assert xm(world, "乌旺阿普").meta.apprentice.deny_all == true
    end
  end

  # ---------------------------------------------------------------------------
  # 镇远镖局（zhenyuan / 八卦门）—— Task #619 本批
  # LPC: kungfu/class/zhenyuan/{zhenyuan.h,wangweiyang,wangjianying,wangjianjie,daiyongming,tongzhaohe}.c
  # ---------------------------------------------------------------------------
  describe "镇远镖局 UCL 数据回填（Task #619）" do
    defp zy(world, name, room) do
      npc = npc(world, name, room)
      assert npc, "#{name} 应随世界加载（#{room}）"
      npc
    end

    test "五名镖局 NPC 全部带 teach 与 apprentice 数据", %{world: world} do
      # 王剑杰 16（19 set_skill 中 3 项入 no_teach）、王剑英 17（19 中 2 项入 no_teach），
      # 均按玄冥谷约定从 teach_skills 剔除（no_teach 逐技能硬拒见下两条测试）。
      for {name, room, skills} <- [
            {"王维扬", "beijing:shufang", 22},
            {"王剑杰", "beijing:zhengting", 16},
            {"王剑英", "beijing:son_cabinet1", 17},
            {"戴永明", "beijing:front_yard2", 13},
            {"童兆和", "beijing:gate", 13}
          ] do
        npc = zy(world, name, room)

        assert npc.meta.teach, "#{name} 应有 teach"
        assert npc.meta.teach.family == "八卦门", "#{name} teach.family"

        assert map_size(npc.meta.teach.teach_skills) == skills,
               "#{name} teach_skills 应为 #{skills} 项，实际 #{map_size(npc.meta.teach.teach_skills)}"

        assert npc.meta.apprentice, "#{name} 应有 apprentice"
        assert npc.meta.apprentice.family == "八卦门", "#{name} apprentice.family"
        assert npc.meta.apprentice.permit_recruit == true, "#{name} permit_recruit"
        # zhenyuan.h permit_recruit 三句逐字覆写
        assert npc.meta.apprentice.betray_sect_deny =~ "离开了咱镖局"
        assert npc.meta.apprentice.betray_times_deny =~ "背信弃义"
        assert npc.meta.apprentice.other_family_deny == "不妥，不妥！你已经有师承了。"
      end
    end

    test "五名镖局 NPC combat 属性完整（防 inquiry 回填时 combat 块被误删）", %{
      world: world
    } do
      # 王维扬 / 王剑杰 的 combat 块曾在 inquiry 回填时被误删（测试不覆盖战斗属性→未报警），
      # 本测试锁定二者 combat_exp / max_neili / max_qi / max_jing，防回归。
      wwy = zy(world, "王维扬", "beijing:shufang")
      assert wwy.meta.stats.combat_exp == 3_500_000
      assert wwy.meta.vitals.max_neili == 5800
      assert wwy.meta.vitals.max_qi == 5200
      assert wwy.meta.vitals.max_jing == 4000

      wjj = zy(world, "王剑杰", "beijing:zhengting")
      assert wjj.meta.stats.combat_exp == 1_500_000
      assert wjj.meta.vitals.max_neili == 3200
      assert wjj.meta.vitals.max_qi == 3500
      assert wjj.meta.vitals.max_jing == 3500

      # 另三名也须有 combat（combat_exp > 0）
      for {name, room} <- [
            {"王剑英", "beijing:son_cabinet1"},
            {"戴永明", "beijing:front_yard2"},
            {"童兆和", "beijing:gate"}
          ] do
        assert zy(world, name, room).meta.stats.combat_exp > 0, "#{name} 应带 combat"
      end
    end

    test "王剑杰 no_teach 三条逐技能 map（由父/兄亲授）", %{world: world} do
      npc = zy(world, "王剑杰", "beijing:zhengting")

      assert npc.meta.teach.no_teach ==
               ["wai-bagua", "nei-bagua", "bagua-dao"]

      deny = npc.meta.teach.no_teach_deny
      assert deny["wai-bagua"] == "这个…外八卦神功…你还是找我爹或是我哥教你好了。"
      assert deny["nei-bagua"] == "我爹说过了，内八卦神功不能随便传授，你直接找我爹好了。"
      assert deny["bagua-dao"] == "八卦刀法向来便是由我父亲亲自教授。"

      # no_teach 的技能不得同时出现在 teach_skills 里
      for s <- ["wai-bagua", "nei-bagua", "bagua-dao"] do
        refute Map.has_key?(npc.meta.teach.teach_skills, s), "#{s} 不应同时在 teach_skills"
      end
    end

    test "王剑英 no_teach 两条逐技能 map（内八卦/八卦刀由父授）", %{world: world} do
      npc = zy(world, "王剑英", "beijing:son_cabinet1")

      assert npc.meta.teach.no_teach == ["nei-bagua", "bagua-dao"]
      assert npc.meta.teach.no_teach_deny["nei-bagua"] == "内八卦神功必须由我父亲亲自传授。"
      assert npc.meta.teach.no_teach_deny["bagua-dao"] == "八卦刀法向来便是由我父亲亲自教授。"
    end

    test "王维扬 7 门绝招 + 厚背紫金刀 give_item：门控字段与 ask_skill1-7 一致", %{
      world: world
    } do
      npc = zy(world, "王维扬", "beijing:shufang")

      # {key, perform_id, skill, gongxian, levels, level_order, gate_order}
      expected = [
        {"八卦震", "wai-bagua/zhen", "wai-bagua", 100, %{"force" => 100, "wai-bagua" => 60},
         ["force", "wai-bagua"], "lpc_kunlun"},
        {"神卦天印", "bazhen-zhang/yin", "bazhen-zhang", 500,
         %{"force" => 180, "bazhen-zhang" => 130}, ["force", "bazhen-zhang"], "lpc_kunlun"},
        {"乾坤一掷", "bagua-biao/zhi", "bagua-biao", 800, %{"force" => 200, "bagua-biao" => 120},
         ["force", "bagua-biao"], "lpc_kunlun"},
        {"翻卦连环掌", "youshen-zhang/fan", "youshen-zhang", 500,
         %{"force" => 160, "youshen-zhang" => 120}, ["force", "youshen-zhang"], "lpc_kunlun"},
        {"劈天神芒", "bagua-dao/mang", "bagua-dao", 1000,
         %{"bagua-dao" => 140, "wai-bagua" => 140, "force" => 200},
         ["bagua-dao", "wai-bagua", "force"], "lpc_kunlun"},
        {"天刀八势", "bagua-dao/tian", "bagua-dao", 2400,
         %{"bagua-dao" => 200, "wai-bagua" => 200, "nei-bagua" => 200},
         ["bagua-dao", "wai-bagua", "nei-bagua", "max-neili"], "lpc_zhenyuan_tian"},
        {"杀龙无悔", "bagua-dao/sha", "bagua-dao", 1800, %{"bagua-dao" => 180, "force" => 250},
         ["bagua-dao", "force"], "lpc_kunlun"}
      ]

      for {key, perform_id, skill, gongxian, levels, order, gate_order} <- expected do
        cfg = inquiry(npc, key)
        assert cfg, "王维扬应能回答「#{key}」"
        assert cfg["kind"] == "sect_master_grant", key
        assert cfg["gate_order"] == gate_order, key
        assert cfg["perform_id"] == perform_id, key
        assert cfg["skill"] == skill, key
        assert cfg["min_gongxian"] == gongxian, key
        assert cfg["cost_gongxian"] == gongxian, key
        assert cfg["min_levels"] == levels, key
        assert cfg["level_order"] == order, key
        assert cfg["family"] == "八卦门", key
      end

      # 天刀八势 max-neili 提取为 min_max_neili
      assert inquiry(npc, "天刀八势")["min_max_neili"] == 3200

      # 逐招 maxed 文案（LPC 原文，各招不同）
      assert inquiry(npc, "八卦震")["maxed"] == "这招我已经教过你了，自己下去练吧。"
      assert inquiry(npc, "神卦天印")["maxed"] == "这招我已经教过你了，自己下去练吧。"
      assert inquiry(npc, "乾坤一掷")["maxed"] == "这招我已经教过你了，自己下去练吧。"
      assert inquiry(npc, "翻卦连环掌")["maxed"] == "这招我已经教过你了，自己下去练吧。"
      assert inquiry(npc, "劈天神芒")["maxed"] == "我不是已经教会你了吗？"
      assert inquiry(npc, "天刀八势")["maxed"] == "你不是已经学会了吗？怎么，又给忘记了？"
      assert inquiry(npc, "杀龙无悔")["maxed"] == "唉…你自己下去练吧。"

      # learned 文案不带字面 \n：引擎 render("text") 逐字渲染，`\n` 不会被显示层
      # 反转义（与 clone_lib 168/293 主约定一致，本批全 8 NPC 统一不带 \n）。
      assert inquiry(npc, "八卦震")["learned"] == "你学会了「八卦震」。"
      assert inquiry(npc, "神卦天印")["learned"] == "你学会了「神卦天印」。"
      assert inquiry(npc, "乾坤一掷")["learned"] == "你学会了「乾坤一掷」。"
      assert inquiry(npc, "翻卦连环掌")["learned"] == "你学会了「翻卦连环掌」。"
      assert inquiry(npc, "劈天神芒")["learned"] == "你学会了「劈天神芒」。"
      assert inquiry(npc, "天刀八势")["learned"] == "你学会了「天刀八势」。"
      assert inquiry(npc, "杀龙无悔")["learned"] == "你学会了「杀龙无悔」。"

      # 天刀八势的四连提升 + 内力上界门槛
      tian = inquiry(npc, "天刀八势")
      assert tian["min_max_neili"] == 3200
      assert tian["level_deny"]["max-neili"] =~ "内力修为不足"

      assert length(tian["improve_skills"]) == 19,
             "天刀八势 应有 19 次 improve_skill（force×3/nei×3/parry×3/wai×3/blade×3/bagua×3/martial-cognize）"

      assert Enum.count(tian["improve_skills"], &(&1 == "force")) == 3
      assert Enum.count(tian["improve_skills"], &(&1 == "nei-bagua")) == 3
      assert Enum.count(tian["improve_skills"], &(&1 == "bagua-dao")) == 3

      # 杀龙无悔 的 shen 门在 LPC 已被注释 → 不得配置
      refute Map.has_key?(inquiry(npc, "杀龙无悔"), "max_shen")
      refute Map.has_key?(inquiry(npc, "杀龙无悔"), "min_shen")

      # 厚背紫金刀：give_item + master_id + 八卦刀 120 + 八卦门
      dao = inquiry(npc, "厚背紫金刀")
      assert dao["kind"] == "give_item"
      assert dao["item"] == "clone_lib:houbeidao"
      assert dao["unique"] == "true"
      assert dao["family"] == "八卦门"
      assert dao["master_id"] == "true"
      assert dao["min_skill_levels"] == %{"bagua_dao" => 120}
      assert dao["family_deny"] =~ "厚背紫金八卦刀是我八卦门的至宝"
      assert dao["master_deny"] =~ "只有我的弟子才配用厚背紫金刀"
      assert dao["min_skill_deny"] =~ "下去再练练你的八卦刀法"

      # #833 持有者遍历四分支（LPC ask_dao，asker 已限八卦门故无「你派」分支）
      assert dao["owner_check"] in [true, "true"]
      assert dao["owner_item_label"] == "厚背紫金刀"
      assert dao["owner_self_deny"] == "咦？厚背紫金刀现在不正是你拿着吗，怎么还反过来问我？"
      assert dao["owner_lost_deny"] == "你来晚了一步，我已经把厚背紫金刀借出去了。"
      assert dao["owner_sect_deny"] == "厚背紫金刀在暂时是你同门师兄{name}在用，你要用就去找他吧。"
      assert dao["owner_outsider_deny"] == "本门的厚背紫金刀现在落在了{name}手中，你要用就去把它夺回来吧！"
    end

    test "王剑杰 3 门 / 王剑英 2 门：level_order 与逐条文案落位", %{world: world} do
      jie = zy(world, "王剑杰", "beijing:zhengting")

      for {key, perform_id, gongxian, levels, order} <- [
            {"劈卦拳", "bagua-quan/gua", 100, %{"force" => 100, "bagua-quan" => 70},
             ["force", "bagua-quan"]},
            {"背心钉", "bagua-zhang/ding", 150, %{"force" => 120, "bagua-zhang" => 80},
             ["force", "bagua-zhang"]},
            {"蝰蟒盘身", "kuimang-dao/pan", 50, %{"force" => 60, "kuimang-dao" => 40},
             ["force", "kuimang-dao"]}
          ] do
        cfg = inquiry(jie, key)
        assert cfg["gate_order"] == "lpc_kunlun", key
        assert cfg["perform_id"] == perform_id, key
        assert cfg["min_gongxian"] == gongxian, key
        assert cfg["cost_gongxian"] == gongxian, key
        assert cfg["min_levels"] == levels, key
        assert cfg["level_order"] == order, key
        assert cfg["gongxian_deny"] == "你为镖局出力不够，这招我暂时不忙传你。", key
      end

      assert inquiry(jie, "劈卦拳")["skill_deny"] == "你连八卦拳法都没学，还谈什么绝招可言？"
      assert inquiry(jie, "背心钉")["skill_deny"] == "你连八卦掌法都没学，还谈什么绝招可言？"
      assert inquiry(jie, "蝰蟒盘身")["skill_deny"] == "你连蝰蟒刀法都没学，还谈什么绝招可言？"

      # learned 不带字面 \n（本批统一约定，同王维扬）
      assert inquiry(jie, "劈卦拳")["learned"] == "你学会了「劈卦拳」。"
      assert inquiry(jie, "背心钉")["learned"] == "你学会了「背心钉」。"
      assert inquiry(jie, "蝰蟒盘身")["learned"] == "你学会了「蝰蟒盘身」。"

      ying = zy(world, "王剑英", "beijing:son_cabinet1")

      for key <- ["掌中夹镖", "镖中现掌"] do
        cfg = inquiry(ying, key)
        assert cfg["gate_order"] == "lpc_kunlun", key
        assert cfg["family"] == "八卦门", key
        assert cfg["min_gongxian"] == 400, key
        assert cfg["cost_gongxian"] == 400, key
        # 双技能存在门：bagua-zhang 与 bagua-biao 都进 level_order
        assert cfg["level_order"] == ["bagua-zhang", "bagua-biao", "force"], key
        assert cfg["min_levels"]["bagua-zhang"] == 120, key
        assert cfg["min_levels"]["bagua-biao"] == 120, key
        assert cfg["skill_deny"] == "你连八卦掌都没学，谈什么绝招？", key
      end

      assert inquiry(ying, "掌中夹镖")["learned"] == "你学会了「掌中夹镖」。"
      assert inquiry(ying, "镖中现掌")["learned"] == "你学会了「镖中现掌」。"

      assert inquiry(ying, "掌中夹镖")["perform_id"] == "bagua-zhang/jia"

      assert inquiry(ying, "掌中夹镖")["maxed"] ==
               "该说的我都说完了，还有什么不明白就自己下去练！"

      assert inquiry(ying, "镖中现掌")["perform_id"] == "bagua-biao/xian"
      assert inquiry(ying, "镖中现掌")["maxed"] == "嗯？这招不是已经教过你了吗？"
      assert inquiry(ying, "掌中夹镖")["min_levels"]["force"] == 150
      assert inquiry(ying, "镖中现掌")["min_levels"]["force"] == 200
    end

    test "收徒门控：exp 与 bagua-xinfa 门槛按 LPC 逐 NPC 落位", %{world: world} do
      # 王维扬：exp 320000 + bagua-xinfa 100
      wwy = zy(world, "王维扬", "beijing:shufang").meta.apprentice
      assert wwy.min_exp == 320_000
      assert wwy.min_skills == %{"bagua-xinfa" => 100}
      assert wwy.min_exp_deny =~ "我收徒可是件大事"
      # #832 int/con 双低「且」门（permit 之后、exp 之前）
      assert wwy.min_int_con_both == 35
      assert wwy.int_con_deny == "你体质孱弱，为人又不机灵，我收下你有什么用？"

      # 王剑杰：仅 exp 20000
      wjj = zy(world, "王剑杰", "beijing:zhengting").meta.apprentice
      assert wjj.min_exp == 20000
      assert wjj.min_skills == %{}
      assert wjj.min_exp_deny =~ "再摸爬滚打一段时间"

      # 王剑英：exp 100000 + bagua-xinfa 80
      wjy = zy(world, "王剑英", "beijing:son_cabinet1").meta.apprentice
      assert wjy.min_exp == 100_000
      assert wjy.min_skills == %{"bagua-xinfa" => 80}
      assert wjy.min_skills_deny["bagua-xinfa"] =~ "内功修为太差"

      # 戴永明/童兆和：无 exp / 无技能门（permit_recruit 后即收）
      for {name, room} <- [{"戴永明", "beijing:front_yard2"}, {"童兆和", "beijing:gate"}] do
        a = zy(world, name, room).meta.apprentice
        assert a.min_exp == 0, name
        assert a.min_skills == %{}, name
      end

      # accept_msg 逐字
      assert zy(world, "戴永明", "beijing:front_yard2").meta.apprentice.accept_msg ==
               "既然这样，那你就留下吧。"

      assert zy(world, "童兆和", "beijing:gate").meta.apprentice.accept_msg ==
               "居然有人拜我为师？念在你有心，我就收下你好了。"
    end

    test "王维扬 accept 规则：引荐信/厚背紫金刀/其它 三分支（zhenyuan_wangweiyang 专用 handler）", %{world: world} do
      npc = zy(world, "王维扬", "beijing:shufang")
      rules = npc.meta.accept
      assert is_list(rules) and length(rules) == 3

      # 规则1：引荐信 → action "letter"（已会门由 handler 处理）
      letter_rule = Enum.find(rules, &(&1.action == "letter"))
      assert letter_rule, "应有 letter 规则"
      assert letter_rule.kind == "zhenyuan_wangweiyang"
      assert letter_rule.id == "clone_lib:sjmletter"

      # 规则2：厚背紫金刀 → action "houbei"
      houbei_rule = Enum.find(rules, &(&1.action == "houbei"))
      assert houbei_rule, "应有 houbei 规则"
      assert houbei_rule.kind == "zhenyuan_wangweiyang"
      assert houbei_rule.id == "clone_lib:houbeidao"

      # 规则3：其它物品 → kind "any"，拒收（accept = false）
      any_rule = Enum.find(rules, &(&1.kind == "any"))
      assert any_rule, "应有 any 兜底规则"
      assert any_rule.accept == false
      assert any_rule.fail_msg == ["你给我这种东西干什么？"]
    end

    test "王维扬 engage：拒绝比武（LPC accept_fight 返回 0）", %{world: world} do
      npc = zy(world, "王维扬", "beijing:shufang")
      # LPC accept_fight → command("say ...你不是我的对手...") + return 0
      assert npc.meta.engage[:fight].accept == false
    end

    test "门控联验：王维扬 八卦震 按 LPC 顺序逐条拒绝", %{world: world} do
      npc = zy(world, "王维扬", "beijing:shufang")
      cfg = inquiry(npc, "八卦震")

      base = %{
        family: "八卦门",
        shen: 0,
        gongxian: 100,
        performs: MapSet.new(),
        skills: %{"force" => 100, "wai-bagua" => 60}
      }

      # 达标
      assert {:ok, "wai-bagua/zhen", 100} =
               SectMaster.inquiry_grant(disciple(base), npc_stats(npc), cfg)

      # 非同门 → family_deny（在「已会」之后）
      other = disciple(%{base | family: "商家堡"})
      assert {:error, "大侠和本镖局素无来往，何出此言？\n"} = SectMaster.inquiry_grant(other, npc_stats(npc), cfg)

      # 未学外八卦 → skill_deny
      no_skill = disciple(%{base | skills: %{"force" => 100}})

      assert {:error, "你连外八卦都没学，谈什么绝招？\n"} =
               SectMaster.inquiry_grant(no_skill, npc_stats(npc), cfg)

      # 贡献不足 → gongxian_deny
      low_gong = disciple(%{base | gongxian: 50})

      assert {:error, "你在镖局内碌碌无为，这一招我暂时还不能传你。\n"} =
               SectMaster.inquiry_grant(low_gong, npc_stats(npc), cfg)

      # force 先于外八卦等级（level_order = [force, wai-bagua]）
      force_low = disciple(%{base | skills: %{"force" => 99, "wai-bagua" => 60}})

      assert {:error, "你的内功火候尚需提高，练好了再来找我吧。\n"} =
               SectMaster.inquiry_grant(force_low, npc_stats(npc), cfg)

      # 外八卦等级不足 → 外八卦文案（不是内功文案）
      quan_low = disciple(%{base | skills: %{"force" => 100, "wai-bagua" => 59}})

      assert {:error, "你的外八卦还练得不到家，自己下去练练再来吧！\n"} =
               SectMaster.inquiry_grant(quan_low, npc_stats(npc), cfg)

      # 已学会 → maxed
      known = disciple(%{base | performs: MapSet.new(["wai-bagua/zhen"])})

      assert {:error, "这招我已经教过你了，自己下去练吧。\n"} =
               SectMaster.inquiry_grant(known, npc_stats(npc), cfg)
    end

    test "门控联验：天刀八势 max-neili 在最终技能等级之后判定", %{world: world} do
      npc = zy(world, "王维扬", "beijing:shufang")
      cfg = inquiry(npc, "天刀八势")

      base = %{
        family: "八卦门",
        shen: 0,
        gongxian: 2400,
        skills: %{"bagua-dao" => 200, "wai-bagua" => 200, "nei-bagua" => 200},
        max_neili: 3200
      }

      assert {:ok, "bagua-dao/tian", 2400} =
               SectMaster.inquiry_grant(disciple(base), npc_stats(npc), cfg)

      # 内八卦不足 → 内八卦文案（在 max-neili 之前）
      nei_low =
        disciple(%{base | skills: %{"bagua-dao" => 200, "wai-bagua" => 200, "nei-bagua" => 199}})

      assert {:error, "你的内八卦神功还练得不到家，自己下去练练再来吧！\n"} =
               SectMaster.inquiry_grant(nei_low, npc_stats(npc), cfg)

      # 内力不足 → max_neili 文案（排在四个技能之后）
      neili_low = disciple(%{base | max_neili: 3199})

      assert {:error, "你的内力修为不足，施展不出这招，等你内力有所攀升后再来找我吧。\n"} =
               SectMaster.inquiry_grant(neili_low, npc_stats(npc), cfg)
    end

    test "门控联验：王剑英 掌中夹镖 force 排在双技能之后", %{world: world} do
      npc = zy(world, "王剑英", "beijing:son_cabinet1")
      cfg = inquiry(npc, "掌中夹镖")

      base = %{
        family: "八卦门",
        shen: 0,
        gongxian: 400,
        skills: %{"bagua-zhang" => 120, "bagua-biao" => 120, "force" => 150}
      }

      assert {:ok, "bagua-zhang/jia", 400} =
               SectMaster.inquiry_grant(disciple(base), npc_stats(npc), cfg)

      # 八卦镖不足 → 八卦镖文案（force 之后才判）
      biao_low =
        disciple(%{base | skills: %{"bagua-zhang" => 120, "bagua-biao" => 119, "force" => 150}})

      assert {:error, "你的八卦镖还练得不到家，自己下去练练再来吧！\n"} =
               SectMaster.inquiry_grant(biao_low, npc_stats(npc), cfg)

      # 内功不足（force 149）→ 内功文案（最后一关）
      force_low =
        disciple(%{base | skills: %{"bagua-zhang" => 120, "bagua-biao" => 120, "force" => 149}})

      assert {:error, "嗯，你的镖掌都已经娴熟了，但是切记内功火候是基础，这可半点马虎不得。\n"} =
               SectMaster.inquiry_grant(force_low, npc_stats(npc), cfg)
    end
  end

  # ---------------------------------------------------------------------------
  # 天地会（yunlong / 云龙门）—— Task #619 本批
  # LPC: kungfu/class/yunlong/{chen,ma,xuanzhen}.c + yunlong.h + tiandihui.h
  # ---------------------------------------------------------------------------
  describe "天地会 UCL 数据回填（Task #619）" do
    defp yl(world, name, room) do
      npc = npc(world, name, room)
      assert npc, "#{name} 应随世界加载（#{room}）"
      npc
    end

    test "三名天地会 NPC 的 teach 落位；陈近南 不带 family", %{world: world} do
      # 陈近南：11 技能；teach 无 family（疾电门控不含门派校验，见计划 §2.3）
      chen = yl(world, "陈近南", "beijing:qingmu_dating")
      assert chen.meta.teach

      assert chen.meta.teach.family == nil,
             "陈近南 teach 不应带 family（LPC ask_me 无 family 门）"

      assert map_size(chen.meta.teach.teach_skills) == 11
      assert chen.meta.teach.teach_skills["ningxue-shenzhao"].max == 250

      # 马超兴：13 技能，family = 云龙门
      ma = yl(world, "马超兴", "city:beimen")
      assert ma.meta.teach.family == "云龙门"
      assert map_size(ma.meta.teach.teach_skills) == 13

      # 玄贞道长：15 技能（beijing.ucl 置其于 qingmu_dayuan 大院）
      xz = yl(world, "玄贞道长", "beijing:qingmu_dayuan")
      assert xz.meta.teach.family == "云龙门"
      assert map_size(xz.meta.teach.teach_skills) == 15
    end

    test "三名 NPC 全部 deny_all 拒收（yunlong.h permit_recruit 直接 return 0）", %{
      world: world
    } do
      for {name, room} <- [
            {"陈近南", "beijing:qingmu_dating"},
            {"马超兴", "city:beimen"},
            {"玄贞道长", "beijing:qingmu_dayuan"}
          ] do
        a = yl(world, name, room).meta.apprentice
        assert a.deny_all == true, "#{name} 应拒收"
        assert a.deny_msg == "对不起，我云龙门不对外收徒。", name
      end
    end

    test "陈近南 4 键 ask_me 同闭包：疾电授艺 + shen 下限 + 凝血神爪 250", %{
      world: world
    } do
      npc = yl(world, "陈近南", "beijing:qingmu_dating")

      for key <- ["绝技", "绝招", "疾电", "凝血神爪"] do
        cfg = inquiry(npc, key)
        assert cfg["kind"] == "sect_master_grant", key
        assert cfg["perform_id"] == "ningxue-shenzhao/ji", key
        assert cfg["skill"] == "ningxue-shenzhao", key
        assert cfg["gate_order"] == "lpc_yunlong_chen", key
        # LPC ask_me 第二条：`if (! me->query("story/shenzhao"))`
        assert cfg["required_mark"] == "story/shenzhao", key
        assert cfg["mark_deny"] == "你打听这个干嘛？", key
        # LPC `shen < 1000000` → 「侠」字文案
        assert cfg["min_shen"] == 1_000_000, key
        assert cfg["shen_deny"] == "习武之人最重一个“侠”字，侠义方面你还做得不够！", key
        # LPC 末条 `query_skill("ningxue-shenzhao", 1) < 250`
        assert cfg["min_perform_skill"] == "ningxue-shenzhao", key
        assert cfg["min_levels"] == %{"ningxue-shenzhao" => 250}, key
        assert cfg["level_deny"]["ningxue-shenzhao"] == "你的凝血神爪还不到家，要多练练！", key
        assert cfg["maxed"] == "你真会开玩笑，会了还来找我。", key
        assert cfg["learned"] == "你学会了「疾电」这一招。", key
        assert cfg["improve_skills"] == ["claw"], key
        # 疾电无贡献门槛（LPC 不判 gongxian）
        refute Map.has_key?(cfg, "min_gongxian"), key
        refute Map.has_key?(cfg, "cost_gongxian"), key
      end

      # 2 条纯文本直答 + 2 条退会说明
      # "天地会" 为纯文本（LPC tiandihui.h do_join 首行 return，无可移植 map 结构）
      assert inquiry(npc, "天地会") == "只要是英雄好汉，都可以入我天地会(join tiandihui)。"
      assert inquiry(npc, "入会") == "还不快快如天地会一同反清复明。"

      for key <- ["退会", "tuihui"] do
        quit = inquiry(npc, key)
        assert quit["kind"] == "tiandihui_quit", key
        assert quit["party_name"] == "天地会", key
        assert quit["not_member_msg"] =~ "你还没加入我天地会呢，退什么退？", key
        assert quit["quit_say"] == "反清复明，就要坚贞志士，你去吧! ", key
      end
    end

    test "门控联验：陈近南 疾电 按 LPC 顺序（story → shen → 凝血神爪 → 过门）", %{
      world: world
    } do
      npc = yl(world, "陈近南", "beijing:qingmu_dating")
      cfg = inquiry(npc, "疾电")

      # 无 family 门：外派玩家（family 非云龙门）同样只按 story/shen/技能判定
      base = %{
        family: nil,
        marks: %{"story/shenzhao" => 1},
        shen: 1_000_000,
        gongxian: 0,
        performs: MapSet.new(),
        skills: %{"ningxue-shenzhao" => 250}
      }

      assert {:ok, "ningxue-shenzhao/ji", 0} =
               SectMaster.inquiry_grant(disciple(base), npc_stats(npc), cfg)

      # story/shenzhao 缺失 → 即使 shen 不足、技能未学也先命中 mark_deny
      no_mark = disciple(%{base | marks: %{}, shen: 0, skills: %{}})

      assert {:error, "你打听这个干嘛？\n"} = SectMaster.inquiry_grant(no_mark, npc_stats(npc), cfg)

      # 侠义不足（shen 0）→ shen_deny；LPC 的 shen 门早于技能门
      low_shen = disciple(%{base | shen: 0, skills: %{}})

      assert {:error, "习武之人最重一个“侠”字，侠义方面你还做得不够！\n"} =
               SectMaster.inquiry_grant(low_shen, npc_stats(npc), cfg)

      # 凝血神爪 249 → 「还不到家」（min_perform_skill 门）
      low_skill = disciple(%{base | skills: %{"ningxue-shenzhao" => 249}})

      assert {:error, "你的凝血神爪还不到家，要多练练！"} =
               SectMaster.inquiry_grant(low_skill, npc_stats(npc), cfg)

      # 完全未学 → skill_deny
      no_skill = disciple(%{base | skills: %{}})

      assert {:error, "你连这门功夫都没学，还谈什么绝招可言？\n"} =
               SectMaster.inquiry_grant(no_skill, npc_stats(npc), cfg)

      # 已学会 → maxed（先于 story 门）
      known = disciple(%{base | marks: %{}, performs: MapSet.new(["ningxue-shenzhao/ji"])})
      assert {:error, "你真会开玩笑，会了还来找我。\n"} = SectMaster.inquiry_grant(known, npc_stats(npc), cfg)
    end

    test "天地会 join 为死代码；退会两条键走 tiandihui_quit（tiandihui.h do_join 首行 return）", %{
      world: world
    } do
      # LPC tiandihui.h 的 do_join 首行即 notify_fail，永不可达 → 无「入会」可移植逻辑
      chen = yl(world, "陈近南", "beijing:qingmu_dating")
      assert is_map(chen.meta.inquiries)
      # "天地会" / "入会" 为纯文本（LPC tiandihui.h do_join 首行 return，死代码）
      assert chen.meta.inquiries["天地会"] == "只要是英雄好汉，都可以入我天地会(join tiandihui)。"
      assert chen.meta.inquiries["入会"] == "还不快快如天地会一同反清复明。"
      assert chen.meta.inquiries["退会"]["kind"] == "tiandihui_quit"
      assert chen.meta.inquiries["tuihui"]["kind"] == "tiandihui_quit"
    end
  end

  # ---------------------------------------------------------------------------
  # 大理段氏（duan / 段氏皇族）—— Task #838-#842 本批
  # LPC: kungfu/class/duan/{duan.h,*.c}（14 NPC / 14 ask_skill / 11 permit_recruit）
  # ---------------------------------------------------------------------------

  describe "大理段氏 UCL 数据回填（Task #840）" do
    defp dm(world, name, room) do
      npc = npc(world, name, room)
      assert npc, "#{name} 应随世界加载（#{room}）"
      npc
    end

    test "14 名段氏 NPC 的 teach 全覆盖；11 名收徒门控逐字落位", %{world: world} do
      for {name, room, skill_count, recruit?} <- [
            {"巴天石", "dali:sikong", 13, true},
            {"褚万里", "dali:wangfugate", 13, true},
            {"刀白凤", "dali:yuxuguan", 19, true},
            {"段延庆", "wanjiegu:backyard", 18, false},
            {"段誉", "xiaoyao:qingcaop", 13, false},
            {"段正淳", "dali:neitang", 18, true},
            {"段正明", "dali:qiandian", 20, true},
            {"范骅", "dali:sima", 13, true},
            {"傅思归", "dali:wangfulu", 13, true},
            {"高升泰", "dali:louti", 13, true},
            {"古笃诚", "dali:tingfang", 13, true},
            {"华赫艮", "dali:situ", 13, true},
            {"一灯大师", "dali:qingchi", 22, false},
            {"朱丹臣", "dali:shufang", 13, true}
          ] do
        npc = dm(world, name, room)

        assert npc.meta.teach, "#{name} 应有 teach"
        assert npc.meta.teach.family == "段氏皇族", "#{name} teach.family"

        assert map_size(npc.meta.teach.teach_skills) == skill_count,
               "#{name} teach_skills 应为 #{skill_count} 项，实际 #{map_size(npc.meta.teach.teach_skills)}"

        if recruit? do
          gate = npc.meta.apprentice
          assert gate, "#{name} 应有 apprentice"
          assert gate.family == "段氏皇族", "#{name} apprentice.family"
          assert gate.permit_recruit == true, "#{name} permit_recruit"
          # duan.h permit_recruit 三句逐字覆写
          assert gate.betray_sect_deny == "既然离开了我们段家，就不要回来了"
          assert gate.betray_times_deny == "哼，我们大理段氏最痛恨的就是不忠不义之徒。"
          assert gate.other_family_deny == "你当年跑出去的时候怎么就没想过要回来？"
        else
          # yideng.c / duanyq.c / duanyu.c 无 attempt_apprentice；
          # 一灯大师 UCL 保留 apprentice = { deny_all = true }（LPC 无 attempt_apprentice，但数据层标记明确拒收）
          assert is_nil(npc.meta.apprentice) or npc.meta.apprentice.deny_all == true,
                 "#{name} 不应收徒（apprentice=#{inspect npc.meta.apprentice}）"
        end
      end
    end

    test "14 名 NPC combat 块完整（防 inquiry 回填误删战斗属性）", %{world: world} do
      # 历史教训：王剑杰/王维扬 combat 块曾在 inquiry 回填时被误删且测试未覆盖；
      # 这里把段氏 14 NPC 的 combat_exp/max_neili/max_qi/max_jing 全部锁住。
      for {name, room, exp, neili, qi, jing} <- [
            {"巴天石", "dali:sikong", 1_500_000, 3200, 3000, 1800},
            {"褚万里", "dali:wangfugate", 500_000, 2200, 1800, 1000},
            {"刀白凤", "dali:yuxuguan", 800_000, 3000, 2500, 1200},
            {"段延庆", "wanjiegu:backyard", 3_000_000, 7000, 6000, 4000},
            {"段誉", "xiaoyao:qingcaop", 1_500_000, 9000, 5000, 2500},
            {"段正淳", "dali:neitang", 2_500_000, 5800, 4500, 3000},
            {"段正明", "dali:qiandian", 3_000_000, 7000, 6000, 4000},
            {"范骅", "dali:sima", 1_500_000, 3200, 3000, 1800},
            {"傅思归", "dali:wangfulu", 500_000, 2200, 1800, 1000},
            {"高升泰", "dali:louti", 2_500_000, 5800, 4500, 3000},
            {"古笃诚", "dali:tingfang", 500_000, 2200, 1800, 1000},
            {"华赫艮", "dali:situ", 1_500_000, 3200, 3000, 1800},
            {"一灯大师", "dali:qingchi", 4_000_000, 8000, 6500, 5000},
            {"朱丹臣", "dali:shufang", 500_000, 2200, 1800, 1000}
          ] do
        npc = dm(world, name, room)

        assert npc.meta.stats.combat_exp == exp, "#{name} combat_exp"
        assert npc.meta.vitals.max_neili == neili, "#{name} max_neili"
        assert npc.meta.vitals.max_qi == qi, "#{name} max_qi"
        assert npc.meta.vitals.max_jing == jing, "#{name} max_jing"
      end
    end

    test "14 条 sect_master_grant：perform_id / 门控字段 / gate_order 与 LPC 一致", %{
      world: world
    } do
      # 元组：NPC / 房间 / 问询键 / perform_id / gate_order / min_gongxian / cost /
      #      min_shen（nil = LPC 无此门）/ level_order / min_levels（loader 已归一 `_`→`-`）
      for {name, room, key, perform_id, gate, gongxian, cost, shen, order, levels} <- [
            {
              "一灯大师",
              "dali:qingchi",
              "先天功乾阳剑气",
              "xiantian-gong/jian",
              "lpc_duan_yideng",
              3000,
              3000,
              50_000,
              ["force", "max-neili", "xiantian-gong", "yiyang-zhi", "jingluo-xue"],
              %{
                "force" => 500,
                "xiantian-gong" => 280,
                "yiyang-zhi" => 280,
                "jingluo-xue" => 200
              }
            },
            {
              "一灯大师",
              "dali:qingchi",
              "阳关三叠",
              "yiyang-zhi/die",
              "lpc_duan",
              2500,
              2500,
              50_000,
              ["force", "max-neili", "jingluo-xue", "yiyang-zhi"],
              %{
                "force" => 300,
                "jingluo-xue" => 200,
                "yiyang-zhi" => 200
              }
            },
            {
              "段正淳",
              "dali:neitang",
              "乾阳神指",
              "qiantian-zhi/zhi",
              "lpc_kunlun",
              50,
              50,
              nil,
              ["force", "max-neili", "qiantian-zhi"],
              %{"force" => 100, "qiantian-zhi" => 80}
            },
            {
              "段正淳",
              "dali:neitang",
              "惊天一剑",
              "duanjia-jian/jing",
              "lpc_duan",
              300,
              300,
              0,
              ["force", "max-neili", "duanjia-jian"],
              %{"force" => 120, "duanjia-jian" => 80}
            },
            {
              "段正淳",
              "dali:neitang",
              "金玉满堂",
              "jinyu-quan/man",
              "lpc_kunlun",
              150,
              150,
              nil,
              ["force", "max-neili", "jinyu-quan"],
              %{"force" => 100, "jinyu-quan" => 80}
            },
            {
              "段正淳",
              "dali:neitang",
              "风云变幻",
              "wuluo-zhang/bian",
              "lpc_kunlun",
              150,
              150,
              nil,
              ["force", "max-neili", "wuluo-zhang"],
              %{"force" => 100, "wuluo-zhang" => 100}
            },
            {
              "段正明",
              "dali:qiandian",
              "一指乾坤",
              "yiyang-zhi/qian",
              "lpc_duan",
              1000,
              1000,
              30_000,
              ["force", "max-neili", "jingluo-xue", "yiyang-zhi"],
              %{
                "force" => 220,
                "jingluo-xue" => 160,
                "yiyang-zhi" => 160
              }
            },
            {
              "段正明",
              "dali:qiandian",
              "五绝连环",
              "duanjia-jian/lian",
              "lpc_duan",
              400,
              400,
              0,
              ["force", "duanjia-jian"],
              %{"force" => 160, "duanjia-jian" => 120}
            },
            {
              "段正明",
              "dali:qiandian",
              "神指点穴",
              "yiyang-zhi/dian",
              "lpc_duan",
              400,
              400,
              20_000,
              ["force", "max-neili", "jingluo-xue", "yiyang-zhi"],
              %{
                "force" => 160,
                "jingluo-xue" => 120,
                "yiyang-zhi" => 120
              }
            },
            {
              "段正明",
              "dali:qiandian",
              "起死回生",
              "yiyang-zhi/heal",
              "lpc_kunlun",
              800,
              800,
              nil,
              ["force", "max-neili", "jingluo-xue", "yiyang-zhi"],
              %{
                "force" => 150,
                "jingluo-xue" => 100,
                "yiyang-zhi" => 100
              }
            },
            {
              "刀白凤",
              "dali:yuxuguan",
              "凤栖于梧",
              "feifeng-bian/xi",
              "lpc_kunlun",
              300,
              300,
              0,
              ["force", "max-neili", "feifeng-bian"],
              %{"force" => 150, "feifeng-bian" => 120}
            },
            {
              "古笃诚",
              "dali:tingfang",
              "错字诀",
              "pangen-cuojiefu/cuo",
              "lpc_kunlun",
              150,
              150,
              nil,
              ["force", "max-neili", "pangen-cuojiefu"],
              %{"force" => 120, "pangen-cuojiefu" => 100}
            },
            {
              "华赫艮",
              "dali:situ",
              "弑元诀",
              "yuezhao-gong/shi",
              "lpc_kunlun",
              400,
              400,
              nil,
              ["force", "max-neili", "yuezhao-gong"],
              %{"force" => 200, "yuezhao-gong" => 130}
            },
            {
              "朱丹臣",
              "dali:shufang",
              "透骨钉",
              "qingliang-daxuefa/ding",
              "lpc_kunlun",
              400,
              400,
              nil,
              ["force", "max-neili", "qingliang-daxuefa"],
              %{"force" => 150, "qingliang-daxuefa" => 100}
            }
          ] do
        cfg = inquiry(dm(world, name, room), key)

        assert cfg, "#{name} 应能回答「#{key}」"
        assert cfg["kind"] == "sect_master_grant"
        assert cfg["perform_id"] == perform_id
        assert cfg["skill"] == hd(String.split(perform_id, "/"))
        assert cfg["family"] == "段氏皇族"
        assert cfg["gate_order"] == gate, "#{key} gate_order"
        assert cfg["min_gongxian"] == gongxian, "#{key} min_gongxian"
        assert cfg["cost_gongxian"] == cost, "#{key} cost_gongxian"
        assert cfg["min_shen"] == shen, "#{key} min_shen"
        assert cfg["level_order"] == order, "#{key} level_order"
        assert cfg["min_levels"] == levels, "#{key} min_levels"
        assert is_binary(cfg["maxed"]) and byte_size(cfg["maxed"]) > 0
        assert is_binary(cfg["skill_deny"]) and byte_size(cfg["skill_deny"]) > 0
        assert is_binary(cfg["gongxian_deny"]) and byte_size(cfg["gongxian_deny"]) > 0
        assert is_binary(cfg["learned"]) and byte_size(cfg["learned"]) > 0
        assert is_list(cfg["improve_skills"]) and cfg["improve_skills"] != []
      end

      # 段氏的负神门（shen < 0）逐句使用 LPC 原文，不得被通用文案覆盖
      assert inquiry(dm(world, "段正淳", "dali:neitang"), "惊天一剑")["shen_deny"] ==
               "算了吧，传你绝招只怕你又去作恶！"

      assert inquiry(dm(world, "刀白凤", "dali:yuxuguan"), "凤栖于梧")["shen_deny"] ==
               "哼，你还嫌你在外面惹的祸事不够么？"

      # 带动态敬称前缀的 family_deny 保留 LPC 原文尾句（#830/#832 同类约定）
      assert inquiry(dm(world, "古笃诚", "dali:tingfang"), "错字诀")["family_deny"] ==
               "和古某素不相识，何出此言？"

      for {name, room, key} <- [
            {"华赫艮", "dali:situ", "弑元诀"},
            {"朱丹臣", "dali:shufang", "透骨钉"},
            {"刀白凤", "dali:yuxuguan", "凤栖于梧"}
          ] do
        assert inquiry(dm(world, name, room), key)["family_deny"] ==
                 "和我素无瓜葛，何出此言？"
      end

      # #844 两本脉经早已切到真实 give_item 实现；旧断言仍找 GAP 占位文本。
      zm = dm(world, "段正明", "dali:qiandian")

      assert zm.meta.inquiries["王叔和脉经"]["kind"] == "give_item"
      assert zm.meta.inquiries["王叔和脉经"]["item"] == "clone_lib:jingluoxue1"
      assert zm.meta.inquiries["玉颧神脉经"]["kind"] == "give_item"
      assert zm.meta.inquiries["玉颧神脉经"]["item"] == "clone_lib:jingluoxue2"

      # 全部段氏角色的 "inquire about skillN (unimplemented)" 占位清零
      duan_names = [
        "巴天石",
        "褚万里",
        "刀白凤",
        "段延庆",
        "段誉",
        "段正淳",
        "段正明",
        "范骅",
        "傅思归",
        "高升泰",
        "古笃诚",
        "华赫艮",
        "一灯大师",
        "朱丹臣"
      ]

      for npc <- world.characters, npc.name in duan_names do
        if is_binary(npc.meta.inquiries) do
          refute String.contains?(npc.meta.inquiries, "unimplemented"),
                 "#{npc.name} 仍保留未实现问询占位"
        end

        if is_map(npc.meta.inquiries) do
          refute Enum.any?(npc.meta.inquiries, fn {_k, v} ->
                   is_binary(v) and String.contains?(v, "unimplemented")
                 end),
                 "#{npc.name} 仍保留未实现问询占位"
        end
      end
    end

    test "门控联验：「神指点穴」走 lpc_duan（贡献先于侠义），逐条命中 LPC 文案", %{
      world: world
    } do
      cfg = inquiry(dm(world, "段正明", "dali:qiandian"), "神指点穴")

      base =
        disciple(%{
          family: "段氏皇族",
          gongxian: 400,
          shen: 20_000,
          max_neili: 1800,
          skills: %{
            "force" => 160,
            "jingluo-xue" => 120,
            "yiyang-zhi" => 120
          }
        })

      assert {:ok, "yiyang-zhi/dian", 400} =
               SectMaster.inquiry_grant(base, npc_stats(dm(world, "段正明", "dali:qiandian")), cfg)

      # 已学会 → maxed
      known = %{base | performs: MapSet.new(["yiyang-zhi/dian"])}

      assert {:error, text} =
               SectMaster.inquiry_grant(known, npc_stats(dm(world, "段正明", "dali:qiandian")), cfg)

      assert text =~ "你不是已经学会了么？"

      # 外派 → family_deny
      outsider = %{base | family: "大理段氏"}

      assert {:error, text} =
               SectMaster.inquiry_grant(
                 outsider,
                 npc_stats(dm(world, "段正明", "dali:qiandian")),
                 cfg
               )

      assert text =~ "你又不是我们段家的传人"

      # 未学一阳指 → skill_deny
      no_skill = %{base | skills: %{}}

      assert {:error, text} =
               SectMaster.inquiry_grant(
                 no_skill,
                 npc_stats(dm(world, "段正明", "dali:qiandian")),
                 cfg
               )

      assert text =~ "你连一阳指诀都没学"

      # 贡献不足 + 侠义也不足 → 必须是「贡献」先拦（lpc_duan 的关键差异）
      low_both = %{base | gongxian: 399, shen: 0}

      assert {:error, text} =
               SectMaster.inquiry_grant(
                 low_both,
                 npc_stats(dm(world, "段正明", "dali:qiandian")),
                 cfg
               )

      assert text =~ "你在族里碌碌无为"

      # 贡献够、侠义不足 → shen_deny
      low_shen = %{base | shen: 19_999}

      assert {:error, text} =
               SectMaster.inquiry_grant(
                 low_shen,
                 npc_stats(dm(world, "段正明", "dali:qiandian")),
                 cfg
               )

      assert text =~ "你侠义正事做得不够"

      # 四项等级门槛按 LPC 顺序逐条命中
      for {skill, text} <- [
            {"force", "你内功的修为还不够"},
            {"max-neili", "你的内力修为还不够"},
            {"jingluo-xue", "你对经络学的了解还不透彻"},
            {"yiyang-zhi", "你的一阳指诀功力还不够"}
          ] do
        weak =
          case skill do
            "max-neili" ->
              %{base | max_neili: 1799}

            key ->
              skills = base.skills
              low = Map.get(skills, key) - 1
              %{base | skills: Map.put(skills, key, low)}
          end

        assert {:error, deny} =
                 SectMaster.inquiry_grant(weak, npc_stats(dm(world, "段正明", "dali:qiandian")), cfg)

        assert deny =~ text, "#{skill} 应命中对应文案，实际 #{deny}"
      end
    end

    test "段正明收徒门：lpc_xuanming 顺序（shen → duanshi-xinfa → exp）与逐字文案", %{
      world: world
    } do
      gate = dm(world, "段正明", "dali:qiandian").meta.apprentice

      assert gate.gate_order == "lpc_xuanming"
      assert gate.min_shen == 50_000
      assert gate.min_shen_deny == "你江湖上的名声不怎么样，这样的人如何能够治好国家？"
      assert gate.min_skills == %{"duanshi-xinfa" => 100}
      assert gate.min_exp == 400_000
      assert gate.min_exp_deny == "你实战经验太低，应好好在江湖上历炼，不要失了段氏的面子。"

      student = %{
        meta: %{
          family: %{name: "段氏皇族"},
          env: %{born_family: "段氏皇族"},
          stats: %{
            shen: 50_000,
            combat_exp: 400_000,
            skills: %{"duanshi-xinfa" => 100}
          }
        }
      }

      assert :ok = SectMaster.recruit_gate?(nil, student, gate)

      low_shen = put_in(student, [:meta, :stats, :shen], 49_999)
      assert {:error, reason} = SectMaster.recruit_gate?(nil, low_shen, gate)
      assert reason =~ "治好国家"

      low_skill = put_in(student, [:meta, :stats, :skills], %{"duanshi-xinfa" => 99})

      assert {:error, reason} = SectMaster.recruit_gate?(nil, low_skill, gate)
      assert reason =~ "你先好好学习我们段家的心法"

      low_exp = put_in(student, [:meta, :stats, :combat_exp], 399_999)
      assert {:error, reason} = SectMaster.recruit_gate?(nil, low_exp, gate)
      assert reason =~ "段氏的面子"
    end
  end

  # ---------------------------------------------------------------------------
  # 峨眉派（emei / 峨嵋派）—— Task #847-#851 本批
  # LPC: kungfu/class/emei/{emei.h,tobebonze.h,*.c}（28 个 .c，25 个已在 ex）
  # ---------------------------------------------------------------------------

  describe "峨眉派 UCL 数据回填（Task #849）" do
    defp em(world, name, room) do
      npc = npc(world, name, room)
      assert npc, "#{name} 应随世界加载（#{room}）"
      npc
    end

    test "24 名 emei NPC 的 teach/no_teach/apprentice 与 LPC 一致（含 #691 旧块修正）", %{
      world: world
    } do
      # 元组：NPC / 房间 / teach_skills 项数 / no_teach 项数 / 收徒 / bonze 师父
      for {name, room, skills, no_teach_count, recruit?, bonze?} <- [
            {"贝锦仪", "emei:duguangtai", 15, 0, true, false},
            {"静道师太", "emei:cangjingge", 15, 0, true, true},
            {"方碧琳", "emei:yunufeng", 14, 0, true, false},
            {"静风师太", "emei:chuwujian", 15, 0, true, true},
            {"风陵师太", "emei:jinding", 23, 1, true, true},
            {"静和师太", "emei:hcaeast", 20, 1, true, true},
            {"静慧师太", "emei:qfadadian", 20, 1, true, true},
            {"静迦师太", "emei:wanxingan", 20, 1, true, true},
            {"静空师太", "emei:wnadian", 20, 1, true, true},
            {"李明霞", "emei:huayanding", 15, 0, true, false},
            {"赵灵珠", "emei:lianhuashi", 15, 0, true, false},
            {"灭绝师太", "emei:hcahoudian", 24, 1, true, true},
            {"苏梦清", "emei:lianhuashi", 15, 0, true, false},
            {"文方小师太", "emei:wnadian", 4, 0, false, false},
            {"文晖小师太", "emei:hcaeast", 4, 0, false, false},
            {"文清小师太", "emei:hcawest", 4, 0, false, false},
            {"文音小师太", "emei:qfadadian", 4, 0, false, false},
            {"静闲师太", "emei:qingyinge", 20, 1, true, true},
            {"静心师太", "emei:hcazhengdian", 20, 1, true, true},
            {"静虚师太", "emei:hcaguangchang", 20, 1, true, true},
            {"静玄师太", "emei:woyunan", 20, 1, true, true},
            {"静照师太", "emei:lingwenge", 20, 1, true, true},
            {"静真师太", "emei:fushouan", 20, 1, true, true},
            {"周芷若", "emei:qinggong", 23, 6, true, false}
          ] do
        npc = em(world, name, room)
        teach = npc.meta.teach

        assert teach, "#{name} 应有 teach"
        assert teach.family == "峨嵋派", "#{name} teach.family"

        assert map_size(teach.teach_skills) == skills,
               "#{name} teach_skills 应为 #{skills}，实际 #{map_size(teach.teach_skills)}"

        assert length(teach.no_teach) == no_teach_count, "#{name} no_teach"

        if recruit? do
          gate = npc.meta.apprentice
          assert gate, "#{name} 应有 apprentice"
          assert gate.family == "峨嵋派"
          assert gate.gender == "女性", "#{name} 峨嵋派不收男弟子"
          assert gate.gate_order == "gender_first", "#{name} 性别门先于 permit_recruit"
          assert gate.permit_recruit == true
          assert gate.betray_sect_deny == "你当年既然离开了峨嵋派，今天又何必回来？"
          assert gate.betray_times_deny == "你欺师灭主，背叛师门，这种人我们峨嵋派不会收留的。"

          if bonze? do
            assert gate.require_class == "bonze", "#{name} bonze 师父不收俗家弟子"
            assert gate.class_deny == "阿弥陀佛！贫尼不收俗家弟子。"
          else
            assert is_nil(gate.require_class), "#{name} 非 bonze 师父"
          end
        else
          assert is_nil(npc.meta.apprentice), "#{name} 无 attempt_apprentice"
        end
      end

      # #691 旧块曾编造 max=60 / gongxian=2|3：现已按 LPC set_skill 原值重写
      miejue = em(world, "灭绝师太", "emei:hcahoudian")
      assert miejue.meta.teach.teach_skills["linji-zhuang"].max == 260
      assert miejue.meta.teach.teach_skills["linji-zhuang"].gongxian == 0
      assert miejue.meta.teach.teach_skills["emei-xinfa"].max == 260
      assert map_size(miejue.meta.teach.teach_skills) == 24
      assert "emei-jiuyang" in miejue.meta.teach.no_teach

      # 周芷若 6 项 no_teach 逐技能文案
      zhou = em(world, "周芷若", "emei:qinggong")

      assert Enum.sort(zhou.meta.teach.no_teach) ==
               Enum.sort([
                 "yinlong-bian",
                 "jiuyin-baiguzhao",
                 "cuixin-zhang",
                 "yijin-duangu",
                 "shexing-lifan",
                 "linji-zhuang"
               ])

      assert zhou.meta.teach.no_teach_deny["linji-zhuang"] == "想学临济十二庄找我师父去。"
    end

    test "24 名 emei NPC combat 块完整（防 inquiry 回填误删战斗属性）", %{world: world} do
      for {name, room, exp, neili, qi, jing} <- [
            {"贝锦仪", "emei:duguangtai", 250_000, 2500, 2100, 1000},
            {"静道师太", "emei:cangjingge", 180_000, 2500, 2300, 1200},
            {"方碧琳", "emei:yunufeng", 70_000, 1500, 1200, 600},
            {"静风师太", "emei:chuwujian", 250_000, 2400, 1800, 900},
            {"风陵师太", "emei:jinding", 5_000_000, 8000, 7000, 6000},
            {"静和师太", "emei:hcaeast", 800_000, 2700, 2200, 1100},
            {"静慧师太", "emei:qfadadian", 800_000, 3300, 3100, 1600},
            {"静迦师太", "emei:wanxingan", 800_000, 3300, 3000, 1500},
            {"静空师太", "emei:wnadian", 800_000, 2900, 2800, 500},
            {"李明霞", "emei:huayanding", 90_000, 1800, 1600, 800},
            {"赵灵珠", "emei:lianhuashi", 250_000, 2500, 2100, 1000},
            {"灭绝师太", "emei:hcahoudian", 2_500_000, 6000, 4500, 3000},
            {"苏梦清", "emei:lianhuashi", 250_000, 2500, 2100, 1000},
            {"文方小师太", "emei:wnadian", 2_000, 150, 150, 100},
            {"文晖小师太", "emei:hcaeast", 2_000, 150, 150, 100},
            {"文清小师太", "emei:hcawest", 2_000, 150, 150, 100},
            {"文音小师太", "emei:qfadadian", 2_000, 150, 150, 100},
            {"静闲师太", "emei:qingyinge", 800_000, 3300, 3100, 1600},
            {"静心师太", "emei:hcazhengdian", 130_000, 5000, 5000, 3000},
            {"静虚师太", "emei:hcaguangchang", 800_000, 3300, 3100, 1600},
            {"静玄师太", "emei:woyunan", 800_000, 3300, 3100, 1600},
            {"静照师太", "emei:lingwenge", 110_000, 2500, 2100, 1000},
            {"静真师太", "emei:fushouan", 110_000, 2500, 2100, 1000},
            {"周芷若", "emei:qinggong", 2_500_000, 6000, 5000, 3000}
          ] do
        npc = em(world, name, room)
        assert npc.meta.stats.combat_exp == exp, "#{name} combat_exp"
        assert npc.meta.vitals.max_neili == neili, "#{name} max_neili"
        assert npc.meta.vitals.max_qi == qi, "#{name} max_qi"
        assert npc.meta.vitals.max_jing == jing, "#{name} max_jing"
      end
    end

    test "11 条 sect_master_grant：perform_id / 门控字段 / lpc_emei 与 LPC 一致", %{
      world: world
    } do
      # 元组：NPC / 房间 / 键 / perform_id / 贡献 / shen / level_order / min_levels / improve
      for {name, room, key, perform, gx, shen, order, levels, improve} <- [
            {
              "灭绝师太",
              "emei:hcahoudian",
              "灭剑",
              "huifeng-jian/mie",
              1000,
              30_000,
              ["force", "huifeng-jian"],
              %{"force" => 180, "huifeng-jian" => 120},
              ["sword", "sword", "huifeng-jian", "huifeng-jian", "martial-cognize"]
            },
            {
              "灭绝师太",
              "emei:hcahoudian",
              "绝剑",
              "huifeng-jian/jue",
              1800,
              30_000,
              ["force", "huifeng-jian"],
              %{"force" => 300, "huifeng-jian" => 180},
              ["sword", "sword", "huifeng-jian", "huifeng-jian", "martial-cognize"]
            },
            {
              "灭绝师太",
              "emei:hcahoudian",
              "星罗棋布",
              "sixiang-zhang/xing",
              80,
              5_000,
              ["force", "sixiang-zhang"],
              %{"force" => 100, "sixiang-zhang" => 70},
              ["strike", "strike", "sixiang-zhang", "sixiang-zhang", "martial-cognize"]
            },
            {
              "灭绝师太",
              "emei:hcahoudian",
              "八式合一",
              "jinding-zhang/bashi",
              250,
              8_000,
              ["force", "jinding-zhang"],
              %{"force" => 120, "jinding-zhang" => 100},
              ["strike", "strike", "jinding-zhang", "jinding-zhang", "martial-cognize"]
            },
            {
              "灭绝师太",
              "emei:hcahoudian",
              "截筋断脉",
              "jieshou-jiushi/jie",
              300,
              12_000,
              ["max-neili", "force", "jieshou-jiushi"],
              %{"force" => 120, "jieshou-jiushi" => 100},
              ["hand", "hand", "jieshou-jiushi", "jieshou-jiushi", "martial-cognize"]
            },
            {
              "灭绝师太",
              "emei:hcahoudian",
              "凌空指穴",
              "tiangang-zhi/ling",
              250,
              10_000,
              ["max-neili", "force", "tiangang-zhi"],
              %{"force" => 100, "tiangang-zhi" => 100},
              ["finger", "finger", "tiangang-zhi", "tiangang-zhi", "martial-cognize"]
            },
            {
              "灭绝师太",
              "emei:hcahoudian",
              "无形幻影",
              "yanxing-dao/huan",
              300,
              15_000,
              ["max-neili", "force", "yanxing-dao"],
              %{"force" => 120, "yanxing-dao" => 80},
              ["blade", "blade", "yanxing-dao", "yanxing-dao", "martial-cognize"]
            },
            {
              "灭绝师太",
              "emei:hcahoudian",
              "佛光初现",
              "emei-jian/xian",
              50,
              3_000,
              ["force", "emei-jian"],
              %{"force" => 80, "emei-jian" => 60},
              ["sword", "sword", "emei-jian", "emei-jian", "martial-cognize"]
            },
            {
              "灭绝师太",
              "emei:hcahoudian",
              "伏魔剑诀",
              "yitian-jian/fumo",
              500,
              20_000,
              ["force", "yitian-jian"],
              %{"force" => 180, "yitian-jian" => 120},
              ["sword", "sword", "yitian-jian", "yitian-jian", "martial-cognize"]
            },
            {
              "风陵师太",
              "emei:jinding",
              "云海明灯",
              "piaoxue-zhang/yun",
              1800,
              40_000,
              ["force", "max-neili", "piaoxue-zhang"],
              %{"force" => 200, "piaoxue-zhang" => 150},
              ["strike", "strike", "piaoxue-zhang", "piaoxue-zhang", "martial-cognize"]
            },
            {
              "风陵师太",
              "emei:jinding",
              "佛光普照",
              "piaoxue-zhang/zhao",
              2200,
              40_000,
              ["force", "max-neili", "piaoxue-zhang"],
              %{"force" => 300, "piaoxue-zhang" => 180},
              ["strike", "strike", "piaoxue-zhang", "piaoxue-zhang", "martial-cognize"]
            }
          ] do
        cfg = inquiry(em(world, name, room), key)

        assert cfg, "#{name} 应能回答「#{key}」"
        assert cfg["kind"] == "sect_master_grant"
        assert cfg["perform_id"] == perform
        assert cfg["skill"] == hd(String.split(perform, "/"))
        assert cfg["family"] == "峨嵋派"
        assert cfg["gate_order"] == "lpc_emei", "#{key} 须走 LPC「shen 在最后」路径"
        assert cfg["min_gongxian"] == gx, "#{key} 贡献门"
        assert cfg["cost_gongxian"] == gx, "#{key} 扣除贡献"
        assert cfg["min_shen"] == shen, "#{key} 侠义门"
        assert cfg["level_order"] == order, "#{key} 等级链顺序"
        assert cfg["min_levels"] == levels, "#{key} 等级链阈值"
        assert cfg["improve_skills"] == improve, "#{key} LPC improve_skill 次数"
        assert is_binary(cfg["maxed"]) and is_binary(cfg["skill_deny"])
        assert is_binary(cfg["gongxian_deny"]) and is_binary(cfg["shen_deny"])
        assert is_binary(cfg["learned"])
      end

      # max-neili 已由 loader 移出 min_levels 到顶层 min_max_neili（5 处含 max-neili 的等级链）
      assert inquiry(em(world, "灭绝师太", "emei:hcahoudian"), "截筋断脉")["min_max_neili"] == 850
      assert inquiry(em(world, "灭绝师太", "emei:hcahoudian"), "凌空指穴")["min_max_neili"] == 800
      assert inquiry(em(world, "灭绝师太", "emei:hcahoudian"), "无形幻影")["min_max_neili"] == 800
      assert inquiry(em(world, "风陵师太", "emei:jinding"), "云海明灯")["min_max_neili"] == 2000
      assert inquiry(em(world, "风陵师太", "emei:jinding"), "佛光普照")["min_max_neili"] == 3500

      # 逐字文案抽样（生成器最易在动态敬称前缀处失真）
      assert inquiry(em(world, "灭绝师太", "emei:hcahoudian"), "灭剑")["family_deny"] ==
               "你是哪里来的？快给我滚开！"

      assert inquiry(em(world, "灭绝师太", "emei:hcahoudian"), "截筋断脉")["gongxian_deny"] ==
               "哼，你在本派中碌碌无为，这一招我暂时还不能传你。"

      assert inquiry(em(world, "风陵师太", "emei:jinding"), "佛光普照")["shen_deny"] ==
               "你行侠仗义的事情还做得不够，我暂时还不能传你此招。"

      # #852 风陵直传弟子门：master_id 门已逐招开启，文案与 LPC 原文一致
      fl = inquiry(em(world, "风陵师太", "emei:jinding"), "云海明灯")
      assert fl["require_master_id"] in [true, "true"]
      assert fl["master_id_deny"] == "只有我的弟子才能学习此招，你还是走吧。"
      assert fl["family_deny"] == "我与阁下素无来往，不知阁下打听这个干嘛？"
    end

    test "状态类问询保留剩余 GAP 标记，34 处 unimplemented 占位清零", %{world: world} do
      emei_names = [
        "贝锦仪",
        "静道师太",
        "方碧琳",
        "静风师太",
        "风陵师太",
        "静和师太",
        "静慧师太",
        "静迦师太",
        "静空师太",
        "李明霞",
        "赵灵珠",
        "灭绝师太",
        "苏梦清",
        "文方小师太",
        "文晖小师太",
        "文清小师太",
        "文音小师太",
        "静闲师太",
        "静心师太",
        "静虚师太",
        "静玄师太",
        "静照师太",
        "静真师太",
        "周芷若"
      ]

      for npc <- world.characters, npc.name in emei_names do
        if is_map(npc.meta.inquiries) do
          refute Enum.any?(npc.meta.inquiries, fn {_k, v} ->
                   is_binary(v) and String.contains?(v, "unimplemented")
                 end),
                 "#{npc.name} 仍有未实现问询占位"
        end
      end

      emei_tonsure_npcs = [
        {"静真师太", "emei:fushouan"},
        {"静虚师太", "emei:hcaguangchang"},
        {"静心师太", "emei:hcazhengdian"},
        {"静照师太", "emei:lingwenge"},
        {"静慧师太", "emei:qfadadian"},
        {"静闲师太", "emei:qingyinge"},
        {"静迦师太", "emei:wanxingan"},
        {"静空师太", "emei:wnadian"},
        {"静玄师太", "emei:woyunan"}
      ]

      for {name, room_id} <- emei_tonsure_npcs do
        npc = em(world, name, room_id)

        for key <- ["出家", "剃度"] do
          cfg = npc.meta.inquiries[key]
          assert cfg["kind"] == "emei_tonsure", "#{name} 的「#{key}」未接线剃度 handler"
          assert cfg["npc_say"] == "阿弥陀佛！善哉！善哉！施主若真心皈依我佛，请跪下(kneel)受戒。"
        end
      end

      assert is_map(em(world, "灭绝师太", "emei:hcahoudian").meta.inquiries["还俗"])
      assert is_map(em(world, "静风师太", "emei:chuwujian").meta.inquiries["伤药"])
      assert is_map(em(world, "李明霞", "emei:huayanding").meta.inquiries["back"])

      # 静态文本问询不能被 GAP 覆盖（正确落位，非缺口）
      assert em(world, "周芷若", "emei:qinggong").meta.inquiries["倚天剑"] ==
               "倚天不出，谁与争锋？唉！"

      assert em(world, "静慧师太", "emei:qfadadian").meta.inquiries["还俗"] ==
               "峨嵋弟子，不能还俗。你找掌门师太吧。"
    end

    test "门控联验：「灭剑」按 LPC 顺序贡献 → 等级链 → shen（lpc_emei）", %{world: world} do
      npc = em(world, "灭绝师太", "emei:hcahoudian")
      cfg = inquiry(npc, "灭剑")

      base =
        disciple(%{
          family: "峨嵋派",
          gongxian: 1000,
          shen: 30_000,
          max_neili: 0,
          skills: %{"force" => 180, "huifeng-jian" => 120}
        })

      assert {:ok, "huifeng-jian/mie", 1000} = SectMaster.inquiry_grant(base, npc_stats(npc), cfg)

      known = %{base | performs: MapSet.new(["huifeng-jian/mie"])}
      assert {:error, text} = SectMaster.inquiry_grant(known, npc_stats(npc), cfg)
      assert text =~ "这招我不是已经教过你了吗？"

      outsider = %{base | family: "武当派"}
      assert {:error, text} = SectMaster.inquiry_grant(outsider, npc_stats(npc), cfg)
      assert text =~ "你是哪里来的？快给我滚开！"

      no_skill = %{base | skills: %{}}
      assert {:error, text} = SectMaster.inquiry_grant(no_skill, npc_stats(npc), cfg)
      assert text =~ "你连回风拂柳剑法都没学"

      low_gx = %{base | gongxian: 999, shen: 0}
      assert {:error, text} = SectMaster.inquiry_grant(low_gx, npc_stats(npc), cfg)
      assert text =~ "哼，你在本派中无所作为"

      low_force = %{base | skills: %{"force" => 179, "huifeng-jian" => 120}, shen: 0}
      assert {:error, text} = SectMaster.inquiry_grant(low_force, npc_stats(npc), cfg)
      assert text =~ "你的内功修行太浅", "等级门必须先于侠义门命中"

      low_shen = %{base | shen: 29_999}
      assert {:error, text} = SectMaster.inquiry_grant(low_shen, npc_stats(npc), cfg)
      assert text =~ "你行侠仗义的事情还做得不够"
    end

    test "收徒门：峨眉女性 gender_first + bonze 师父拒俗家 + 灭绝/静慧额外门", %{
      world: world
    } do
      hui = em(world, "静慧师太", "emei:qfadadian").meta.apprentice
      assert hui.min_shen == 1000
      assert hui.min_skills == %{"mahayana" => 50}
      assert hui.min_shen_deny == "你行侠仗义之事还做的不够。"

      student = %{
        meta: %{
          family: %{name: "峨嵋派", class: "bonze"},
          env: %{gender: "女性"},
          stats: %{shen: 1000, combat_exp: 0, skills: %{"mahayana" => 50}}
        }
      }

      assert :ok = SectMaster.recruit_gate?(nil, student, hui)

      male = put_in(student, [:meta, :env, :gender], "男性")
      assert {:error, reason} = SectMaster.recruit_gate?(nil, male, hui)
      assert reason =~ "我峨嵋派不收男弟子"

      lay = put_in(student, [:meta, :family, :class], "fighter")
      assert {:error, reason} = SectMaster.recruit_gate?(nil, lay, hui)
      assert reason =~ "贫尼不收俗家弟子"

      low_shen = put_in(student, [:meta, :stats, :shen], 999)
      assert {:error, reason} = SectMaster.recruit_gate?(nil, low_shen, hui)
      assert reason =~ "你行侠仗义之事还做的不够"

      low_skill = put_in(student, [:meta, :stats, :skills], %{"mahayana" => 49})
      assert {:error, reason} = SectMaster.recruit_gate?(nil, low_skill, hui)
      assert reason =~ "你大乘涅磐功的修为还不够"

      miejue = em(world, "灭绝师太", "emei:hcahoudian").meta.apprentice
      assert miejue.min_shen == 30_000
      assert miejue.min_exp == 300_000
      assert miejue.min_skills == %{"mahayana" => 100, "emei-xinfa" => 100}
      assert miejue.rename_prefix == "静"
      assert miejue.min_shen_deny == "你行侠仗义之事做的太少！实在是太少！"

      fengling = em(world, "风陵师太", "emei:jinding").meta.apprentice
      assert fengling.min_shen == 30_000
      assert fengling.min_exp == 500_000
      assert fengling.min_skills == %{"mahayana" => 150, "linji-zhuang" => 150}
      assert fengling.rename_prefix == "灭"

      # 非 bonze 师父（贝锦仪）无 class 门
      bei = em(world, "贝锦仪", "emei:duguangtai").meta.apprentice
      assert is_nil(bei.require_class)
    end
  end

  # ---------------------------------------------------------------------------
  # 恒山派（henshan / 衡山派）—— Task #858-#862 本批
  # LPC: kungfu/class/henshan/{henshan.h,liu.c,lu.c,mi.c,mo.c,xiang.c}
  # ---------------------------------------------------------------------------

end
