defmodule Kantele.World.InquirySectMastersTest5_part5 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_5.exs 的第 5 个 describe，避免单文件过大导致容器 OOM。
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
                 "#{name} 不应收徒（apprentice=#{inspect(npc.meta.apprentice)}）"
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
end
