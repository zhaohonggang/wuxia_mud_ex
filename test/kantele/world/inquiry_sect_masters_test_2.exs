defmodule Kantele.World.InquirySectMastersTest2 do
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

  describe "华山派 UCL 数据回填（Task #740）" do
    defp huashan_player(overrides \\ %{}) do
      disciple(%{
        skills: %{"huashan-jian" => 160, "kuangfeng-jian" => 140, "force" => 150, "dodge" => 180},
        family: "华山派"
      })
      |> Map.merge(overrides)
    end

    test "成不忧：直授狂风快剑 + 天外飞龙/风扫落叶双招，剑宗上界原样落位", %{world: world} do
      cheng = npc(world, "成不忧", "huashan:jzroad6")
      assert cheng, "成不忧应随世界加载"
      assert cheng.meta.teach.family == "华山派"
      assert map_size(cheng.meta.teach.teach_skills) == 13

      kf = inquiry(cheng, "狂风快剑")
      assert kf["kind"] == "sect_master_teach_skill"
      assert kf["skill"] == "kuangfeng-jian"
      assert kf["max_neili_cap"] == 2000
      assert kf["max_skill_levels"] == %{"force" => 205}
      assert kf["min_skill_levels"] == %{"sword" => 120, "dodge" => 180}
      assert kf["min_skill_deny"]["dodge"] == "你轻功修为不足，无法学习狂风快剑！"

      long = inquiry(cheng, "天外飞龙")
      assert long["perform_id"] == "huashan-jian/long"
      assert long["max_neili_cap"] == 2000
      assert long["max_skill_levels"] == %{"force" => 205}
      assert long["min_levels"] == %{"force" => 150, "huashan-jian" => 150}

      assert {:ok, "huashan-jian/long", 0} =
               SectMaster.inquiry_grant(huashan_player(), %{family: "华山派"}, long)

      heretic = huashan_player(%{skills: %{"huashan-jian" => 10, "force" => 206}})

      assert {:error, "我剑宗以剑术为主，气为次！你的内功修为已入了气宗歧途，再不能修炼剑宗剑术。"} =
               SectMaster.inquiry_grant(heretic, %{family: "华山派"}, long)
    end

    test "风清扬 8 破式走 potential 解锁 handler；丛不弃仅教学不收徒", %{world: world} do
      feng = npc(world, "风清扬", "huashan:luoyan")
      assert feng.meta.teach.family == "华山剑宗"
      assert feng.meta.teach.no_teach == ["dugu-jiujian"]
      # #739 no_teach 闭包形态（teach_lonely_sword）已落位
      assert feng.meta.teach.no_teach_check["dugu-jiujian"].profile == "feng_lonely_sword"

      for key <- ~w(破剑式 破刀式 破枪式 破鞭式 破索式 破掌式 破箭式 破气式) do
        cfg = inquiry(feng, key)
        assert cfg["kind"] == "sect_master_unlock_perform"
        assert cfg["perform_id"] == "dugu-jiujian/po"
        assert cfg["min_potential"] == 10
        assert is_binary(cfg["learned"])
        # #743 每式按武器类型数组落标记
        assert is_list(cfg["unlock_types"]) and cfg["unlock_types"] != []
      end

      # 破鞭式对应 hammer/club/dagger（po_type）
      assert inquiry(feng, "破鞭式")["unlock_types"] == ["hammer", "club", "dagger"]

      assert {:exhausted, "你听了风清扬的教导，颇觉迷茫，看来是潜能不够了。"} =
               SectMaster.unlock_perform(
                 huashan_player(%{skills: %{"dugu-jiujian" => 100}, potential: 9}),
                 inquiry(feng, "破剑式")
               )

      cong = npc(world, "丛不弃", "huashan:shangu")
      assert cong.meta.teach.family == "华山剑宗"
      assert map_size(cong.meta.teach.teach_skills) == 11
      assert is_nil(cong.meta.inquiries)
      assert is_nil(cong.meta.apprentice)
    end

    test "劳德诺 4 门绝招 + 收徒侠义门；岳不群 5 招 + 紫霞秘籍 + 性别收徒门", %{world: world} do
      lao = npc(world, "劳德诺", "huashan:laojun")
      jie = inquiry(lao, "截手式")
      assert jie["perform_id"] == "huashan-jian/jie"
      assert jie["min_gongxian"] == 60
      assert jie["min_shen"] == 500
      assert jie["cost_gongxian"] == 60
      assert lao.meta.apprentice.min_shen == 0
      assert lao.meta.apprentice.min_shen_deny == "我华山派乃名门正派，不收你这种心术不正之徒！"

      assert {:ok, "huashan-jian/jie", 60} =
               SectMaster.inquiry_grant(
                 huashan_player(%{gongxian: 60, shen: 500}),
                 %{family: "华山派"},
                 jie
               )

      yue = npc(world, "岳不群", "huashan:qunxianguan")
      san = inquiry(yue, "华岳三神峰")
      assert san["perform_id"] == "fanliangyi-dao/san"
      assert san["min_max_neili"] == 2000
      assert san["min_gongxian"] == 300
      assert san["min_shen"] == 24_000
      assert san["cost_gongxian"] == 300

      book = inquiry(yue, "紫霞秘籍")
      assert book["kind"] == "give_item"
      assert book["item"] == "clone_lib:zixia_book"
      assert book["min_shen"] == 30_000

      # min_skill_levels 的 UCL 键保留下划线；消费端 GiveItem 双查连字符 skill id。
      assert book["min_skill_levels"] == %{"huashan_xinfa" => 160}
      assert yue.meta.apprentice.gender == "男性"
      assert yue.meta.apprentice.gender_deny == "我不收女徒弟，你还是去找我师妹吧！"

      assert yue.meta.apprentice.min_skills_deny["huashan-jian"] ==
               "你华山剑法还不够熟练，下去多练习练习再来找我吧！"

      assert yue.meta.teach.no_teach_deny["pixie-jian"] ==
               "哈哈！那是林家的家传武功，我怎么可能会呢？"

      for key <- ["历练", "历炼", "锻炼"] do
        cfg = inquiry(yue, key)
        assert cfg["kind"] == "quest_lilian"
        assert cfg["family"] == "华山派"
        assert cfg["npc_shen_type"] == 1
        assert cfg["min_combat_exp"] == 50_000
        assert cfg["min_score"] == 100
      end
    end

    test "令狐冲琴谱/冲灵剑法与岳夫人宁氏一剑落位", %{world: world} do
      linghu = npc(world, "令狐冲", "huashan:sgyhole1")
      assert linghu.meta.inquiries["琴谱"]["item"] == "clone_lib:qin"
      assert linghu.meta.inquiries["琴谱"]["count"] == "music_book"
      assert linghu.meta.inquiry_state == %{"music_book" => 1}

      chongling = inquiry(linghu, "冲灵剑法")
      assert chongling["kind"] == "sect_master_teach_skill"
      assert chongling["gate_order"] == "known_first"
      assert chongling["level_source"] == "huashan-jian"
      assert chongling["level_divisor"] == 10
      assert map_size(linghu.meta.teach.no_teach_deny) == 2

      wife = npc(world, "岳夫人", "huashan:jushi")
      ning = inquiry(wife, "宁氏一剑")
      assert ning["perform_id"] == "shunv-jian/ning"
      assert ning["min_gongxian"] == 600
      assert ning["min_shen"] == 30_000
      assert wife.meta.apprentice.gender == "女性"

      for key <- ["历练", "历炼", "锻炼"] do
        cfg = inquiry(wife, key)
        assert cfg["kind"] == "quest_lilian"
        assert cfg["family"] == "华山派"
        assert cfg["npc_shen_type"] == 1
        assert cfg["min_combat_exp"] == 50_000
        assert cfg["min_score"] == 100
      end
    end
  end

  describe "绝情谷 UCL 数据回填（Task #745）" do
    test "裘千尺：22 skills / 5 grants / 改姓与仇家门控 / 掌心雷 -950000", %{world: world} do
      chi = npc(world, "裘千尺", "jueqing:undertan")

      assert chi.meta.teach.family == "绝情谷"
      assert map_size(chi.meta.teach.teach_skills) == 22
      assert chi.meta.apprentice.permit_recruit == true
      assert chi.meta.apprentice.reject_master_name == "公孙止"
      assert chi.meta.apprentice.no_min_shen == true
      assert chi.meta.apprentice.max_shen == -60_000
      assert chi.meta.apprentice.min_exp == 400_000
      assert chi.meta.apprentice.rename_surname_from == "公孙"
      assert chi.meta.apprentice.rename_surname_to == "裘"

      assert map_size(chi.meta.inquiries) == 8

      levin = inquiry(chi, "掌心雷")
      assert levin["kind"] == "sect_master_grant"
      assert levin["perform_id"] == "tie-zhang/lei"
      assert levin["max_shen"] == -950_000
      assert levin["cost_gongxian"] == 600

      invisible = inquiry(chi, "无影掌")
      assert String.starts_with?(invisible["msg_one"], "$N点了点头")
      assert invisible["min_levels"] == %{"tie-zhang" => 100, "force" => 160}

      for key <- ["历练", "历炼", "锻炼"] do
        cfg = inquiry(chi, key)
        assert cfg["kind"] == "quest_lilian"
        assert cfg["family"] == "绝情谷"
        assert cfg["npc_shen_type"] == 1
        assert cfg["min_combat_exp"] == 50_000
        assert cfg["min_score"] == 100
      end
    end

    test "樊一翁：20 skills / 8 grants / shen 上界 0 / LPC 顺序", %{world: world} do
      fan = npc(world, "樊一翁", "jueqing:shanzhuang")

      assert fan.meta.teach.family == "绝情谷"
      assert map_size(fan.meta.teach.teach_skills) == 20
      assert fan.meta.apprentice.max_shen == 0
      assert map_size(fan.meta.inquiries) == 8

      tai = inquiry(fan, "泰山压顶")
      assert tai["perform_id"] == "poshui-zhang/tai"
      assert tai["min_levels"] == %{"poshui-zhang" => 120, "force" => 160}
      assert tai["max_shen"] == -18_000
      assert tai["gate_order"] == "lpc_masterd"

      wan = inquiry(fan, "万念惧灰")
      assert wan["min_levels"]["dodge"] == 80
      assert String.starts_with?(wan["msg_one"], "樊一翁点了点头")
    end

    test "公孙止：23 skills / 8 grants / 2 give_item / 仇家与嫡传门控", %{world: world} do
      zhi = npc(world, "公孙止", "jueqing:zizhuxuan")

      assert zhi.meta.teach.family == "绝情谷"
      assert map_size(zhi.meta.teach.teach_skills) == 23
      assert zhi.meta.apprentice.reject_master_name == "裘千尺"
      assert zhi.meta.apprentice.max_shen == -30_000
      assert zhi.meta.apprentice.min_exp == 300_000
      assert map_size(zhi.meta.inquiries) == 13

      heng = inquiry(zhi, "横空出世")
      assert heng["perform_id"] == "yinyang-ren/heng"
      assert heng["min_levels"] == %{"yinyang-ren" => 180, "dodge" => 180, "force" => 180}
      assert heng["max_shen"] == -100_000

      sword = inquiry(zhi, "黑剑")
      assert sword["kind"] == "give_item"
      assert sword["item"] == "clone_lib:heijian"
      assert sword["master_id"] == "true"
      assert sword["max_shen"] == -46_000
      assert sword["min_skill_levels"] == %{"yinyang_ren" => 150}

      dao = inquiry(zhi, "黄金锯齿刀")
      assert dao["item"] == "clone_lib:juchidao"
      assert dao["max_shen"] == -50_000
      assert dao["min_skill_levels"] == %{"yinyang_ren" => 180}

      for key <- ["历练", "历炼", "锻炼"] do
        cfg = inquiry(zhi, key)
        assert cfg["kind"] == "quest_lilian"
        assert cfg["family"] == "绝情谷"
        assert cfg["npc_shen_type"] == 0
        assert cfg["min_combat_exp"] == 50_000
        assert cfg["min_score"] == 100
      end
    end
  end

  describe "武当派 UCL 数据回填（Task #619）" do
    test "莫声谷 2 门绝招：太极初升 + 隔山打牛", %{world: world} do
      mo = npc(world, "莫声谷", "wudang:nanyanfeng")
      assert mo, "莫声谷应随世界加载（wudang:nanyanfeng）"
      assert mo.meta.teach.family == "武当派"

      sheng = inquiry(mo, "太极初升")
      assert sheng["perform_id"] == "wudang-jian/sheng"
      assert sheng["skill"] == "wudang-jian"
      assert sheng["min_gongxian"] == 80
      assert sheng["min_shen"] == 2000
      assert sheng["cost_gongxian"] == 80
      assert sheng["min_max_neili"] == 300
      assert sheng["min_levels"] == %{"force" => 80, "wudang-jian" => 60}
      assert sheng["family_deny"] == "不是我们武当派的人，何出此言？"
      assert sheng["skill_deny"] == "你连武当剑法都没学，还谈什么绝招可言？"
      assert sheng["gongxian_deny"] == "你为我武当派效力还不够，这招我先不忙传你。"
      assert sheng["shen_deny"] == "你行侠仗义的事情做的还很不够，我不能传你绝招！"

      assert sheng["level_deny"] == %{
               "force" => "你的内功的修为不够，练高了再来吧。",
               "wudang-jian" => "你的武当剑法修为太浅，修炼好了再来吧。"
             }

      assert sheng["max_neili_deny"] == "你的内力修为太浅，修炼高了再来吧。"
      assert sheng["maxed"] == "你自己去练习吧。"
      assert sheng["learned"] == "你学会了「太极初升」。"
      assert mo.meta.teach.no_teach_deny["taiji-shengong"] == "要想学习太极神功请向张真人请教。"

      da = inquiry(mo, "隔山打牛")
      assert da["perform_id"] == "zhenshan-zhang/da"
      assert da["skill"] == "zhenshan-zhang"
      assert da["min_gongxian"] == 50
      assert da["min_shen"] == 6000
      assert da["cost_gongxian"] == 50
      assert da["min_max_neili"] == 200
      assert da["min_levels"] == %{"zhenshan-zhang" => 40}
      assert da["family_deny"] == "不是我们武当派的人，何出此言？"
      assert da["skill_deny"] == "你连震山掌都没学，还谈什么绝招可言？"
      assert da["gongxian_deny"] == "你为我武当派效力还不够，这招我先不忙传你。"
      assert da["shen_deny"] == "你行侠仗义的事情做的还很不够，我不能传你绝招！"
      assert da["max_neili_deny"] == "你的内力修为太浅，修炼高了再来吧。"
      assert da["level_deny"] == "你的震山掌修为太浅，修炼好了再来吧。"
      assert da["maxed"] == "能教的我都教了，你自己练习吧。"
      assert da["learned"] == "你学会了「隔山打牛」。"
    end

    test "张翠山 1 门绝招：谁与争锋", %{world: world} do
      shan = npc(world, "张翠山", "wudang:jiejianyan")
      assert shan, "张翠山应随世界加载（wudang:jiejianyan）"
      assert shan.meta.teach.family == "武当派"

      zheng = inquiry(shan, "谁与争锋")
      assert zheng["perform_id"] == "yitian-zhang/zheng"
      assert zheng["skill"] == "yitian-zhang"
      assert zheng["min_gongxian"] == 200
      assert zheng["min_shen"] == 12000
      assert zheng["cost_gongxian"] == 200
      assert zheng["min_max_neili"] == 800
      assert zheng["min_levels"] == %{"yitian-zhang" => 120}
      assert zheng["max_neili_deny"] == "你的内力修为太浅，修炼高了再来吧。"
      assert zheng["family_deny"] == "不是我们武当派的人，何出此言？"
      assert zheng["skill_deny"] == "你连倚天屠龙掌都没学，还谈什么绝招可言？"
      assert zheng["gongxian_deny"] == "你为我武当派效力还不够，这招我先不忙传你。"
      assert zheng["shen_deny"] == "你行侠仗义的事情做的还很不够，我不能传你绝招！"
      assert zheng["level_deny"] == "你的倚天屠龙掌还不到家，要多练练！"
      assert zheng["maxed"] == "你不是已经会了吗？怎么老是纠缠不休。"
      assert zheng["learned"] == "你学会了「谁与争锋」。"
    end

    test "张三丰 5 门绝招的内力上限门（#1556 保真度修复）", %{world: world} do
      zhang = npc(world, "张三丰", "wudang:xiaoyuan")
      assert zhang, "张三丰应随世界加载（wudang:xiaoyuan）"

      for {key, neili} <- [
            {"鹤嘴劲", 1500},
            {"震字诀", 1200},
            {"引字诀", 1200},
            {"挤字诀", 1200},
            {"粘字诀", 1200}
          ] do
        cfg = inquiry(zhang, key)
        assert cfg["min_max_neili"] == neili, "#{key} 内力门"
        assert cfg["max_neili_deny"] == "你的内力修为太浅，修炼高了再来吧。"
      end
    end

    test "张松溪 1 门绝招：乱环诀", %{world: world} do
      xi = npc(world, "张松溪", "wudang:donglang1")
      assert xi, "张松溪应随世界加载（wudang:donglang1）"
      assert xi.meta.teach.family == "武当派"

      huan = inquiry(xi, "乱环诀")
      assert huan["perform_id"] == "xuanxu-dao/huan"
      assert huan["skill"] == "xuanxu-dao"
      assert huan["min_gongxian"] == 150
      assert huan["min_shen"] == 10000
      assert huan["cost_gongxian"] == 150
      assert huan["min_levels"] == %{"xuanxu-dao" => 100}
      assert huan["family_deny"] == "不是我们武当派的人，何出此言？"
      assert huan["skill_deny"] == "你连玄虚刀法都没学，还谈什么绝招可言？"
      assert huan["gongxian_deny"] == "你为我武当派效力还不够，这招我先不忙传你。"
      assert huan["shen_deny"] == "你行侠仗义的事情做的还很不够，我不能传你绝招！"
      assert huan["level_deny"] == "你的玄虚刀法还不到家，要多练练！"
      assert huan["maxed"] == "我都教给你了，自己好好多练习吧！"
      assert huan["learned"] == "你学会了「乱环决」。"
    end

    test "殷梨亭 1 门绝招：柔月穿空", %{world: world} do
      yin = npc(world, "殷梨亭", "wudang:caolianfang")
      assert yin, "殷梨亭应随世界加载（wudang:caolianfang）"
      assert yin.meta.teach.family == "武当派"

      chuan = inquiry(yin, "柔月穿空")
      assert chuan["perform_id"] == "raozhi-roujian/chuankong"
      assert chuan["skill"] == "raozhi-roujian"
      assert chuan["min_gongxian"] == 250
      assert chuan["min_shen"] == 15000
      assert chuan["cost_gongxian"] == 250
      assert chuan["min_max_neili"] == nil
      assert chuan["min_levels"] == %{"force" => 150, "raozhi-roujian" => 100}
      assert chuan["family_deny"] == "不是我们武当派的人，何出此言？"
      assert chuan["skill_deny"] == "你连绕指柔剑都没学，还谈什么绝招可言？"
      assert chuan["gongxian_deny"] == "你为我武当派效力还不够，这招我先不忙传你。"
      assert chuan["shen_deny"] == "你行侠仗义的事情做的还很不够，我不能传你绝招！"

      assert chuan["level_deny"] == %{
               "force" => "你的内功的修为不够，练高了再来吧。",
               "raozhi-roujian" => "你的绕指柔剑还不到家，要多练练！"
             }

      assert chuan["maxed"] == "自己好好多练习吧！"
      assert chuan["learned"] == "你学会了「柔月穿空」。"
    end

    test "俞莲舟 1 门绝招：绝户神抓", %{world: world} do
      yu = npc(world, "俞莲舟", "wudang:houyuan")
      assert yu, "俞莲舟应随世界加载（wudang:houyuan）"
      assert yu.meta.teach.family == "武当派"

      juehu = inquiry(yu, "绝户神抓")
      assert juehu["perform_id"] == "huzhua-shou/juehu"
      assert juehu["skill"] == "huzhua-shou"
      assert juehu["min_gongxian"] == 400
      assert juehu["min_shen"] == 100_000
      assert juehu["cost_gongxian"] == 400
      assert juehu["min_levels"] == %{"force" => 180, "huzhua-shou" => 120}
      assert juehu["family_deny"] == "不是我们武当派的人，何出此言？"
      assert juehu["skill_deny"] == "你连虎爪绝户手都没学，还谈什么绝招可言？"
      assert juehu["gongxian_deny"] == "你为我武当派效力还不够，这招我先不忙传你。"
      assert juehu["shen_deny"] == "这一招太过阴恨，如果被你用去我恐怕不放心！"

      assert juehu["level_deny"] == %{
               "force" => "你的内功的修为不够，练高了再来吧。",
               "huzhua-shou" => "你的虎爪绝户手还不到家，还是自己先下去多多练习吧。"
             }

      assert juehu["maxed"] == "这一招你不是已经会了吗？"
      assert juehu["learned"] == "你学会了「绝户神抓」。"
    end

    test "俞岱岩：teach + no_teach map，无 inquiry", %{world: world} do
      yan = npc(world, "俞岱岩", "wudang:gaotai")
      assert yan, "俞岱岩应随世界加载（wudang:gaotai）"
      assert yan.meta.teach.family == "武当派"
      assert is_nil(yan.meta.inquiries)

      assert Enum.sort(yan.meta.teach.no_teach) ==
               ["taiji-jian", "taiji-quan", "taiji-shengong"]

      assert yan.meta.teach.no_teach_deny["taiji-shengong"] == "要想学习太极神功请向张真人请教。"
      assert yan.meta.teach.no_teach_deny["taiji-jian"] == "太极剑必须张真人亲传。"
      assert yan.meta.teach.no_teach_deny["taiji-quan"] == "太极拳必须张真人亲传。"
    end

    test "张三丰：武当九阳功不可无条件传授（任务链门控待移植 GAP #789）", %{world: world} do
      zhang = npc(world, "张三丰", "wudang:xiaoyuan")
      assert zhang, "张三丰应随世界加载（wudang:xiaoyuan）"
      assert zhang.meta.teach.family == "武当派"

      # LPC zhang.c ask_jiuyang 需昆仑+少林双任务标记；未实现前绝不直接放入 teach_skills。
      assert is_nil(Map.get(zhang.meta.teach.teach_skills, "wudang-jiuyang"))
      assert "wudang-jiuyang" in zhang.meta.teach.no_teach
    end
  end
end
