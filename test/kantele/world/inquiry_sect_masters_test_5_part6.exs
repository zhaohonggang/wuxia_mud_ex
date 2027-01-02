defmodule Kantele.World.InquirySectMastersTest5_part6 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_5.exs 的第 6 个 describe，避免单文件过大导致容器 OOM。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Stats
  alias Kantele.Character.Combat
  alias Kantele.SectMaster
  alias Kantele.World.InquiryHandlers.BornFamilyReply
  alias Kantele.World.Loader
  alias Kantele.World.Zone
  alias Kantele.World.NpcInit

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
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
