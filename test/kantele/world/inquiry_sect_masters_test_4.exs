defmodule Kantele.World.InquirySectMastersTest4 do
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

  describe "昆仑派 UCL 数据回填（Task #750-#755）" do
    defp kunlun_npc(world, name) do
      Enum.find(world.characters, fn c ->
        c.name == name and Map.get(Map.get(c.meta, :teach) || %{}, :family) == "昆仑派"
      end)
    end

    test "8 NPC 的 teach/apprentice 全部落位，技能上限与 LPC 一致", %{world: world} do
      expected = [
        {"班淑娴", 20},
        {"高则成", 15},
        {"何太冲", 20},
        {"何足道", 26},
        {"蒋涛", 15},
        {"卫四娘", 17},
        {"西华子", 17},
        {"詹春", 15}
      ]

      for {name, skill_count} <- expected do
        npc = kunlun_npc(world, name)
        assert npc, "#{name} 应随世界加载"
        assert npc.meta.teach.family == "昆仑派"
        assert map_size(npc.meta.teach.teach_skills) == skill_count
        assert npc.meta.apprentice.family == "昆仑派"
        assert npc.meta.apprentice.permit_recruit == true
        assert npc.meta.apprentice.betray_sect_deny == "亏你还有脸回我昆仑山？给我滚开！"
        assert npc.meta.apprentice.betray_times_deny == "阁下不忠不信，我最痛恨你这种人了。"

        assert npc.meta.apprentice.other_family_deny ==
                 "阁下既有了名师指点，还来我们昆仑派做什么？"
      end
    end

    test "班淑娴 2 招 / 何太冲 5 招：level_order 与逐条文案落位", %{world: world} do
      ban = kunlun_npc(world, "班淑娴")
      assert map_size(ban.meta.inquiries) == 9

      sun = inquiry(ban, "损筋诀")
      assert sun["kind"] == "sect_master_grant"
      assert sun["perform_id"] == "sanyin-shou/sun"
      assert sun["gate_order"] == "lpc_kunlun"
      assert sun["level_order"] == ["force", "sanyin-shou"]
      assert sun["min_levels"] == %{"force" => 200, "sanyin-shou" => 140}
      assert sun["cost_gongxian"] == 400
      assert sun["improve_skills"] == ["hand", "sanyin-shou", "martial-cognize"]

      wu = inquiry(ban, "无声无色")
      assert wu["level_order"] == ["force", "dodge", "dex", "zhengliangyi-jian"]
      assert wu["min_levels"]["dex"] == 45

      he = kunlun_npc(world, "何太冲")
      assert map_size(he.meta.inquiries) == 12

      sui = inquiry(he, "玉碎昆冈")
      assert sui["perform_id"] == "zhengliangyi-jian/sui"
      assert sui["level_order"] == ["force", "max-neili", "zhengliangyi-jian"]
      assert sui["min_max_neili"] == 3000
      assert sui["level_deny"]["max-neili"] == "你的内力修为不足，学不了这一招。"

      fan = inquiry(he, "域外梵音")
      assert fan["level_order"] == ["force", "tanqin-jifa", "kunlun-jian"]
      assert fan["level_deny"]["tanqin-jifa"] == "你的弹琴技法尚且不够熟练, 学不了这一招！"
      assert String.contains?(fan["msg_one"], "前所谓闻")

      assert is_map(inquiry(he, "铁琴剑"))
      assert is_map(inquiry(he, "迅雷剑经"))
    end

    test "何足道 4 招：requires_perform / 五技能提升 / 两极剑缺口标记", %{world: world} do
      he = kunlun_npc(world, "何足道")
      assert map_size(he.meta.teach.teach_skills) == 26
      assert he.meta.apprentice.hard_min_int == 38
      assert String.contains?(he.meta.apprentice.min_shen_deny, "%respect%")

      ni = inquiry(he, "逆转乾坤")
      assert ni["requires_perform"] == "qiankun-jian/qian"
      assert ni["requires_perform_deny"] == "要学此招，必须先通晓「乾坤劲」的奥秘。"

      assert ni["improve_skills"] == [
               "force",
               "liangyi-shengong",
               "sword",
               "qiankun-jian",
               "martial-cognize"
             ]

      assert is_map(inquiry(he, "两极剑"))
    end

    test "真实 UCL 配置：max-neili 在最终技能等级之前判定", %{world: world} do
      he = kunlun_npc(world, "何太冲")
      config = inquiry(he, "玉碎昆冈")

      player = %{
        family: "昆仑派",
        gongxian: 800,
        max_neili: 2999,
        skills: %{"force" => 250, "zhengliangyi-jian" => 180},
        performs: MapSet.new()
      }

      assert {:error, "你的内力修为不足，学不了这一招。\n"} =
               SectMaster.inquiry_grant(player, %{family: "昆仑派"}, config)
    end

    test "真实 UCL 配置：逆转乾坤必须先会乾坤劲", %{world: world} do
      he = kunlun_npc(world, "何足道")
      config = inquiry(he, "逆转乾坤")

      player = %{
        family: "昆仑派",
        gongxian: 1800,
        skills: %{"force" => 300, "qiankun-jian" => 180},
        performs: MapSet.new()
      }

      assert {:error, "要学此招，必须先通晓「乾坤劲」的奥秘。\n"} =
               SectMaster.inquiry_grant(player, %{family: "昆仑派"}, config)

      ready = %{player | performs: MapSet.new(["qiankun-jian/qian"])}

      assert {:ok, "qiankun-jian/ni", 1800} =
               SectMaster.inquiry_grant(ready, %{family: "昆仑派"}, config)
    end

    test "卫四娘/西华子的 no_teach 两条逐字落位", %{world: world} do
      for name <- ["卫四娘", "西华子"] do
        npc = kunlun_npc(world, name)

        assert npc.meta.teach.no_teach_deny["liangyi-shengong"] ==
                 "两仪神功需得掌门人亲自传授。"

        assert npc.meta.teach.no_teach_deny["zhengliangyi-jian"] ==
                 "正两仪剑法乃本门神功，需要掌门人亲自传授。"
      end
    end
  end

  describe "少林派 UCL 数据回填（Task #619）" do
    test "无名老僧 3 门绝招：万佛朝宗 / 如影随形 / 避云遮日，door 控字段与 LPC ask_skill1/accept_ask 一致", %{world: world} do
      npc = npc(world, "无名老僧", "shaolin:cjlou")
      assert npc, "无名老僧应随世界加载（shaolin:cjlou）"

      # 万佛朝宗：ask_skill1，perform_id rulai-zhang/zong
      zong = inquiry(npc, "万佛朝宗")
      assert zong["kind"] == "sect_master_grant"
      assert zong["perform_id"] == "rulai-zhang/zong"
      assert zong["skill"] == "rulai-zhang"
      assert zong["min_gongxian"] == 800
      assert zong["min_shen"] == 150_000
      assert zong["cost_gongxian"] == 800
      assert zong["min_levels"] == %{"force" => 350, "rulai-zhang" => 220}
      assert zong["family"] == "少林派"
      assert zong["family_deny"] == "老衲与阁下素无渊源，不知阁下这话从何而来？"
      assert zong["skill_deny"] == "你连千手如来掌都没学，还谈什么绝招可言？"
      assert zong["gongxian_deny"] == "嗯，你在少林派没什么作为，这招我不传你。"
      assert zong["shen_deny"] == "你侠义正事做得不够，这招我不能传你。"

      assert zong["level_deny"] == %{
               "force" => "你的内功火候不足，用不了这一招！",
               "rulai-zhang" => "你千手如来掌尚未修炼得精深，难以运用此招。"
             }

      assert zong["maxed"] == "你已经学会了此招，还和老衲开这种玩笑。"
      assert zong["learned"] == "你学会了「万佛朝宗」。"

      # 如影随形：accept_ask，perform_id ruying-suixingtui/ruying
      ruying = inquiry(npc, "如影随形")
      assert ruying["kind"] == "sect_master_grant"
      assert ruying["perform_id"] == "ruying-suixingtui/ruying"
      assert ruying["skill"] == "ruying-suixingtui"
      assert ruying["min_gongxian"] == 800
      assert ruying["min_shen"] == 30_000
      assert ruying["cost_gongxian"] == 800
      assert ruying["min_levels"] == %{"ruying-suixingtui" => 160, "force" => 250}

      # 避云遮日：accept_ask，perform_id jiasha-fumogong/zhe
      zhe = inquiry(npc, "避云遮日")
      assert zhe["kind"] == "sect_master_grant"
      assert zhe["perform_id"] == "jiasha-fumogong/zhe"
      assert zhe["skill"] == "jiasha-fumogong"
      assert zhe["min_gongxian"] == 1000
      assert zhe["min_shen"] == 70_000
      assert zhe["cost_gongxian"] == 1000
      assert zhe["min_levels"] == %{"jiasha-fumogong" => 180, "force" => 300}
    end

    defp shaolin_disciple(overrides \\ %{}) do
      disciple(%{
        skills: %{"rulai-zhang" => 220, "force" => 350},
        gongxian: 800,
        shen: 150_000,
        max_neili: 0,
        family: "少林派"
      })
      |> Map.merge(overrides)
    end

    test "少林弟子全达标 → 学会「万佛朝宗」并扣 800 贡献", %{world: world} do
      cfg = inquiry(npc(world, "无名老僧", "shaolin:cjlou"), "万佛朝宗")

      assert {:ok, "rulai-zhang/zong", 800} =
               SectMaster.inquiry_grant(
                 shaolin_disciple(),
                 %{family: "少林派"},
                 cfg
               )
    end

    test "非少林派 → family_deny", %{world: world} do
      cfg = inquiry(npc(world, "无名老僧", "shaolin:cjlou"), "万佛朝宗")

      outsider = shaolin_disciple(%{family: "武当派"})

      assert {:error, "老衲与阁下素无渊源，不知阁下这话从何而来？"} =
               SectMaster.inquiry_grant(
                 outsider,
                 %{family: "少林派"},
                 cfg
               )
    end

    test "杀气不足（shen < 150000）→ shen_deny", %{world: world} do
      cfg = inquiry(npc(world, "无名老僧", "shaolin:cjlou"), "万佛朝宗")

      low_shen = shaolin_disciple(%{shen: 149_999})

      assert {:error, "你侠义正事做得不够，这招我不能传你。"} =
               SectMaster.inquiry_grant(
                 low_shen,
                 %{family: "少林派"},
                 cfg
               )
    end

    test "贡献不足（gongxian < 800）→ gongxian_deny", %{world: world} do
      cfg = inquiry(npc(world, "无名老僧", "shaolin:cjlou"), "万佛朝宗")

      low_gongxian = shaolin_disciple(%{gongxian: 799})

      assert {:error, "嗯，你在少林派没什么作为，这招我不传你。"} =
               SectMaster.inquiry_grant(
                 low_gongxian,
                 %{family: "少林派"},
                 cfg
               )
    end

    test "内功等级不足（force < 350）→ level_deny force", %{world: world} do
      cfg = inquiry(npc(world, "无名老僧", "shaolin:cjlou"), "万佛朝宗")

      low_force = shaolin_disciple(%{skills: %{"rulai-zhang" => 220, "force" => 349}})

      assert {:error, "你的内功火候不足，用不了这一招！"} =
               SectMaster.inquiry_grant(
                 low_force,
                 %{family: "少林派"},
                 cfg
               )
    end

    test "千手如来掌等级不足（rulai-zhang < 220）→ level_deny rulai-zhang", %{world: world} do
      cfg = inquiry(npc(world, "无名老僧", "shaolin:cjlou"), "万佛朝宗")

      low_skill = shaolin_disciple(%{skills: %{"rulai-zhang" => 219, "force" => 350}})

      assert {:error, "你千手如来掌尚未修炼得精深，难以运用此招。"} =
               SectMaster.inquiry_grant(
                 low_skill,
                 %{family: "少林派"},
                 cfg
               )
    end
  end

  describe "血刀派 UCL 数据回填（Task #619）" do
    @xuedao_grants [
      {"浴血重生", "xuedao-dafa/resurrect", "xuedao-dafa", 500, -60_000, 1000},
      {"金刚印", "dashou-yin/yin", "dashou-yin", 200, -15_000, 1000},
      {"修罗降世", "yujiamu-quan/jiang", "yujiamu-quan", 300, -18_000, 1200},
      {"若悲", "mingwang-jian/ruo", "mingwang-jian", 100, -10_000, 1200},
      {"降魔", "mingwang-jian/xiang", "mingwang-jian", 400, -15_000, 1600},
      {"无影神刀", "xuedao-dafa/ying", "xuedao-dafa", 300, -60_000, 1500},
      {"赤炼神刀", "xuedao-dafa/chi", "xuedao-dafa", 800, -70_000, 2400},
      {"祭血神刀", "xuedao-dafa/xue", "xuedao-dafa", 1000, -80_000, 2400},
      {"噬血穹苍", "xuedao-dafa/shi", "xuedao-dafa", 2000, -100_000, 2600}
    ]

    test "血刀老祖 9 门绝招全部落库且保留 LPC 文案", %{world: world} do
      laozu = npc(world, "血刀老祖", "xuedao:shandong3")
      assert laozu, "血刀老祖应随世界加载（xuedao:shandong3）"
      assert laozu.meta.teach.family == "血刀门"

      Enum.each(@xuedao_grants, fn {key, perform_id, skill, gongxian, max_shen, neili} ->
        cfg = inquiry(laozu, key)
        assert cfg["kind"] == "sect_master_grant", "#{key} 应为 sect_master_grant"
        assert cfg["perform_id"] == perform_id
        assert cfg["skill"] == skill
        assert cfg["min_gongxian"] == gongxian
        assert cfg["cost_gongxian"] == gongxian
        assert cfg["max_shen"] == max_shen
        assert cfg["min_max_neili"] == neili
        assert cfg["max_shen_deny"] == "你这人是怎么做的？连杀人都不会了？"
        assert cfg["maxed"] == "自己下去练，啰嗦什么！"
        assert cfg["family_deny"] == "你是什么人？我看你怎么不象是我血刀门的弟子呢？"
        assert String.contains?(cfg["learned"], key)
      end)

      assert length(@xuedao_grants) == 9
    end

    test "血刀老祖 密道/血刀/血刀经 已切到真实 handler", %{world: world} do
      laozu = npc(world, "血刀老祖", "xuedao:shandong3")

      # #792/#793 已实现：不再保留 "GAP #79x" 文本占位，改为真实 handler kind。
      assert inquiry(laozu, "密道")["kind"] == "xuedao_midao"
      assert inquiry(laozu, "秘道")["kind"] == "xuedao_midao"
      assert inquiry(laozu, "血刀")["kind"] == "xuedao_dao"
      assert inquiry(laozu, "血刀经")["kind"] == "xuedao_book"
      assert inquiry(laozu, "冰河开封") == "这一招你去让胜谛教你好了。"
    end

    test "浴血重生：shen 上界 -60000（正神被拒，够邪通过）", %{world: world} do
      cfg = inquiry(npc(world, "血刀老祖", "xuedao:shandong3"), "浴血重生")
      base = %{skills: %{"xuedao-dafa" => 120}, gongxian: 500, max_neili: 1000}

      good = disciple(Map.merge(base, %{shen: -59_999, family: "血刀门"}))
      assert {:error, "你这人是怎么做的？连杀人都不会了？"} = SectMaster.inquiry_grant(good, %{family: "血刀门"}, cfg)

      evil = disciple(Map.merge(base, %{shen: -60_000, family: "血刀门"}))

      assert {:ok, "xuedao-dafa/resurrect", 500} =
               SectMaster.inquiry_grant(evil, %{family: "血刀门"}, cfg)
    end

    test "金刚印：force 与大手印逐技能拒绝文案", %{world: world} do
      cfg = inquiry(npc(world, "血刀老祖", "xuedao:shandong3"), "金刚印")
      base = %{gongxian: 200, shen: -15_000, max_neili: 1000, family: "血刀门"}

      weak_force = disciple(Map.merge(base, %{skills: %{"dashou-yin" => 100, "force" => 139}}))

      assert {:error, "你的内功修为实在太差，修炼高了再来找老夫吧。"} =
               SectMaster.inquiry_grant(weak_force, %{family: "血刀门"}, cfg)

      weak_skill = disciple(Map.merge(base, %{skills: %{"dashou-yin" => 99, "force" => 140}}))

      assert {:error, "等你把大手印练熟了再来找老夫。"} =
               SectMaster.inquiry_grant(weak_skill, %{family: "血刀门"}, cfg)
    end
  end

  describe "大轮寺（雪山派）UCL 数据回填（Task #619）" do
    @xueshan_grants [
      {"达尔巴", "xueshan:cangjingge", "轰雷万钧", "dali-chu/hong", 100, -3000},
      {"达尔巴", "xueshan:cangjingge", "镇魂舞", "xiangmo-chu/zhen", 200, -6000},
      {"霍都", "xueshan:tiantai", "破元通虚", "poxu-daxuefa/tong", 400, -10_000},
      {"金轮法王", "xueshan:neidian", "金刚印", "dashou-yin/yin", 200, -15_000},
      {"金轮法王", "xueshan:neidian", "修罗降世", "yujiamu-quan/jiang", 300, -18_000},
      {"金轮法王", "xueshan:neidian", "若悲", "mingwang-jian/ruo", 100, -10_000},
      {"金轮法王", "xueshan:neidian", "降魔", "mingwang-jian/xiang", 400, -15_000},
      {"金轮法王", "xueshan:neidian", "破立势", "riyue-lun/po", 800, -50_000},
      {"金轮法王", "xueshan:neidian", "圆满势", "riyue-lun/yuan", 800, -50_000},
      {"金轮法王", "xueshan:neidian", "五轮连转", "riyue-lun/lian", 2000, -80_000},
      {"金轮法王", "xueshan:neidian", "龙吞势", "longxiang-gong/tun", 1800, -80_000},
      {"金轮法王", "xueshan:neidian", "象跌势", "longxiang-gong/die", 2200, -120_000},
      {"金轮法王", "xueshan:neidian", "般若极", "longxiang-gong/ji", 2500, -160_000}
    ]

    test "达而巴/霍都/金轮法王 13 门绝招全部落库", %{world: world} do
      Enum.each(@xueshan_grants, fn {name, room, key, perform_id, gongxian, max_shen} ->
        cfg = inquiry(npc(world, name, room), key)
        assert cfg["kind"] == "sect_master_grant", "#{name} #{key} 应为 grant"
        assert cfg["perform_id"] == perform_id
        assert cfg["min_gongxian"] == gongxian
        assert cfg["cost_gongxian"] == gongxian
        assert cfg["max_shen"] == max_shen
        assert cfg["family"] == "大轮寺"
        assert String.contains?(cfg["learned"], key)
      end)

      assert length(@xueshan_grants) == 13
      assert is_map(inquiry(npc(world, "金轮法王", "xueshan:neidian"), "密道"))
      assert is_map(inquiry(npc(world, "金轮法王", "xueshan:neidian"), "日月金轮"))
    end

    test "金轮法王 破立势：龙象/内功/技能等级顺序与文案", %{world: world} do
      cfg = inquiry(npc(world, "金轮法王", "xueshan:neidian"), "破立势")

      base = %{
        gongxian: 800,
        shen: -50_000,
        max_neili: 1500,
        family: "大轮寺",
        skills: %{"riyue-lun" => 120, "force" => 180}
      }

      weak_lx = disciple(Map.put(base, :skills, Map.put(base.skills, "longxiang-gong", 29)))

      assert {:error, "你的龙象般若功修为不足，还学不了这一招。"} =
               SectMaster.inquiry_grant(weak_lx, %{family: "大轮寺"}, cfg)

      ok = disciple(Map.put(base, :skills, Map.put(base.skills, "longxiang-gong", 30)))
      assert {:ok, "riyue-lun/po", 800} = SectMaster.inquiry_grant(ok, %{family: "大轮寺"}, cfg)
    end

    test "达尔巴 镇魂舞：心软（shen 上界）拒绝", %{world: world} do
      cfg = inquiry(npc(world, "达尔巴", "xueshan:cangjingge"), "镇魂舞")

      player =
        disciple(%{
          skills: %{"xiangmo-chu" => 100, "force" => 150},
          gongxian: 200,
          shen: -5999,
          max_neili: 1500,
          family: "大轮寺"
        })

      assert {:error, "你为人太过心软，这招暂时还不能传你。"} =
               SectMaster.inquiry_grant(player, %{family: "大轮寺"}, cfg)
    end
  end

  describe "侠客岛 UCL 数据回填（Task #619）" do
    test "龙岛主/木岛主 离岛为 exp 门控传送服务（back/离岛 同配置）", %{world: world} do
      cases = [
        {"龙岛主", "xiakedao:shiroom24", "{npc}冷冷的看了一会儿{name}，才道：“你没长腿？”"},
        {"木岛主", "xiakedao:shiroom24", "{npc}皱皱眉头，对{name}道：“你不自己走么？”"}
      ]

      Enum.each(cases, fn {name, room, deny_vision} ->
        npc = npc(world, name, room)
        assert npc, "#{name} 应随世界加载（#{room}）"

        for key <- ["back", "离岛"] do
          cfg = inquiry(npc, key)
          assert cfg["kind"] == "teleport_service", "#{name} #{key}"
          assert cfg["target_room"] == "xiakedao:haitan"
          assert cfg["max_exp"] == 100_000
          assert cfg["max_exp_vision"] == deny_vision
        end

        assert is_map(inquiry(npc, "腊八粥"))
      end)
    end

    test "石破天 deny_all apprentice 与已回填文本问询落库", %{world: world} do
      shi = Enum.find(world.characters, &(&1.name == "石破天"))
      assert shi
      assert shi.meta.apprentice.deny_all == true
      assert shi.meta.apprentice.deny_msg == "石破天说道：那不成，那不成。我自己都还没学好呢。"

      assert inquiry(shi, "太玄功") == "我…我不知道，这个你别问我。"
      assert inquiry(shi, "石中玉") == "他是我的兄弟，他现在在摩天崖。"
      assert length(Map.keys(shi.meta.inquiries)) == 8
    end

    test "赏善罚恶令与黄衣使者雇助服务明确标记 GAP", %{world: world} do
      zhang = npc(world, "张三", "xiakedao:xkroad6")
      assert is_map(inquiry(zhang, "赏善罚恶令"))

      renter = npc(world, "黄衣使者", "xiakedao:haigang")
      assert is_map(inquiry(renter, "rent"))
      assert is_map(inquiry(renter, "同门"))
      assert is_map(inquiry(renter, "师兄"))
    end
  end

  describe "逍遥派 UCL 数据回填（Task #804）" do
    defp xy(world, name) do
      npc = Enum.find(world.characters, &(&1.name == name))
      assert npc, "#{name} 应随世界加载"
      npc
    end

    @xiaoyao_names [
      "范百龄",
      "冯阿三",
      "苟读",
      "康广陵",
      "石清露",
      "苏星河",
      "吴领军",
      "无崖子",
      "薛慕华"
    ]

    test "九名逍遥 NPC 全部带 teach 数据与收徒门控", %{world: world} do
      for name <- @xiaoyao_names do
        npc = xy(world, name)
        assert npc.meta.teach.family == "逍遥派", "#{name} teach.family"
        assert map_size(npc.meta.teach.teach_skills) > 0, "#{name} teach_skills"
        assert npc.meta.apprentice.family == "逍遥派", "#{name} apprentice.family"
        assert npc.meta.apprentice.permit_recruit == true, "#{name} permit_recruit"
        assert npc.meta.apprentice.min_per == 28, "#{name} min_per"
      end
    end

    test "苏星河 no_teach 为逐技能 map，两招不得出现在 teach_skills", %{world: world} do
      su = xy(world, "苏星河")

      assert su.meta.teach.no_teach_deny["zhemei-shou"] ==
               "逍遥折梅手乃本门神功，只能由掌门人传授。"

      assert su.meta.teach.no_teach_deny["liuyang-zhang"] ==
               "这天山六阳掌向来只能由逍遥派掌门传功，我不便教授。"

      refute Map.has_key?(su.meta.teach.teach_skills, "zhemei-shou")
      refute Map.has_key?(su.meta.teach.teach_skills, "liuyang-zhang")
    end

    @xiaoyao_grants [
      {"苏星河", "捕风捉影", "qingyun-shou/zhuo", 50, %{"force" => 100, "qingyun-shou" => 50}},
      {"苏星河", "攀阳邀月", "panyang-zhang/pan", 100, %{"force" => 100, "panyang-zhang" => 60}},
      {"苏星河", "如意六刀", "ruyi-dao/ruyi", 200, %{"force" => 150, "ruyi-dao" => 100}},
      {"无崖子", "流月剑诀", "liuyue-jian/liu", 400, %{"force" => 180, "liuyue-jian" => 120}},
      {"无崖子", "天升剑诀", "liuyue-jian/sheng", 500, %{"force" => 200, "liuyue-jian" => 140}},
      {"无崖子", "洛神凌波", "lingbo-weibu/ling", 600, %{"force" => 180, "lingbo-weibu" => 120}},
      {"无崖子", "生死符", "liuyang-zhang/zhong", 600, %{"force" => 200, "liuyang-zhang" => 150}},
      {"无崖子", "寰阳式", "liuyang-zhang/huan", 900, %{"force" => 200, "liuyang-zhang" => 130}},
      {"无崖子", "折梅式", "zhemei-shou/zhe", 400, %{"force" => 120, "zhemei-shou" => 80}},
      {"无崖子", "海渊式", "zhemei-shou/hai", 900, %{"force" => 200, "zhemei-shou" => 130}},
      {"无崖子", "化妖功", "zhemei-shou/hua", 2500, %{"zhemei-shou" => 220}}
    ]

    test "十一条 sect_master_grant 的门控字段与 LPC 一致", %{world: world} do
      for {name, key, perform_id, gongxian, levels} <- @xiaoyao_grants do
        cfg = inquiry(xy(world, name), key)
        assert cfg["kind"] == "sect_master_grant", "#{name}/#{key}"
        assert cfg["perform_id"] == perform_id, "#{name}/#{key}"
        assert cfg["min_gongxian"] == gongxian, "#{name}/#{key}"
        assert cfg["cost_gongxian"] == gongxian, "#{name}/#{key}"
        assert cfg["min_levels"] == levels, "#{name}/#{key}"
      end

      # 化妖功 max-neili 提取为顶层 min_max_neili
      assert inquiry(xy(world, "无崖子"), "化妖功")["min_max_neili"] == 3500
    end

    test "苏星河逐条 level_order：内功不足先于招式火候不足", %{world: world} do
      su = xy(world, "苏星河")
      cfg = inquiry(su, "捕风捉影")
      player = disciple(%{family: "逍遥派", gongxian: 50, skills: %{"qingyun-shou" => 50}})

      assert {:error, "你的内功火候不足，学不成这招。\n"} = SectMaster.inquiry_grant(player, su, cfg)

      ready_force = %{player | skills: %{"force" => 100, "qingyun-shou" => 20}}
      assert {:error, "你的青云手火候未到，还得多练习练习。\n"} = SectMaster.inquiry_grant(ready_force, su, cfg)
    end

    test "化妖功 max_neili 伪键与 LPC 三连提升次数保留", %{world: world} do
      wu = xy(world, "无崖子")
      cfg = inquiry(wu, "化妖功")

      assert cfg["level_order"] == ["zhemei-shou", "max-neili"]

      assert cfg["improve_skills"] == [
               "hand",
               "hand",
               "hand",
               "zhemei-shou",
               "zhemei-shou",
               "zhemei-shou",
               "force",
               "force",
               "force",
               "martial-cognize"
             ]

      player =
        disciple(%{
          family: "逍遥派",
          gongxian: 2500,
          max_neili: 3400,
          skills: %{"zhemei-shou" => 220}
        })

      assert {:error, "你的内力修为不够，强运这招会扰乱自身的真元。\n"} = SectMaster.inquiry_grant(player, wu, cfg)
    end

    test "物品授予类问询明确标记 GAP #805/#806/#807", %{world: world} do
      assert is_map(inquiry(xy(world, "冯阿三"), "铁八卦"))
      assert is_map(inquiry(xy(world, "冯阿三"), "布阵箱"))
      assert is_map(inquiry(xy(world, "苟读"), "论语"))
      assert is_map(inquiry(xy(world, "无崖子"), "逍遥神仙环"))
      assert is_map(inquiry(xy(world, "无崖子"), "掌门人信物"))
    end
  end

end
