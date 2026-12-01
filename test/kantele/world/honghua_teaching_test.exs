defmodule Kantele.World.HonghuaTeachingTest do
  @moduledoc """
  #1009-#1012 红花会教学门控定向测试。

  数据来源：LPC `kungfu/class/honghua/{honghua.h,chang1.c,chang2.c,chen.c,jiang.c,lu.c,
  luo.c,shi.c,wen.c,wuchen.c,yang.c,yu.c,zhao.c}` 与 `d/hangzhou/honghua/wuchen.c`。重点锁定：

    1. 9 位 clone_lib 师父 + kaifeng 无尘道长的 `honghua.h` 三条逐字 permit 文案；
    2. 陈家洛 `lpc_honghua_chen` 与余鱼同 `lpc_honghua_yu` 的独立收徒门序；
    3. 16 条 `lpc_honghua` 绝招的已会→同门→技能存在→贡献→侠义→前置→等级链；
    4. 剑盾珠索/芙蓉金针/白龙剑/回龙璧四件物品的师父白名单、双门派与门序配置；
    5. 11 位 clone_lib NPC + 无尘道长的战斗闲聊载荷。

  已知偏差（GAP #1013-#1020，非本测试覆盖项）：物品 owner/is_bad 状态机、陆菲青
  recognize_apprentice、陈家洛 try_to_learn_quan、guarder/coagent 互救、message_vision
  表情与颜色、NPC 通用属性、文泰来 unconcious 死亡覆写、improve_skill 潜力重复调用。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Stats
  alias Kantele.SectMaster
  alias Kantele.World.Loader

  setup_all do
    %{world: Loader.load()}
  end

  defp npc(world, alias_key) do
    Enum.find(world.characters, fn c ->
      Enum.any?(c.meta.aliases || [], &(&1 == alias_key))
    end)
  end

  test "四件物品 owner/is_bad 配置（GAP #1013）", %{world: world} do
    jiansuo = npc(world, "honghua_chen").meta.inquiries["剑盾珠索"]
    assert jiansuo["owner_check"] in [true, "true"]
    assert jiansuo["bad_family_deny"] =~ "行为如此不耻"

    jinzhen = npc(world, "honghua_lu").meta.inquiries["芙蓉金针"]
    assert jinzhen["bad_deny"] =~ "邪魔外道"

    bailong = npc(world, "honghua_lu").meta.inquiries["白龙剑"]
    assert bailong["owner_check"] in [true, "true"]
    assert (bailong["bad_family_denies"]["武当派"] || bailong["bad_family_denies"][:武当派]) =~ "身在武当"

    assert (bailong["owner_family_denies"]["武当派"] || bailong["owner_family_denies"][:武当派]) =~
             "武当门人"

    huilong = npc(world, "honghua_zhao").meta.inquiries["回龙璧"]
    assert huilong["already"] =~ "不正是你拿着"
    assert huilong["exhausted"] =~ "并不在我手中"
  end

  test "文泰来 unconcious 覆写为 die（GAP #1019）", %{world: world} do
    assert npc(world, "honghua_wen").meta.unconcious == "die"
  end

  defp wuchen(world) do
    Enum.find(world.characters, fn c ->
      c.meta.zone_id == "kaifeng" and c.name == "无尘道长"
    end)
  end

  defp inquiry(ob, key), do: ob.meta.inquiries[key]

  # 收徒考察者：缺省满足红花会各师父硬门（高侠义/高经验/心法与剑法充足）。
  defp recruit_student(overrides \\ %{}) do
    overrides = Map.new(overrides)

    stats =
      Map.merge(
        %{
          shen: 100_000,
          combat_exp: 500_000,
          skills: %{"honghua-xinfa" => 200, "sword" => 200}
        },
        Map.get(overrides, :stats, %{})
      )

    %{
      meta: %{
        family: Map.get(overrides, :family, %{name: "红花会", master_name: nil}),
        env: Map.merge(%{gender: "男性"}, Map.get(overrides, :env, %{})),
        stats: stats,
        vitals: Map.get(overrides, :vitals, %{max_neili: 6000})
      }
    }
  end

  # 授艺玩家：`Stats` 缺 :max_neili 字段，显式 Map.put（与既有 teaching 测试一致）。
  defp grant_player(overrides) do
    %Stats{skills: %{}, gongxian: 0, shen: 0, performs: MapSet.new()}
    |> Map.put(:family, "红花会")
    |> Map.put(:max_neili, 6000)
    |> Map.put(:dex, 40)
    |> Map.merge(Map.new(overrides))
  end

  defp apprentice_expectations do
    %{
      "honghua_chang1" => {5000, 0, %{"honghua-xinfa" => 50}, "以后你就跟着老子吧。"},
      "honghua_chang2" => {5000, 0, %{"honghua-xinfa" => 50}, "以后你就跟着老子吧。"},
      "honghua_chen" =>
        {65_000, 400_000, %{"honghua-xinfa" => 100},
         "不错，不错。念在你如此有心，又乃我侠义中人，今日我便收下你。希望阁下日后多行善事，为我红花会发扬壮大。"},
      "honghua_jiang" => {-1000, 0, %{}, "嗯。那我就收下你吧。"},
      "honghua_luo" => {-1000, 0, %{}, "既然这样，我就收下你好了。"},
      "honghua_wen" => {10_000, 150_000, %{"honghua-xinfa" => 60}, "不错，不错，你以后就跟着我吧。"},
      "honghua_yang" => {-1000, 0, %{}, "嗯。那你以后跟着我好了。"},
      "honghua_yu" => {0, 0, %{}, nil},
      "honghua_zhao" => {15_000, 200_000, %{"honghua-xinfa" => 80}, "念在你如此有心，我便收下你好了。"}
    }
  end

  defp grant_expectations do
    [
      {"honghua_chang1", "催魂掌", "heisha-zhang/cui"},
      {"honghua_chen", "缚字诀", "jiandun-zhusuo/fu"},
      {"honghua_chen", "千头万绪", "jiandun-zhusuo/qian"},
      {"honghua_chen", "化蝶", "zhuangzi-wu/hua"},
      {"honghua_chen", "百花错乱", "baihua-cuoquan/luan"},
      {"honghua_chen", "百花错易", "baihua-cuoquan/yi"},
      {"honghua_chen", "战神轰天诀", "baihua-cuoquan/hong"},
      {"honghua_lu", "玄功无极劲", "xuangong-quan/xuan"},
      {"honghua_lu", "三环套月", "rouyun-jian/tao"},
      {"honghua_lu", "金针现影", "furong-jinzhen/xian"},
      {"honghua_luo", "刀影重重", "hanwang-qingdao/ying"},
      {"honghua_wen", "雷霆万钧", "benlei-zhang/lei"},
      {"honghua_zhao", "掌藏龙", "huilong-bifa/cang"},
      {"kaifeng:wuchen", "夺命连环", "lianhuan-mizongtui/lian"},
      {"kaifeng:wuchen", "追魂夺命", "zhuihun-jian/zhui"},
      {"kaifeng:wuchen", "诛天刹神", "zhuihun-jian/zhu"}
    ]
  end

  defp ob(world, "kaifeng:wuchen"), do: wuchen(world)
  defp ob(world, alias_key), do: npc(world, alias_key)

  # ---------- 1. 收徒配置 ----------

  describe "apprentice 逐字文案与硬门配置" do
    test "9 位 clone_lib permit 师父 + 无尘道长：honghua.h 三句逐字覆写", %{world: world} do
      keys = Map.keys(apprentice_expectations()) ++ ["kaifeng:wuchen"]

      for key <- keys do
        app = ob(world, key).meta.apprentice

        assert app.family == "红花会"
        assert app.permit_recruit == true
        assert app.deny_all == false
        assert app.betray_sect_deny == "我们红花会四大戒条你还记得吗？亏你还有脸回来！"
        assert app.betray_times_deny == "哼，阁下不忠不信，我们红花会可不会收留。"
        assert app.other_family_deny == "阁下既有了师承，还来我们红花会做什么？"
      end
    end

    test "9 位师父的 shen/exp/skills/accept 逐项对齐 LPC", %{world: world} do
      for {key, {shen, exp, skills, accept}} <- apprentice_expectations() do
        app = npc(world, key).meta.apprentice

        assert app.min_shen == shen, "#{key} min_shen"
        assert app.min_exp == exp, "#{key} min_exp"
        assert app.min_skills == skills, "#{key} min_skills"
        assert app.accept_msg == accept, "#{key} accept_msg"
      end
    end

    test "无尘道长：shen20000 → exp350000 → 红花心法80 → 剑法80 有序门", %{world: world} do
      app = wuchen(world).meta.apprentice

      assert app.min_shen == 20_000
      assert app.min_shen_deny == "你非我侠义中人，我不能收你。"
      assert app.min_exp == 350_000
      assert app.min_exp_deny == "你的江湖经验太浅，就算收了你，恐怕也难有作为。"
      assert app.min_skills == %{"honghua-xinfa" => 80, "sword" => 80}
      assert app.recruit_skill_order == ["honghua-xinfa", "sword"]
      assert app.accept_msg == "既然如此，那你以后就跟着我好了。"
    end

    test "陈家洛/余鱼同独立门序 + 陆菲青/石双英 deny_all 配置", %{world: world} do
      assert npc(world, "honghua_chen").meta.apprentice.gate_order == "lpc_honghua_chen"
      assert npc(world, "honghua_yu").meta.apprentice.gate_order == "lpc_honghua_yu"
      assert npc(world, "honghua_yu").meta.apprentice.deny_msg == "我不收徒，你找其余几位当家的好了。"

      for key <- ["honghua_lu", "honghua_shi"] do
        app = npc(world, key).meta.apprentice
        assert app.deny_all == true
        assert app.permit_recruit == false
        assert is_binary(app.deny_msg) and byte_size(app.deny_msg) > 0
      end

      assert npc(world, "honghua_lu").meta.apprentice.deny_msg ==
               "我不收徒，若要拜师你直接去武当山好了。"

      assert npc(world, "honghua_shi").meta.apprentice.deny_msg ==
               "你不收徒，你找其余当家的吧。"
    end
  end

  # ---------- 2. 收徒门运行 ----------

  describe "recruit_gate?/3 运行门序" do
    test "honghua.h 三问：离派 → 判师 → 他派，逐字拒绝", %{world: world} do
      app = npc(world, "honghua_chang1").meta.apprentice

      assert :ok = SectMaster.recruit_gate?(nil, recruit_student(), app)

      leave = recruit_student(env: %{"detach" => %{"红花会" => true}})

      assert {:error, "我们红花会四大戒条你还记得吗？亏你还有脸回来！\n"} = SectMaster.recruit_gate?(nil, leave, app)

      betray = recruit_student(env: %{"betrayer" => %{"times" => 2}})

      assert {:error, "哼，阁下不忠不信，我们红花会可不会收留。\n"} = SectMaster.recruit_gate?(nil, betray, app)

      other = recruit_student(family: %{name: "武当派", master_name: nil})

      assert {:error, "阁下既有了师承，还来我们红花会做什么？\n"} = SectMaster.recruit_gate?(nil, other, app)
    end

    test "常赫志：shen → 红花心法，逐字拒绝与缺省 :ok", %{world: world} do
      app = npc(world, "honghua_chang1").meta.apprentice

      assert :ok = SectMaster.recruit_gate?(nil, recruit_student(), app)

      assert {:error, "你非我侠义中人，我不能收你。\n"} =
               SectMaster.recruit_gate?(
                 nil,
                 recruit_student(stats: %{shen: 4999}),
                 app
               )

      assert {:error, "你把本门的心法练好了再来。\n"} =
               SectMaster.recruit_gate?(
                 nil,
                 recruit_student(stats: %{skills: %{"honghua-xinfa" => 49}}),
                 app
               )
    end

    test "陈家洛：shen → exp → 红花心法 → max_neili 四门不可颠倒", %{world: world} do
      app = npc(world, "honghua_chen").meta.apprentice
      good = recruit_student(stats: %{shen: 65_000, combat_exp: 400_000})

      assert {:ok, "不错，不错。念在你如此有心，又乃我侠义中人，今日我便收下你。希望阁下日后多行善事，为我红花会发扬壮大。\n"} =
               SectMaster.recruit_gate?(nil, good, app)

      all_low =
        recruit_student(
          stats: %{
            shen: 64_999,
            combat_exp: 0,
            skills: %{"honghua-xinfa" => 1}
          },
          vitals: %{max_neili: 1}
        )

      assert {:error, "我红花会乃为救天下苍生而建，所做的一切无不以侠义为重。阁下在德行方面，似乎还做得不够。\n"} =
               SectMaster.recruit_gate?(nil, all_low, app)

      exp_low =
        recruit_student(
          stats: %{combat_exp: 399_999, skills: %{"honghua-xinfa" => 1}},
          vitals: %{max_neili: 1}
        )

      assert {:error, "你的江湖经验太浅，我就算收了你，恐怕你也难有所作为。\n"} =
               SectMaster.recruit_gate?(nil, exp_low, app)

      skill_low =
        recruit_student(
          stats: %{skills: %{"honghua-xinfa" => 99}},
          vitals: %{max_neili: 1}
        )

      assert {:error, "你本门的内功心法都未练透，如何跟我习高深的武学？\n"} =
               SectMaster.recruit_gate?(nil, skill_low, app)

      neili_low = recruit_student(vitals: %{max_neili: 1999})

      assert {:error, "我的武功全需强大的内功为辅，阁下似乎应该多练练内力。\n"} =
               SectMaster.recruit_gate?(nil, neili_low, app)
    end

    test "余鱼同：先 permit 三问再无条件拒收", %{world: world} do
      app = npc(world, "honghua_yu").meta.apprentice

      assert {:error, "我不收徒，你找其余几位当家的好了。\n"} =
               SectMaster.recruit_gate?(nil, recruit_student(), app)

      betray = recruit_student(env: %{"betrayer" => %{"times" => 1}})

      assert {:error, "哼，阁下不忠不信，我们红花会可不会收留。\n"} = SectMaster.recruit_gate?(nil, betray, app)
    end

    test "无尘道长：红花心法先于剑法，两门都不足时不得先报剑法", %{world: world} do
      app = wuchen(world).meta.apprentice

      assert :ok = SectMaster.recruit_gate?(nil, recruit_student(), app)

      assert {:error, "你内功修炼得太差，下去把本门的心法练好了再来。\n"} =
               SectMaster.recruit_gate?(
                 nil,
                 recruit_student(stats: %{skills: %{"honghua-xinfa" => 79, "sword" => 1}}),
                 app
               )

      assert {:error, "你的剑法练成这样，叫我如何传你精深的剑技？\n"} =
               SectMaster.recruit_gate?(
                 nil,
                 recruit_student(stats: %{skills: %{"honghua-xinfa" => 80, "sword" => 79}}),
                 app
               )
    end
  end

  # ---------- 3. 绝招 grant ----------

  describe "16 条 lpc_honghua grant" do
    test "perform_id 全部对齐 LPC（陈家洛 6 条旧错门已修正）", %{world: world} do
      expectations = grant_expectations()
      assert length(expectations) == 16

      for {key, inquiry_key, perform_id} <- expectations do
        cfg = inquiry(ob(world, key), inquiry_key)

        assert cfg["kind"] == "sect_master_grant", "#{key}/#{inquiry_key} kind"
        assert cfg["gate_order"] == "lpc_honghua", "#{key}/#{inquiry_key} gate_order"
        assert cfg["perform_id"] == perform_id, "#{key}/#{inquiry_key} perform_id"
        assert is_binary(cfg["msg_one"]) and byte_size(cfg["msg_one"]) > 0
        assert is_list(cfg["level_order"]) and cfg["level_order"] != []
        assert is_map(cfg["level_deny"]) and map_size(cfg["level_deny"]) > 0
        assert is_list(cfg["improve_skills"]) and cfg["improve_skills"] != []
      end
    end

    test "陆菲青三条同时接受红花会/武当派", %{world: world} do
      lu = npc(world, "honghua_lu")

      for key <- ["玄功无极劲", "三环套月", "金针现影"] do
        assert inquiry(lu, key)["allowed_families"] == ["红花会", "武当派"]
      end
    end

    test "诛天刹神：前置绝招门在有序等级链之前", %{world: world} do
      cfg = inquiry(wuchen(world), "诛天刹神")

      assert cfg["requires_performs"] == ["zhuihun-jian/zhui"]
      assert cfg["requires_perform_deny"] == "这招是由「追魂夺命」演化而来，等你通晓那招后再来吧。"
      assert cfg["level_order"] == ["force", "max-neili", "zhuihun-jian"]

      npc_stats = %{family: "红花会"}

      qualified =
        grant_player(
          gongxian: 1200,
          shen: 80_000,
          skills: %{"zhuihun-jian" => 100}
        )

      assert {:error, "这招是由「追魂夺命」演化而来，等你通晓那招后再来吧。"} =
               SectMaster.inquiry_grant(qualified, npc_stats, cfg)

      learned =
        grant_player(
          gongxian: 1200,
          shen: 80_000,
          skills: %{"zhuihun-jian" => 100},
          performs: MapSet.new(["zhuihun-jian/zhui"])
        )

      assert {:error, "你的内功火候不足，学不成这招。\n"} = SectMaster.inquiry_grant(learned, npc_stats, cfg)
    end

    test "已会 → 同门 → 技能存在 → 贡献 → 侠义，顺序不可颠倒", %{world: world} do
      cfg = inquiry(npc(world, "honghua_chen"), "化蝶")
      npc_stats = %{family: "红花会"}

      known_outsider =
        grant_player(
          family: "少林派",
          performs: MapSet.new(["zhuangzi-wu/hua"])
        )

      assert {:error, "这招我不是已经教给你了吗？"} = SectMaster.inquiry_grant(known_outsider, npc_stats, cfg)

      outsider = grant_player(family: "少林派")

      assert {:error, "和本会素无瓜葛，何出此言？"} = SectMaster.inquiry_grant(outsider, npc_stats, cfg)

      no_skill = grant_player(gongxian: 0, shen: 0, skills: %{})

      assert {:error, "你连庄子舞都没学，还谈什么绝招可言？"} = SectMaster.inquiry_grant(no_skill, npc_stats, cfg)

      low_gongxian = grant_player(gongxian: 999, shen: 0, skills: %{"zhuangzi-wu" => 150})

      assert {:error, "你在会中所作的贡献还不够，这招我不忙传你。"} =
               SectMaster.inquiry_grant(low_gongxian, npc_stats, cfg)

      low_shen = grant_player(gongxian: 1000, shen: 99_999, skills: %{"zhuangzi-wu" => 150})

      assert {:error, "你侠义正事做得不够，这招我不能传你。"} = SectMaster.inquiry_grant(low_shen, npc_stats, cfg)
    end

    test "化蝶：dex → max-neili → 庄子舞 有序等级链与成功返回", %{world: world} do
      cfg = inquiry(npc(world, "honghua_chen"), "化蝶")
      npc_stats = %{family: "红花会"}

      base = [gongxian: 1000, shen: 100_000, skills: %{"zhuangzi-wu" => 150}]

      low_dex = grant_player(base ++ [dex: 31, max_neili: 1])

      assert {:error, "你的身法灵动性不足，学不成这招。\n"} = SectMaster.inquiry_grant(low_dex, npc_stats, cfg)

      low_neili = grant_player(base ++ [dex: 32, max_neili: 1999])

      assert {:error, "你的内力修为不够，学不成这招。\n"} = SectMaster.inquiry_grant(low_neili, npc_stats, cfg)

      low_skill =
        grant_player(
          gongxian: 1000,
          shen: 100_000,
          dex: 32,
          max_neili: 2000,
          skills: %{"zhuangzi-wu" => 149}
        )

      assert {:error, "你的庄子舞还练得不到家，自己下去练练再来吧！\n"} =
               SectMaster.inquiry_grant(low_skill, npc_stats, cfg)

      good =
        grant_player(
          gongxian: 1000,
          shen: 100_000,
          dex: 32,
          max_neili: 2000,
          skills: %{"zhuangzi-wu" => 150}
        )

      assert {:ok, "zhuangzi-wu/hua", 1000} = SectMaster.inquiry_grant(good, npc_stats, cfg)
    end

    test "武当派玩家可向陆菲青求三环套月（双门派白名单）", %{world: world} do
      cfg = inquiry(npc(world, "honghua_lu"), "三环套月")

      wudang =
        grant_player(
          family: "武当派",
          gongxian: 700,
          shen: 60_000,
          skills: %{"rouyun-jian" => 140, "force" => 180, "dodge" => 180}
        )

      assert {:ok, "rouyun-jian/tao", 700} =
               SectMaster.inquiry_grant(wudang, %{family: "红花会"}, cfg)
    end

    test "战神轰天诀保留 3×4 组 improve_skills 重复调用", %{world: world} do
      skills = inquiry(npc(world, "honghua_chen"), "战神轰天诀")["improve_skills"]

      assert Enum.count(skills, &(&1 == "unarmed")) == 3
      assert Enum.count(skills, &(&1 == "baihua-cuoquan")) == 3
      assert Enum.count(skills, &(&1 == "force")) == 3
      assert Enum.count(skills, &(&1 == "zhanshen-xinjing")) == 3
      assert List.last(skills) == "martial-cognize"
    end

    test "kaifeng 无尘三条 msg_one 使用 {npc}/{name}，不残留裸占位符", %{world: world} do
      for key <- ["夺命连环", "追魂夺命", "诛天刹神"] do
        text = inquiry(wuchen(world), key)["msg_one"]
        refute String.contains?(text, "$n")
        refute String.contains?(text, "$N")
      end
    end
  end

  # ---------- 4. 物品与战斗闲聊 ----------

  describe "give_item 与战斗闲聊" do
    test "陈家洛剑盾珠索：师父门先于侠义/技能门", %{world: world} do
      cfg = inquiry(npc(world, "honghua_chen"), "剑盾珠索")

      assert cfg["kind"] == "give_item"
      assert cfg["item"] == "clone_lib:jiansuo"
      assert cfg["master_id"] == "true" or cfg["master_id"] == true
      assert cfg["master_before_gates"] == "true" or cfg["master_before_gates"] == true
      assert cfg["min_shen"] == 80_000
      assert cfg["min_skill_levels"] == %{"jiandun_zhusuo" => 120}
      assert cfg["success"] == "这剑盾珠索你就拿去，多用它行侠仗义，惩奸除恶。"
    end

    test "陆菲青芙蓉金针：共享库存 zhen_count=3 + 双门派 + 非唯一", %{world: world} do
      lu = npc(world, "honghua_lu")
      cfg = inquiry(lu, "芙蓉金针")

      assert cfg["kind"] == "give_item"
      assert cfg["item"] == "kaifeng:jinzhen"
      assert cfg["count"] == "zhen_count"
      assert cfg["unique"] == "false" or cfg["unique"] == false
      assert cfg["allowed_families"] == ["红花会", "武当派"]
      assert cfg["min_skill_levels"] == %{"furong_jinzhen" => 80}
      assert lu.meta.inquiry_state == %{"zhen_count" => 3}
    end

    test "白龙剑：三师父白名单 + 武当派专属拒绝文案", %{world: world} do
      cfg = inquiry(npc(world, "honghua_lu"), "白龙剑")

      assert cfg["kind"] == "give_item"
      assert cfg["item"] == "clone_lib:bailongjian"
      assert cfg["allowed_families"] == ["红花会", "武当派"]
      assert cfg["allowed_master_ids"] == ["chen jialuo", "wuchen daozhang", "zhao banshan"]
      assert cfg["master_before_gates"] == "true" or cfg["master_before_gates"] == true
      assert cfg["min_shen"] == 30_000
      assert cfg["min_skill_levels"] == %{"rouyun_jian" => 150}

      assert cfg["family_denies"] == %{
               "武当派" => "你虽和我同在武当，但这配剑是我随身之物，现大敌当前，不便交予。"
             }
    end

    test "回龙璧：三师父白名单 + 技能门先于侠义门", %{world: world} do
      cfg = inquiry(npc(world, "honghua_zhao"), "回龙璧")

      assert cfg["kind"] == "give_item"
      assert cfg["item"] == "clone_lib:huilongbi"
      assert cfg["allowed_master_ids"] == ["chen jialuo", "wuchen daozhang", "zhao banshan"]
      assert cfg["master_before_gates"] == "true" or cfg["master_before_gates"] == true
      assert cfg["skill_before_shen"] == "true" or cfg["skill_before_shen"] == true
      assert cfg["min_shen"] == 30_000
      assert cfg["min_skill_levels"] == %{"huilong_bifa" => 150}
    end

    test "11 位 clone_lib NPC 战斗闲聊载荷逐字保留", %{world: world} do
      expected = %{
        "honghua_chang1" => ["strike.cui", "powerup", "recover"],
        "honghua_chang2" => ["strike.cui", "powerup", "recover"],
        "honghua_chen" => [
          "unarmed.luan",
          "unarmed.yi",
          "unarmed.hong",
          "whip.qian",
          "whip.fu",
          "dodge.hua",
          "powerup",
          "shield",
          "recover"
        ],
        "honghua_jiang" => ["staff.lun", "powerup", "recover"],
        "honghua_lu" => [
          "unarmed.xuan",
          "sword.tao",
          "throwing.xian",
          "shield",
          "powerup",
          "recover"
        ],
        "honghua_luo" => ["blade.ying", "powerup", "recover"],
        "honghua_shi" => ["staff.lun", "powerup", "recover"],
        "honghua_wen" => ["strike.lei", "powerup", "recover"],
        "honghua_yang" => ["staff.lun", "powerup", "recover"],
        "honghua_yu" => [
          "unarmed.xuan",
          "sword.tao",
          "throwing.xian",
          "shield",
          "powerup",
          "recover"
        ],
        "honghua_zhao" => ["sword.chan", "throwing.cang", "powerup", "recover"]
      }

      assert map_size(expected) == 11

      for {key, payload} <- expected do
        npc_ob = npc(world, key)
        assert npc_ob.meta.chat_chance_combat == 100, "#{key} chat_chance_combat"
        assert npc_ob.meta.chat_msg_combat == payload, "#{key} chat_msg_combat"
      end
    end

    test "kaifeng 无尘道长战斗闲聊载荷", %{world: world} do
      npc_ob = wuchen(world)

      assert npc_ob.meta.chat_chance_combat == 100

      assert npc_ob.meta.chat_msg_combat == [
               "sword.zhu",
               "sword.zhui",
               "unarmed.lian",
               "powerup",
               "recover"
             ]
    end
  end

  # ---------- 5. 陆菲青 recognize_apprentice（GAP #1014） ----------

  describe "陆菲青 recognize_apprentice（GAP #1014）" do
    defp lufeiqing_student(overrides \\ %{}) do
      overrides = Map.new(overrides)

      stats =
        Map.merge(
          %{
            shen: 60_000,
            skills: %{"sword" => 100, "unarmed" => 100, "throwing" => 100}
          },
          Map.get(overrides, :stats, %{})
        )

      %{
        meta: %{
          family: Map.get(overrides, :family, %{name: "红花会", master_id: "chen jialuo"}),
          env: Map.merge(%{gender: "男性"}, Map.get(overrides, :env, %{})),
          stats: stats,
          temp: Map.get(overrides, :temp, %{})
        }
      }
    end

    test "UCL recognize 块齐全：双门派/三师父/侠义/白名单/逐技上限/首次标记", %{world: world} do
      lu = npc(world, "honghua_lu")
      recognize = lu.meta.teach.recognize

      assert recognize.require_family == "红花会"
      assert recognize.require_master_ids == ["chen jialuo", "wuchen daozhang", "zhao banshan"]
      assert recognize.min_shen == 50_000
      assert recognize.allowed_skills ==
               ["sword", "rouyun-jian", "unarmed", "xuangong-quan", "throwing", "furong-jinzhen"]
      assert recognize.max_skill_levels == %{"sword" => 179, "unarmed" => 179, "throwing" => 179}
      assert recognize.first_meet_mark == "can_learn/lufeiqing"
      assert is_binary(recognize.first_meet_say) and byte_size(recognize.first_meet_say) > 0
    end

    test "非红花会门派按 family_deny 拒绝（原 LPC 门2：武当派弟子）", %{world: world} do
      lu = npc(world, "honghua_lu")

      assert SectMaster.teachable?(
               lu,
               lufeiqing_student(family: %{name: "武当派", master_id: "wuchen daozhang"}),
               "sword"
             ) == {:error, "阁下与本门素无渊源，不能传授。\n"}
    end

    test "师父不在三人白名单按 master_deny 拒绝", %{world: world} do
      lu = npc(world, "honghua_lu")

      assert SectMaster.teachable?(
               lu,
               lufeiqing_student(family: %{name: "红花会", master_id: "someone_else"}),
               "sword"
             ) == {:error, "我与你师父不熟，这功夫不能传你。\n"}
    end

    test "侠义不足按 min_shen_deny 拒绝", %{world: world} do
      lu = npc(world, "honghua_lu")

      assert SectMaster.teachable?(
               lu,
               lufeiqing_student(stats: %{shen: 49_999}),
               "sword"
             ) == {:error, "我素来敬佩红花会的好汉，但阁下的德行似乎不怎么样。\n"}
    end

    test "不在白名单技能按 wrong_skill_deny 拒绝", %{world: world} do
      lu = npc(world, "honghua_lu")

      assert SectMaster.teachable?(lu, lufeiqing_student(), "force") ==
               {:error, "我只传授你一些剑法、拳脚和暗器的功夫，其它还是找你师父学吧。\n"}
    end

    test "剑法/拳脚/暗器 >179 分别使用不同 maxed_denies 文案", %{world: world} do
      lu = npc(world, "honghua_lu")

      assert SectMaster.teachable?(
               lu,
               lufeiqing_student(stats: %{skills: %{"sword" => 180, "unarmed" => 100, "throwing" => 100}}),
               "sword"
             ) == {:error, "你的剑法造诣已经非同凡响了，剩下就自己去练吧。\n"}

      assert SectMaster.teachable?(
               lu,
               lufeiqing_student(stats: %{skills: %{"sword" => 100, "unarmed" => 180, "throwing" => 100}}),
               "unarmed"
             ) == {:error, "你的拳脚功夫已经非同凡响了，剩下就自己去练吧。\n"}

      assert SectMaster.teachable?(
               lu,
               lufeiqing_student(stats: %{skills: %{"sword" => 100, "unarmed" => 100, "throwing" => 180}}),
               "throwing"
             ) == {:error, "你的暗器手法已经非同凡响了，剩下就自己去练吧。\n"}
    end

    test "全部达标首次解锁并落 can_learn/lufeiqing 标记", %{world: world} do
      lu = npc(world, "honghua_lu")

      assert {:unlock, say, "can_learn/lufeiqing"} =
               SectMaster.teachable?(lu, lufeiqing_student(), "sword")

      assert say ==
               "现在大敌当前，我也顾不了武当派的什么门规了。这柔云剑法、无极玄功拳及芙蓉金针是我生平绝学，就传给你好了。\n"
    end
  end

# ---------- 6. 陈家洛 try_to_learn_quan（GAP #1015） ----------

describe "陈家洛 try_to_learn_quan（GAP #1015）" do
  defp chen_student(overrides \\ %{}) do
    overrides = Map.new(overrides)

    stats =
      Map.merge(
        %{
          shen: 100_000,
          combat_exp: 500_000,
          int: 28,
          dex: 23,
          skills: %{"unarmed" => 150, "cuff" => 100, "claw" => 100, "strike" => 100, "force" => 250}
        },
        Map.get(overrides, :stats, %{})
      )

    vitals = Map.merge(%{max_neili: 6000}, Map.get(overrides, :vitals, %{}))

    %{
      meta: %{
        family: Map.get(overrides, :family, %{name: "红花会", master_id: "chen jialuo"}),
        env: Map.merge(%{gender: "男性"}, Map.get(overrides, :env, %{})),
        stats: stats,
        vitals: vitals,
        marks: Map.get(overrides, :marks, %{})
      }
    }
  end

  defp chen_npc(world), do: npc(world, "honghua_chen")

  test "door1a：已持 can_learn/chen/baihua-cuoquan mark 放行", %{world: world} do
    student = chen_student(marks: %{"can_learn/chen/baihua-cuoquan" => 1})

    assert {:unlock, nil, nil} =
             SectMaster.teachable?(chen_npc(world), student, "baihua-cuoquan")
  end

  test "door1b：是陈家洛弟子放行", %{world: world} do
    student = chen_student(family: %{name: "红花会", master_id: "honghua_chen"})

    assert {:unlock, nil, nil} =
             SectMaster.teachable?(chen_npc(world), student, "baihua-cuoquan")
  end

  test "door2：侠义 < 100000 按 shen_deny 拒绝", %{world: world} do
    student = chen_student(stats: %{shen: 99_999})

    assert {:error, "你的侠义正事做得不够，这招我不能传你。\n"} =
             SectMaster.teachable?(chen_npc(world), student, "baihua-cuoquan")
  end

  test "door3：int < 28 按 valid_learn 拒绝", %{world: world} do
    student = chen_student(stats: %{int: 27})

    assert {:error, "你的先天悟性太差，无法学习百花错拳。\n"} =
             SectMaster.teachable?(chen_npc(world), student, "baihua-cuoquan")
  end

  test "door3：dex < 23 按 valid_learn 拒绝", %{world: world} do
    student = chen_student(stats: %{dex: 22})

    assert {:error, "你的先天身法孱弱，无法学习百花错拳。\n"} =
             SectMaster.teachable?(chen_npc(world), student, "baihua-cuoquan")
  end

  test "door3：max_neili < 3000 按 valid_learn 拒绝", %{world: world} do
    student = chen_student(vitals: %{max_neili: 2999})

    assert {:error, "你的内力修为远远不足，难以练习百花错拳。\n"} =
             SectMaster.teachable?(chen_npc(world), student, "baihua-cuoquan")
  end

  test "door3：force < 250 按 valid_learn 拒绝", %{world: world} do
    student = chen_student(
      stats: %{"unarmed" => 150, "cuff" => 100, "claw" => 100, "strike" => 100,
               skills: %{"force" => 249}}
    )

    assert {:error, "你的内功火候尚浅，无法学习百花错拳。\n"} =
             SectMaster.teachable?(chen_npc(world), student, "baihua-cuoquan")
  end

  test "door4：已会 baihua-cuoquan 拒绝", %{world: world} do
    student = chen_student(
      stats: %{
        skills: %{"unarmed" => 150, "cuff" => 100, "claw" => 100,
                  "strike" => 100, "force" => 250, "baihua-cuoquan" => 1}
      }
    )

    assert {:error, "嗯？我不是叫你下去后自己练习吗？\n"} =
             SectMaster.teachable?(chen_npc(world), student, "baihua-cuoquan")
  end

  test "全部达标：door1-4 通过，放行", %{world: world} do
    student = chen_student()

    assert {:unlock, nil, nil} =
             SectMaster.teachable?(chen_npc(world), student, "baihua-cuoquan")
  end

  test "非 baihua-cuoquan 技能不受 check_try_to_learn_quan 影响", %{world: world} do
    student = chen_student(family: %{name: "武当派", master_id: "someone_else"})

    assert :ok = SectMaster.teachable?(chen_npc(world), student, "force")
  end
end

# ---------- 7. 红花会 guarder / rescue 互救（GAP #1016） ----------

describe "红花会 guarder / rescue 互救（GAP #1016）" do
  @hh_guarders ["honghua_jiang", "honghua_wen", "honghua_yang", "honghua_yu"]

  test "4 位 F_GUARDER 当家均有 meta.guarder（family=红花会 + 两句逐字台词）", %{world: world} do
    assert length(@hh_guarders) == 4

    for key <- @hh_guarders do
      guarder = npc(world, key).meta.guarder
      assert guarder != nil, "#{key} 缺少 meta.guarder"
      assert guarder.family == "红花会", "#{key} guarder.family"
      assert is_binary(guarder.msgs.refuse_other), "#{key} refuse_other"
      assert is_binary(guarder.msgs.refuse_carry), "#{key} refuse_carry"
      refute Map.values(guarder.msgs) |> Enum.any?(&String.contains?(&1, "$N"))
      refute Map.values(guarder.msgs) |> Enum.any?(&String.contains?(&1, "$n"))
    end
  end

  test "蒋四根/文泰来/杨成协 guarder 台词与 LPC 对齐，余鱼同文案不同", %{world: world} do
    jiang = npc(world, "honghua_jiang").meta.guarder.msgs
    yang = npc(world, "honghua_yang").meta.guarder.msgs
    wen = npc(world, "honghua_wen").meta.guarder.msgs
    yu = npc(world, "honghua_yu").meta.guarder.msgs

    common_other = "{npc}对{name}冷喝道：你给我站住！我们红花会岂是由得外人随便走动地方？"
    common_carry = "{npc}对{name}喝道：你背上背的是什么人？给我放下来！"

    assert jiang.refuse_other == common_other
    assert jiang.refuse_carry == common_carry
    assert yang.refuse_other == common_other
    assert yang.refuse_carry == common_carry
    assert wen.refuse_other == common_other
    assert wen.refuse_carry == common_carry

    assert yu.refuse_other == "{npc}对{name}冷喝道：阁下请留步，那里下去不得。"
    assert yu.refuse_carry == "{npc}对{name}喝道：你居然背人下去，到底是什么意思？"
  end

  test "4 位当家均有 coagents（F_COAGENT 呼叫目标与 startroom）", %{world: world} do
    assert npc(world, "honghua_jiang").meta.coagents ==
             [%{"id" => "chen jialuo", "startroom" => "kaifeng:hh_woshi"}]

    assert npc(world, "honghua_wen").meta.coagents ==
             [%{"id" => "zhao banshan", "startroom" => "kaifeng:hh_houting"}]

    assert npc(world, "honghua_yang").meta.coagents ==
             [%{"id" => "wuchen daozhang", "startroom" => "kaifeng:hh_jianlou1"}]

    assert npc(world, "honghua_yu").meta.coagents ==
             [%{"id" => "lu feiqing", "startroom" => "kaifeng:road4"}]
  end

  test "蒋四根 meta.rescue：召唤 杨成协，kill/hit 触发", %{world: world} do
    rescue_cfg = npc(world, "honghua_jiang").meta.rescue

    assert is_map(rescue_cfg)
    assert rescue_cfg.npc_ids == ["杨成协"]
    assert rescue_cfg.types == ["kill", "hit"]
    assert rescue_cfg.vision ==
             "杨成协大怒，喝道：居然欺到我们红花会头上来了，大家并肩子上！"
  end

  test "杨成协 meta.rescue：召唤 蒋四根，kill/hit 触发", %{world: world} do
    rescue_cfg = npc(world, "honghua_yang").meta.rescue

    assert is_map(rescue_cfg)
    assert rescue_cfg.npc_ids == ["蒋四根"]
    assert rescue_cfg.types == ["kill", "hit"]
    assert rescue_cfg.vision ==
             "蒋四根大怒，喝道：居然欺到我们红花会头上来了，大家并肩子上！"
  end

  test "文泰来与余鱼同无 meta.rescue（仅 guarder，无互救）", %{world: world} do
    assert npc(world, "honghua_wen").meta.rescue == nil
    assert npc(world, "honghua_yu").meta.rescue == nil
  end
end

# ---------- 8. message_sort 演示与表情/台词（GAP #1017） ----------

describe "GAP #1017：message_sort ANSI 颜色、emotes、{respect} 敬称" do
  alias Kantele.World.InquiryHandlers.MessageSort
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.Communication.Message

  test "Message.color_class/1 覆盖 LPC 亮色/粗体码（HIY/HIC/HIR/HIB/HIW/BOLD）", %{} do
    assert Message.color_class("HIY") == {"\e[1;33m", "\e[0m"}
    assert Message.color_class("HIC") == {"\e[1;36m", "\e[0m"}
    assert Message.color_class("HIR") == {"\e[1;31m", "\e[0m"}
    assert Message.color_class("HIB") == {"\e[1;34m", "\e[0m"}
    assert Message.color_class("HIW") == {"\e[1;37m", "\e[0m"}
    assert Message.color_class("BOLD") == {"\e[1m", "\e[0m"}
  end

  test "Helpers.respect/1 按 gender/class/age 返回敬称（RANK_D->query_respect 等价）", %{} do
    assert Helpers.respect(nil) == "大侠"

    male_young = %{
      meta: %{
        env: %{"gender" => "男性", "age" => 15},
        family: %{class: nil}
      }
    }
    assert Helpers.respect(male_young) == "小兄弟"

    male_mid = %{
      meta: %{
        env: %{"gender" => "男性", "age" => 30},
        family: %{class: nil}
      }
    }
    assert Helpers.respect(male_mid) == "壮士"

    male_old = %{
      meta: %{
        env: %{"gender" => "男性", "age" => 80},
        family: %{class: nil}
      }
    }
    assert Helpers.respect(male_old) == "老爷子"

    taoist_male_old = %{
      meta: %{
        env: %{"gender" => "男性", "age" => 60},
        family: %{class: "taoist"}
      }
    }
    assert Helpers.respect(taoist_male_old) == "道长"

    bonze_female_young = %{
      meta: %{
        env: %{"gender" => "女性", "age" => 12},
        family: %{class: "bonze"}
      }
    }
    assert Helpers.respect(bonze_female_young) == "小师太"
  end

  test "陈家洛缚字诀 msg_one 含 {HIY}/{NOR} 色码 + emotes/npc_say", %{world: world} do
    cfg = inquiry(npc(world, "honghua_chen"), "缚字诀")

    assert String.contains?(cfg["msg_one"], "{HIY}")
    assert String.contains?(cfg["msg_one"], "{NOR}")
    assert cfg["emotes"] == "nod"
    assert cfg["npc_say"] == "这招很简单，稍微加以练习便成。"
  end

  test "文泰来雷霆万钧 msg_one 含 {HIY}/{NOR} 色码 + emotes/npc_say", %{world: world} do
    cfg = inquiry(npc(world, "honghua_wen"), "雷霆万钧")

    assert String.contains?(cfg["msg_one"], "{HIY}")
    assert String.contains?(cfg["msg_one"], "{NOR}")
    assert cfg["emotes"] == "haha"
    assert cfg["npc_say"] == "刚才那些全是这套掌法的精髓，可要给俺记牢了。"
  end

  test "kaifeng 无尘三条 msg_one 含 {HIY}/{NOR} 色码 + emotes", %{world: world} do
    for key <- ["夺命连环", "追魂夺命", "诛天刹神"] do
      text = inquiry(wuchen(world), key)["msg_one"]
      assert String.contains?(text, "{HIY}"), "#{key} 缺少 {HIY}"
      assert String.contains?(text, "{NOR}"), "#{key} 缺少 {NOR}"
    end

    assert inquiry(wuchen(world), "夺命连环")["emotes"] == "haha"
    assert inquiry(wuchen(world), "追魂夺命")["emotes"] == "nod"
    assert inquiry(wuchen(world), "诛天刹神")["emotes"] == "haha"
  end

  test "render_emote/2 格式化 NPC 动作文案", %{} do
    assert Kantele.World.InquiryHandlers.SectMasterGrant.render_emote("陈家洛", "nod") == "陈家洛 nodded"
    assert Kantele.World.InquiryHandlers.SectMasterGrant.render_emote("文泰来", "haha") == "文泰来 haha"
  end

  # #1018：LPC `d/hangzhou/honghua/*.c` 的 `set("per"/"jiali"/"score", N)` 属 NPC
  # 自身属性。此前 UCL 只落了 str/dex/con/int 与气血内力，per/jiali 全缺，
  # score 还是回填脚本的占位默认值（10000/1000），与 LPC 不一致。
  # 逐 NPC 锁死权威值，防止未来回填再次漂移。
  @honghua_attrs %{
    # clone_lib id => {per, jiali, score}；score=nil 表示 LPC 未设置（缺省 0）
    "honghua_jiang" => {20, 100, nil},
    "honghua_wen" => {24, 100, nil},
    "honghua_luo" => {28, 100, nil},
    "honghua_shi" => {26, 100, nil},
    "honghua_yang" => {20, 100, nil},
    "honghua_zhao" => {21, 100, nil},
    "honghua_lu" => {23, 100, nil},
    "honghua_chen" => {30, 150, 500_000},
    "honghua_yu" => {27, 100, 500_000},
    "honghua_chang1" => {14, 100, nil},
    "honghua_chang2" => {14, 100, nil}
  }

  test "11 位 NPC 的 per/jiali/score 与 LPC 逐值一致（GAP #1018）", %{world: world} do
    for {id, {per, jiali, score}} <- @honghua_attrs do
      c = npc(world, id)
      assert c, "缺少 NPC #{id}"
      assert c.meta.stats.per == per, "#{id} per=#{inspect(c.meta.stats.per)} 期望 #{per}"
      assert c.meta.stats.jiali == jiali, "#{id} jiali=#{inspect(c.meta.stats.jiali)} 期望 #{jiali}"
      assert c.meta.stats.score == (score || 0), "#{id} score=#{inspect(c.meta.stats.score)} 期望 #{score || 0}"
    end
  end

  # 霍青桐 huo.c:77-79 三条 set_temp 直接作用在 NPC 自身战斗加成上；
  # loader 经 `Combat.apply_temp/2` 落进 `meta.combat.temp`（原子键）。
  test "霍青桐 per/jiali 与 apply 三键生效（GAP #1018）", %{world: world} do
    huo = npc(world, "hangzhou_huo")
    assert huo, "缺少 NPC hangzhou_huo（霍青桐）"
    assert huo.meta.stats.per == 30
    assert huo.meta.stats.jiali == 150
    assert huo.meta.combat.temp[:damage] == 100
    assert huo.meta.combat.temp[:unarmed_damage] == 100
    assert huo.meta.combat.temp[:armor] == 200
  end

  # `add_money` 与 `set_temp("handing")` 在红花会 21 个 LPC 文件中均未出现；
  # 这里反向断言，防止后续回填凭空造出 handing/coins。
  test "红花会 NPC 无 LPC 依据的 handing/money 不得出现（GAP #1018）", %{world: world} do
    for {id, _} <- @honghua_attrs do
      c = npc(world, id)
      assert c.meta.handing == nil, "#{id} 不应有 handing"
      assert (c.meta.coins || 0) == 0, "#{id} 不应有 coins，实为 #{inspect(c.meta.coins)}"
    end
  end

  # #1017：霍青桐 huo.c:88-118 ask_skill1「海市蜃楼」。
  # LPC 门序：已会 → story/sanfenjian → 三分剑术 150 → nod → say → 私发 →
  # sword/三分各 +1 级 → 落 can_perform/sanfen-jianshu/haishi。
  defp haishi_cfg(world), do: npc(world, "hangzhou_huo").meta.inquiries["海市蜃楼"]

  defp haishi_stats(overrides) do
    base = %Stats{
      skills: %{"sanfen-jianshu" => 200},
      potential: 1000,
      learned_points: 0,
      combat_exp: 5_000_000,
      int: 30
    }

    struct(base, overrides)
  end

  test "霍青桐 海市蜃楼配置落位：unlock_perform + 四门 + 表情/台词（GAP #1017）", %{world: world} do
    cfg = haishi_cfg(world)
    assert cfg["kind"] == "sect_master_unlock_perform"
    assert cfg["perform_id"] == "sanfen-jianshu/haishi"
    assert cfg["skill"] == "sanfen-jianshu"
    assert cfg["required_marks"] == ["story/sanfenjian"]
    assert cfg["required_mark_deny"] =~ "你这是什么意思？"
    assert cfg["min_skill_levels"]["sanfen_jianshu"] == 150
    # loader 已把 level_deny 的下划线键归一为连字符（与 min_levels 同形）
    assert cfg["level_deny"]["sanfen-jianshu"] =~ "你的三分剑术还不到家"
    assert cfg["maxed"] =~ "你不是已经会了吗？"
    assert cfg["emotes"] == "nod"
    assert cfg["npc_say"] == "你可明白了？"
    assert cfg["improve_skills"] == ["sword", "sanfen-jianshu"]
    assert cfg["learned"] =~ "你学会了「海市蜃楼」"
  end

  test "SectMaster.unlock_perform 门序：已会 → 剧情标记 → 三分剑术 150 → 通过（GAP #1017）", %{} do
    cfg = %{
      "perform_id" => "sanfen-jianshu/haishi",
      "skill" => "sanfen-jianshu",
      "min_potential" => 0,
      "required_marks" => ["story/sanfenjian"],
      "required_mark_deny" => "你这是什么意思？",
      "min_skill_levels" => %{"sanfen_jianshu" => 150},
      "level_deny" => %{"sanfen_jianshu" => "你的三分剑术还不到家，要多练练！"},
      "maxed" => "咦？你不是已经会了吗？"
    }

    # 1) 未持 story/sanfenjian：即使技能达标也要先拒（LPC 顺序）
    assert {:error, "你这是什么意思？"} =
             SectMaster.unlock_perform(haishi_stats(%{}), cfg, %{})

    # 2) 已持标记但三分剑术不足 150
    assert {:error, "你的三分剑术还不到家，要多练练！"} =
             SectMaster.unlock_perform(
               haishi_stats(%{skills: %{"sanfen-jianshu" => 149}}),
               cfg,
               %{"story/sanfenjian" => 1}
             )

    # 3) 门全过：返回 perform_id 与扣减后的 learned_points（min_potential=0）
    assert {:ok, "sanfen-jianshu/haishi", 0} =
             SectMaster.unlock_perform(haishi_stats(%{}), cfg, %{"story/sanfenjian" => 1})

    # 4) 已会优先于其它门
    assert {:error, "咦？你不是已经会了吗？"} =
             SectMaster.unlock_perform(
               haishi_stats(%{performs: MapSet.new(["sanfen-jianshu/haishi"])}),
               cfg,
               %{}
             )
  end

  test "required_marks 为「全有」语义：多标记任一缺失即拒（GAP #1017）", %{} do
    cfg = %{
      "perform_id" => "sanfen-jianshu/haishi",
      "skill" => "sanfen-jianshu",
      "required_marks" => ["story/sanfenjian", "story/supu"],
      "required_mark_deny" => "你这是什么意思？"
    }

    assert {:error, _} =
             SectMaster.unlock_perform(haishi_stats(%{}), cfg, %{"story/sanfenjian" => 1})

    assert {:ok, _, _} =
             SectMaster.unlock_perform(haishi_stats(%{}), cfg, %{
               "story/sanfenjian" => 1,
               "story/supu" => 1
             })
  end

  test "未配置 required_marks / min_skill_levels 的旧配置零变化（风清扬八破式，GAP #1017）", %{} do
    cfg = %{
      "perform_id" => "dugu-jiujian/po",
      "skill" => "dugu-jiujian",
      "min_potential" => 10
    }

    stats = %Stats{skills: %{"dugu-jiujian" => 100}, potential: 100, learned_points: 0}

    assert {:ok, "dugu-jiujian/po", 10} = SectMaster.unlock_perform(stats, cfg, %{})
  end
end
end
