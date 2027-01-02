defmodule Kantele.World.InquirySectMastersTest5_part3 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_5.exs 的第 3 个 describe，避免单文件过大导致容器 OOM。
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
end
